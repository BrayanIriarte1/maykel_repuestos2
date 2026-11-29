import 'package:flutter/material.dart';

import '../api_service.dart';
import '../config.dart';

/// Muestra el diálogo de acceso al panel admin. Devuelve `true` si el login
/// fue exitoso, `false`/`null` en caso contrario.
Future<bool?> mostrarLoginAdmin(BuildContext context, {bool recuperar = false}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _AdminLoginDialog(recuperar: recuperar),
  );
}

class _AdminLoginDialog extends StatefulWidget {
  const _AdminLoginDialog({this.recuperar = false});

  /// Abre directamente en "¿Olvidaste tu contraseña?".
  final bool recuperar;

  @override
  State<_AdminLoginDialog> createState() => _AdminLoginDialogState();
}

class _AdminLoginDialogState extends State<_AdminLoginDialog> {
  final _usuarioCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _verificando = false;
  bool _error = false;
  bool _ocultar = true;
  String? _mensajeError;

  // "¿Olvidaste tu contraseña?"
  final _identCtrl = TextEditingController();
  late bool _recuperando = widget.recuperar;
  String? _mensajeEnviado;
  final _identFoco = FocusNode();
  final _usuarioFoco = FocusNode();

  @override
  void dispose() {
    _usuarioCtrl.dispose();
    _passwordCtrl.dispose();
    _identCtrl.dispose();
    _identFoco.dispose();
    _usuarioFoco.dispose();
    super.dispose();
  }

