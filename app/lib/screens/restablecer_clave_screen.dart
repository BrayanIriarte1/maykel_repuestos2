import 'package:flutter/material.dart';

import '../api_service.dart';
import '../config.dart';
import '../widgets/admin_login_dialog.dart';

/// Pantalla que abre el enlace del correo "Restablecer tu contraseña"
/// (`/#/restablecer?t=...`): revisa el enlace y deja crear una contraseña nueva.
class RestablecerClaveScreen extends StatefulWidget {
  const RestablecerClaveScreen({super.key, required this.token});

  final String token;

  @override
  State<RestablecerClaveScreen> createState() => _RestablecerClaveScreenState();
}

enum _Estado { revisando, invalido, formulario, listo }

class _RestablecerClaveScreenState extends State<RestablecerClaveScreen> {
  final _claveCtrl = TextEditingController();
  final _repetirCtrl = TextEditingController();
  _Estado _estado = _Estado.revisando;
  String _usuario = '';
  bool _ocultar = true;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _revisarEnlace();
  }

  @override
  void dispose() {
    _claveCtrl.dispose();
    _repetirCtrl.dispose();
    super.dispose();
  }

  Future<void> _revisarEnlace() async {
    String? usuario;
    try {
      usuario = widget.token.isEmpty
          ? null
          : await ApiService.instance.verificarEnlaceRecuperacion(widget.token);
    } catch (_) {
      usuario = null;
    }
    if (!mounted) return;
    setState(() {
      _usuario = usuario ?? '';
      _estado = usuario == null ? _Estado.invalido : _Estado.formulario;
    });
  }

  /// Las mismas reglas que exige el servidor.
  String? _validar(String clave, String repetir) {
    if (clave.length < 8) return 'La contraseña debe tener al menos 8 caracteres.';
    if (clave.length > 72) return 'La contraseña no puede superar los 72 caracteres.';
    if (!RegExp(r'[A-Za-z]').hasMatch(clave) || !RegExp(r'\d').hasMatch(clave)) {
      return 'La contraseña debe combinar letras y números.';
    }
    if (clave != repetir) return 'Las contraseñas no coinciden.';
    return null;
  }

  Future<void> _guardar() async {
    final error = _validar(_claveCtrl.text, _repetirCtrl.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final usuario =
          await ApiService.instance.restablecerClave(widget.token, _claveCtrl.text);
      if (!mounted) return;
      setState(() {
        _guardando = false;
        if (usuario.isNotEmpty) _usuario = usuario;
        _estado = _Estado.listo;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.mensaje;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = 'No hay conexión con el servidor. Inténtalo de nuevo.';
      });
    }
  }

  void _irAlInicio() {
    Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
  }

  Future<void> _iniciarSesion({bool recuperar = false}) async {
    final ok = await mostrarLoginAdmin(context, recuperar: recuperar);
    if (ok == true && mounted) {
      final nav = Navigator.of(context);
      nav.pushNamedAndRemoveUntil('/', (_) => false);
      nav.pushNamed('/admin');
    }
  }

  Widget _boton(String texto, VoidCallback? onPressed, {bool cargando = false}) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      ),
      child: cargando
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            )
          : Text(texto),
    );
  }

  Widget _aviso(IconData icono, Color color, String titulo, String texto) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 30,
          backgroundColor: color.withValues(alpha: 0.1),
          child: Icon(icono, color: color, size: 30),
        ),
        const SizedBox(height: 16),
        Text(titulo,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.char)),
        const SizedBox(height: 8),
        Text(texto,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.steel, fontSize: 13.5, height: 1.4)),
      ],
    );
  }

  Widget _contenido() {
    switch (_estado) {
      case _Estado.revisando:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator()),
        );
      case _Estado.invalido:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _aviso(
              Icons.link_off,
              AppColors.bad,
              'El enlace no es válido',
              'Puede que haya vencido (dura 30 minutos), que ya se haya usado o '
                  'que se haya pedido uno más nuevo. Pide otro desde '
                  '"¿Olvidaste tu contraseña?" en el inicio de sesión.',
            ),
            const SizedBox(height: 24),
            _boton('Pedir un enlace nuevo', () => _iniciarSesion(recuperar: true)),
            const SizedBox(height: 8),
            TextButton(onPressed: _irAlInicio, child: const Text('Ir a la página principal')),
          ],
        );
      case _Estado.listo:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _aviso(
              Icons.check_circle_outline,
              AppColors.ok,
              'Contraseña actualizada',
              'Ya puedes entrar al panel${_usuario.isEmpty ? '' : ' con el usuario "$_usuario"'} '
                  'y tu nueva contraseña.',
            ),
            const SizedBox(height: 24),
            _boton('Iniciar sesión', _iniciarSesion),
            const SizedBox(height: 8),
            TextButton(onPressed: _irAlInicio, child: const Text('Ir a la página principal')),
          ],
        );
      case _Estado.formulario:
        return AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Crea una contraseña nueva',
                  style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.char)),
              const SizedBox(height: 6),
              Text(
                _usuario.isEmpty
                    ? 'Usa al menos 8 caracteres, combinando letras y números.'
                    : 'Para el usuario "$_usuario". Usa al menos 8 caracteres, '
                        'combinando letras y números.',
                style: const TextStyle(color: AppColors.steel, fontSize: 13),
              ),
              const SizedBox(height: 22),
              TextField(
                controller: _claveCtrl,
                autofocus: true,
                obscureText: _ocultar,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(
                  labelText: 'Nueva contraseña',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _ocultar ? 'Mostrar' : 'Ocultar',
                    icon: Icon(_ocultar
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _ocultar = !_ocultar),
                  ),
                ),
                onSubmitted: (_) => _guardar(),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _repetirCtrl,
                obscureText: _ocultar,
                autofillHints: const [AutofillHints.newPassword],
                decoration: const InputDecoration(
                  labelText: 'Repite la contraseña',
                  prefixIcon: Icon(Icons.lock_reset),
                ),
                onSubmitted: (_) => _guardar(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.bad.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(children: [
                    Icon(Icons.error_outline, size: 18, color: AppColors.bad),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_error!,
                          style: TextStyle(color: AppColors.bad, fontSize: 12.5)),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 22),
              _boton('Guardar contraseña', _guardando ? null : _guardar, cargando: _guardando),
            ],
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1A1A1C), Color(0xFF2B1013), AppColors.red],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset('assets/images/logo_maykel.jpg',
                          height: 90, fit: BoxFit.contain),
                    ),
                    const SizedBox(height: 20),
                    Card(
                      elevation: 8,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 200),
                          child: _contenido(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