  /// Deja el cursor en el primer campo tras cambiar de vista.
  void _enfocar(FocusNode foco) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) foco.requestFocus();
    });
  }

  void _irARecuperar() {
    setState(() {
      _recuperando = true;
      _mensajeEnviado = null;
      _error = false;
      _mensajeError = null;
      if (_identCtrl.text.isEmpty) _identCtrl.text = _usuarioCtrl.text.trim();
    });
    _enfocar(_identFoco);
  }

  void _volverAlLogin() {
    setState(() {
      _recuperando = false;
      _error = false;
      _mensajeError = null;
    });
    _enfocar(_usuarioFoco);
  }

  Future<void> _enviarRecuperacion() async {
    final ident = _identCtrl.text.trim();
    if (ident.isEmpty) {
      setState(() {
        _error = true;
        _mensajeError = 'Escribe tu usuario o tu correo.';
      });
      return;
    }
    setState(() {
      _verificando = true;
      _error = false;
    });
    try {
      final mensaje = await ApiService.instance.solicitarRecuperacion(ident);
      if (!mounted) return;
      setState(() {
        _verificando = false;
        _mensajeEnviado = mensaje;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _verificando = false;
        _error = true;
        _mensajeError = e.mensaje;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _verificando = false;
        _error = true;
        _mensajeError = 'No hay conexión con el servidor. Inténtalo de nuevo.';
      });
    }
  }

  Widget _cajaError(String texto) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.bad.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(children: [
        Icon(Icons.error_outline, size: 18, color: AppColors.bad),
        const SizedBox(width: 8),
        Expanded(
          child: Text(texto, style: TextStyle(color: AppColors.bad, fontSize: 12.5)),
        ),
      ]),
    );
  }

  Widget _encabezado(String titulo, String subtitulo) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                titulo,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w900, color: AppColors.char),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Cerrar',
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
        Text(subtitulo, style: const TextStyle(color: AppColors.steel, fontSize: 13)),
      ],
    );
  }

  Widget _formularioRecuperar() {
    final enviado = _mensajeEnviado != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _encabezado(
          'Recuperar contraseña',
          'Escribe tu usuario o el correo de tu cuenta y te enviaremos un enlace '
              'para crear una contraseña nueva.',
        ),
        const SizedBox(height: 22),
        if (enviado) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.ok.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.mark_email_read_outlined, color: AppColors.ok),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$_mensajeEnviado\n\nEl enlace vence en 30 minutos. Si no lo '
                  'ves, revisa la carpeta de spam.',
                  style: const TextStyle(fontSize: 13, height: 1.4, color: AppColors.char),
                ),
              ),
            ]),
          ),
        ] else ...[
          TextField(
            controller: _identCtrl,
            focusNode: _identFoco,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Usuario o correo',
              prefixIcon: Icon(Icons.alternate_email),
            ),
            onSubmitted: (_) => _enviarRecuperacion(),
          ),
          if (_error) ...[
            const SizedBox(height: 12),
            _cajaError(_mensajeError ?? 'No se pudo enviar la solicitud.'),
          ],
          const SizedBox(height: 22),
          ElevatedButton(
            onPressed: _verificando ? null : _enviarRecuperacion,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
            ),
            child: _verificando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Enviar enlace'),
          ),
        ],
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: _volverAlLogin,
          icon: const Icon(Icons.arrow_back, size: 18),
          label: const Text('Volver a iniciar sesión'),
        ),
      ],
    );
  }

  Future<void> _entrar() async {
    final usuario = _usuarioCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (usuario.isEmpty || password.isEmpty) {
      setState(() => _error = true);
      return;
    }
    setState(() {
      _verificando = true;
      _error = false;
    });

    bool ok = false;
    try {
      ok = await ApiService.instance.loginAdmin(usuario, password);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _verificando = false;
        _error = true;
        _mensajeError = e.mensaje;
      });
      return;
    }

    if (!mounted) return;
    setState(() => _verificando = false);

    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _error = true;
        _mensajeError = null;
      });
    }
  }

  Widget _formulario() {
    if (_recuperando) return _formularioRecuperar();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _encabezado('Bienvenido', 'Ingresa para gestionar stock, reservas y ventas.'),
        const SizedBox(height: 22),
        TextField(
          controller: _usuarioCtrl,
          focusNode: _usuarioFoco,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Usuario',
            prefixIcon: Icon(Icons.person_outline),
          ),
          onSubmitted: (_) => _entrar(),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _passwordCtrl,
          decoration: InputDecoration(
            labelText: 'Contraseña',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              icon: Icon(_ocultar ? Icons.visibility_outlined : Icons.visibility_off_outlined),
              onPressed: () => setState(() => _ocultar = !_ocultar),
            ),
          ),
          obscureText: _ocultar,
          onSubmitted: (_) => _entrar(),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _verificando ? null : _irARecuperar,
            child: const Text('¿Olvidaste tu contraseña?'),
          ),
        ),
        if (_error) ...[
          const SizedBox(height: 4),
          _cajaError(_mensajeError ?? 'Usuario o contraseña incorrectos.'),
        ],
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _verificando ? null : _entrar,
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          ),
          child: _verificando
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Entrar al panel'),
        ),
      ],
    );
  }

  Widget _panelMarca() {
    const items = [
      (Icons.inventory_2_outlined, 'Control de stock en tiempo real'),
      (Icons.event_available_outlined, 'Gestión de reservas online'),
      (Icons.point_of_sale_outlined, 'Registro rápido de ventas'),
    ];
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A1A1C), Color(0xFF2B1013), AppColors.red],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset('assets/images/logo_maykel.jpg', fit: BoxFit.contain),
          ),
          const SizedBox(height: 28),
          const Text('Panel de administración',
              style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          for (final it in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                Icon(it.$1, color: AppColors.yellow, size: 20),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(it.$2,
                        style: const TextStyle(color: Colors.white70, fontSize: 13))),
              ]),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width;
    final ancha = ancho >= 720;
    return Dialog(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: ancha ? 760 : 400),
        child: ancha
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: _panelMarca()),
                    Expanded(
                      flex: 6,
                      child: Padding(padding: const EdgeInsets.all(28), child: _formulario()),
                    ),
                  ],
                ),
              )
            : SingleChildScrollView(
                child: Padding(padding: const EdgeInsets.all(24), child: _formulario()),
              ),
      ),
    );
  }
}
