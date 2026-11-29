import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../models.dart';
import 'diseno.dart';
import 'efectos.dart';

// ===========================================================================
// Piezas visuales del «Catálogo técnico» de la página principal.
// ===========================================================================

/// Formatea 6421 → «6.421».
String milesCL(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// Copia el código del repuesto y lo avisa.
void copiarCodigo(BuildContext context, String sku) {
  Clipboard.setData(ClipboardData(text: sku));
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('Código $sku copiado'),
      duration: const Duration(seconds: 2),
      behavior: SnackBarBehavior.floating,
      width: 280,
    ));
}

// ---------------------------------------------------------------------------
// Fondo «plano técnico»: cuadrícula fina, marcas de cota y un resplandor.
// Se pinta una sola vez (RepaintBoundary) y no se anima.
// ---------------------------------------------------------------------------

class FondoPlanoTecnico extends StatelessWidget {
  final Widget child;
  final BorderRadius radio;
  const FondoPlanoTecnico({super.key, required this.child, required this.radio});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: radio,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF151518), Color(0xFF1E1114), Color(0xFF4A0D13)],
            stops: [0, 0.55, 1],
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: RepaintBoundary(child: CustomPaint(painter: _PlanoPainter())),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class _PlanoPainter extends CustomPainter {
  const _PlanoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Resplandor rojo en la esquina inferior derecha.
    final centro = Offset(size.width * 0.92, size.height * 0.95);
    canvas.drawCircle(
      centro,
      size.width * 0.45,
      Paint()
        ..shader = RadialGradient(colors: [
          AppColors.red.withValues(alpha: 0.28),
          AppColors.red.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: centro, radius: size.width * 0.45)),
    );

    // Cuadrícula: líneas finas cada 24 px y más marcadas cada 120 px.
    final fina = Paint()
      ..color = Colors.white.withValues(alpha: 0.035)
      ..strokeWidth = 1;
    final gruesa = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 24) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), x % 120 == 0 ? gruesa : fina);
    }
    for (double y = 0; y < size.height; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), y % 120 == 0 ? gruesa : fina);
    }

    // Engranaje esquemático (contorno) arriba a la derecha.
    final trazo = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final g = Offset(size.width - 90, 70);
    canvas.drawCircle(g, 46, trazo);
    canvas.drawCircle(g, 18, trazo);
    for (var i = 0; i < 12; i++) {
      canvas.save();
      canvas.translate(g.dx, g.dy);
      canvas.rotate(i * 3.14159265 / 6);
      canvas.drawRect(const Rect.fromLTWH(-6, -58, 12, 12), trazo);
      canvas.restore();
    }
    // Línea de cota bajo el engranaje.
    final cota = Paint()
      ..color = AppColors.red.withValues(alpha: 0.35)
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset(g.dx - 58, g.dy + 76), Offset(g.dx + 58, g.dy + 76), cota);
    canvas.drawLine(Offset(g.dx - 58, g.dy + 70), Offset(g.dx - 58, g.dy + 82), cota);
    canvas.drawLine(Offset(g.dx + 58, g.dy + 70), Offset(g.dx + 58, g.dy + 82), cota);

    // Marcas en las esquinas (como un plano).
    final marca = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..strokeWidth = 1.5;
    const l = 16.0;
    for (final (o, dx, dy) in [
      (const Offset(14, 14), 1.0, 1.0),
      (Offset(size.width - 14, 14), -1.0, 1.0),
      (Offset(14, size.height - 14), 1.0, -1.0),
      (Offset(size.width - 14, size.height - 14), -1.0, -1.0),
    ]) {
      canvas.drawLine(o, o + Offset(l * dx, 0), marca);
      canvas.drawLine(o, o + Offset(0, l * dy), marca);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// Indicadores del encabezado (repuestos, con stock, actualización).
// ---------------------------------------------------------------------------

class DatoCatalogo extends StatelessWidget {
  final IconData icono;
  final String valor;
  final String etiqueta;
  final Color acento;
  final bool pulso;
  final bool compacto;
  const DatoCatalogo({
    super.key,
    required this.icono,
    required this.valor,
    required this.etiqueta,
    this.acento = AppColors.red,
    this.pulso = false,
    this.compacto = false,
  });

  @override
  Widget build(BuildContext context) {
    if (compacto) {
      // Celular: tres columnas angostas (ícono, valor y etiqueta apilados).
      return Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: 18,
            child: pulso
                ? Align(alignment: Alignment.centerLeft, child: PuntoVivo(color: acento, tam: 7))
                : Icon(icono, color: acento, size: 17),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(valor,
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(height: 2),
          Text(etiqueta,
              maxLines: 2,
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6), fontSize: 10.5, height: 1.25, fontWeight: FontWeight.w600)),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: compacto ? 30 : 38,
          height: compacto ? 30 : 38,
          decoration: BoxDecoration(
            color: acento.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(11),
          ),
          child: pulso
              ? Center(child: PuntoVivo(color: acento))
              : Icon(icono, color: acento, size: compacto ? 17 : 20),
        ),
        SizedBox(width: compacto ? 9 : 12),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(valor,
              style: TextStyle(
                  color: Colors.white,
                  fontSize: compacto ? 15 : 19,
                  fontWeight: FontWeight.w900,
                  height: 1.1)),
          const SizedBox(height: 2),
          Text(etiqueta,
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: compacto ? 11 : 12,
                  fontWeight: FontWeight.w600)),
        ]),
      ]),
    );
  }
}

/// Punto que «late» suavemente (estado en vivo del inventario).
class PuntoVivo extends StatefulWidget {
  final Color color;
  final double tam;
  const PuntoVivo({super.key, required this.color, this.tam = 10});

  @override
  State<PuntoVivo> createState() => _PuntoVivoState();
}

class _PuntoVivoState extends State<PuntoVivo> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tam;
    return RepaintBoundary(
      child: SizedBox(
        width: t * 2.6,
        height: t * 2.6,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => Stack(alignment: Alignment.center, children: [
            Container(
              width: t + t * 1.6 * _c.value,
              height: t + t * 1.6 * _c.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color.withValues(alpha: 0.45 * (1 - _c.value)),
              ),
            ),
            Container(
              width: t,
              height: t,
              decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Buscador: campo grande con ejemplos que van cambiando y atajo «/».
// ---------------------------------------------------------------------------

class BuscadorTecnico extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onLimpiar;
  final bool buscando;
  final bool compacto;
  const BuscadorTecnico({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onLimpiar,
    this.buscando = false,
    this.compacto = false,
  });

  @override
  State<BuscadorTecnico> createState() => _BuscadorTecnicoState();
}

class _BuscadorTecnicoState extends State<BuscadorTecnico> {
  static const _ejemplos = [
    'filtro de aceite Great Wall',
    'pastillas de freno Chery Tiggo',
    'bujía MG 3',
    'amortiguador JAC',
    'batería 100A',
    'código OEM o SKU',
    'correa de distribución Haval',
  ];
  final _foco = FocusNode();
  Timer? _rotar;
  int _ejemplo = 0;

  @override
  void initState() {
    super.initState();
    _rotar = Timer.periodic(const Duration(milliseconds: 2800), (_) {
      if (mounted && widget.controller.text.isEmpty && !_foco.hasFocus) {
        setState(() => _ejemplo = (_ejemplo + 1) % _ejemplos.length);
      }
    });
    _foco.addListener(() => setState(() {}));
    HardwareKeyboard.instance.addHandler(_atajo);
  }

  @override
  void dispose() {
    _rotar?.cancel();
    HardwareKeyboard.instance.removeHandler(_atajo);
    _foco.dispose();
    super.dispose();
  }

  /// «/» lleva directo al buscador (como en muchos sitios técnicos).
  bool _atajo(KeyEvent e) {
    if (e is! KeyDownEvent || e.character != '/') return false;
    if (!mounted || ModalRoute.of(context)?.isCurrent == false) return false;
    final enfocado = FocusManager.instance.primaryFocus?.context;
    if (enfocado != null &&
        (enfocado.widget is EditableText ||
            enfocado.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return false;
    }
    _foco.requestFocus();
    Scrollable.ensureVisible(context,
        alignment: 0.25, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final activo = _foco.hasFocus;
    final vacio = widget.controller.text.isEmpty;
    final alto = widget.compacto ? 56.0 : 66.0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      height: alto,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: activo ? AppColors.red : Colors.transparent, width: 2),
        boxShadow: [
          BoxShadow(
            color: activo ? AppColors.red.withValues(alpha: 0.45) : Colors.black.withValues(alpha: 0.35),
            blurRadius: activo ? 28 : 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(children: [
        const SizedBox(width: 18),
        widget.buscando
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.red))
            : const Icon(Icons.search_rounded, color: AppColors.red, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Stack(alignment: Alignment.centerLeft, children: [
            if (vacio)
              IgnorePointer(
                child: Row(children: [
                  Text('Buscar ',
                      style: TextStyle(color: AppColors.steel, fontSize: widget.compacto ? 15 : 17)),
                  Flexible(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 380),
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(begin: const Offset(0, 0.45), end: Offset.zero)
                              .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
                          child: c,
                        ),
                      ),
                      child: Text(
                        _ejemplos[_ejemplo],
                        key: ValueKey(_ejemplo),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: AppColors.char.withValues(alpha: 0.55),
                            fontSize: widget.compacto ? 15 : 17,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ]),
              ),
            TextField(
              controller: widget.controller,
              focusNode: _foco,
              style: TextStyle(fontSize: widget.compacto ? 16 : 18, fontWeight: FontWeight.w600),
              cursorColor: AppColors.red,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
              onChanged: (v) {
                setState(() {});
                widget.onChanged(v);
              },
            ),
          ]),
        ),
        if (!vacio)
          IconButton(
            tooltip: 'Borrar búsqueda',
            icon: const Icon(Icons.close_rounded, color: AppColors.steel),
            onPressed: () {
              widget.onLimpiar();
              setState(() {});
            },
          )
        else if (!widget.compacto)
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.paper2),
            ),
            child: const Text('/',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.steel, fontSize: 13)),
          ),
        const SizedBox(width: 6),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Cinta de categorías: chips con conteo, bordes difuminados y flechas.
// ---------------------------------------------------------------------------

class CintaCategorias extends StatefulWidget {
  final List<(String, int)> categorias;
  final String? seleccionada;
  final ValueChanged<String?> onSeleccion;
  const CintaCategorias({
    super.key,
    required this.categorias,
    required this.seleccionada,
    required this.onSeleccion,
  });

  @override
  State<CintaCategorias> createState() => _CintaCategoriasState();
}

class _CintaCategoriasState extends State<CintaCategorias> {
  final _ctrl = ScrollController();
  bool _izq = false;
  bool _der = true;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_actualizar);
    WidgetsBinding.instance.addPostFrameCallback((_) => _actualizar());
  }

  void _actualizar() {
    if (!_ctrl.hasClients || !mounted) return;
    final p = _ctrl.position;
    final izq = p.pixels > 4;
    final der = p.pixels < p.maxScrollExtent - 4;
    if (izq != _izq || der != _der) {
      setState(() {
        _izq = izq;
        _der = der;
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _mover(double dx) {
    if (!_ctrl.hasClients) return;
    _ctrl.animateTo(
      (_ctrl.offset + dx).clamp(0, _ctrl.position.maxScrollExtent),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _flecha(bool derecha) => AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: (derecha ? _der : _izq) ? 1 : 0,
        child: IgnorePointer(
          ignoring: !(derecha ? _der : _izq),
          child: Material(
            color: Colors.white,
            shape: const CircleBorder(),
            elevation: 4,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _mover(derecha ? 320 : -320),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(derecha ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
                    color: AppColors.char),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cats = widget.categorias;
    return SizedBox(
      height: 46,
      child: Stack(children: [
        // Bordes que se desvanecen: indican que la cinta sigue (sin pintar un
        // bloque de color encima del fondo).
        ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => LinearGradient(
            colors: [
              _izq ? Colors.transparent : Colors.black,
              Colors.black,
              Colors.black,
              _der ? Colors.transparent : Colors.black,
            ],
            stops: const [0, 0.07, 0.93, 1],
          ).createShader(r),
          child: ListView.separated(
          controller: _ctrl,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          itemCount: cats.length + 1,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            if (i == 0) {
              return _Chip(
                icono: Icons.apps_rounded,
                texto: 'Todo',
                activo: widget.seleccionada == null,
                onTap: () => widget.onSeleccion(null),
              );
            }
            final c = cats[i - 1];
            final activo = widget.seleccionada == c.$1;
            return _Chip(
              icono: iconoCategoria(c.$1),
              texto: c.$1,
              conteo: c.$2,
              activo: activo,
              onTap: () => widget.onSeleccion(activo ? null : c.$1),
            );
          },
          ),
        ),
        Positioned(left: 0, top: 4, child: _flecha(false)),
        Positioned(right: 0, top: 4, child: _flecha(true)),
      ]),
    );
  }
}

class _Chip extends StatefulWidget {
  final IconData icono;
  final String texto;
  final int? conteo;
  final bool activo;
  final VoidCallback onTap;
  const _Chip({
    required this.icono,
    required this.texto,
    this.conteo,
    required this.activo,
    required this.onTap,
  });

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.activo;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
          decoration: BoxDecoration(
            color: a
                ? AppColors.red
                : Colors.white.withValues(alpha: _hover ? 0.14 : 0.07),
            borderRadius: BorderRadius.circular(23),
            border: Border.all(
                color: a ? AppColors.red : Colors.white.withValues(alpha: _hover ? 0.28 : 0.12)),
            boxShadow: a
                ? [BoxShadow(color: AppColors.red.withValues(alpha: 0.5), blurRadius: 16, offset: const Offset(0, 4))]
                : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(widget.icono, size: 17, color: a ? Colors.white : const Color(0xFFFF8A92)),
            const SizedBox(width: 7),
            Text(widget.texto,
                style: TextStyle(
                    color: Colors.white.withValues(alpha: a ? 1 : 0.88),
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5)),
            if (widget.conteo != null) ...[
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: a ? Colors.white.withValues(alpha: 0.22) : Colors.black.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(milesCL(widget.conteo!),
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            ] else
              const SizedBox(width: 4),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Selector de vista: cuadrícula o lista técnica.
// ---------------------------------------------------------------------------

class SelectorVista extends StatelessWidget {
  final bool lista;
  final ValueChanged<bool> onCambio;
  const SelectorVista({super.key, required this.lista, required this.onCambio});

  Widget _opcion(IconData icono, String tip, bool activa, VoidCallback onTap) => Tooltip(
        message: tip,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: activa ? AppColors.char : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icono, size: 19, color: activa ? Colors.white : AppColors.steel),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.paper2),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _opcion(Icons.grid_view_rounded, 'Vista en tarjetas', !lista, () => onCambio(false)),
        const SizedBox(width: 2),
        _opcion(Icons.view_list_rounded, 'Vista en lista (técnica)', lista, () => onCambio(true)),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Aparición escalonada de los resultados.
// ---------------------------------------------------------------------------

class AparicionEscalonada extends StatelessWidget {
  final int indice;
  final Widget child;
  const AparicionEscalonada({super.key, required this.indice, required this.child});

  @override
  Widget build(BuildContext context) {
    final retraso = (indice.clamp(0, 11)) * 45;
    final total = 320 + retraso;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(retraso / total, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, t, c) => t >= 1
          ? c!
          : Opacity(
              opacity: t,
              child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: c),
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Esqueletos con brillo (mientras carga por primera vez).
// ---------------------------------------------------------------------------

class EsqueletoCatalogo extends StatefulWidget {
  final int columnas;
  final double anchoTarjeta;
  final double espacio;
  final bool lista;
  const EsqueletoCatalogo({
    super.key,
    required this.columnas,
    required this.anchoTarjeta,
    required this.espacio,
    this.lista = false,
  });

  @override
  State<EsqueletoCatalogo> createState() => _EsqueletoCatalogoState();
}

class _EsqueletoCatalogoState extends State<EsqueletoCatalogo> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _bloque(double t, {double? w, required double h, double r = 8}) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r),
          gradient: LinearGradient(
            begin: Alignment(-1.6 + 3.2 * t, 0),
            end: Alignment(-0.6 + 3.2 * t, 0),
            colors: const [Color(0xFFECE7DE), Color(0xFFF8F5F0), Color(0xFFECE7DE)],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = _c.value;
          if (widget.lista) {
            return Column(children: [
              for (var i = 0; i < 6; i++)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration:
                      BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: Row(children: [
                    _bloque(t, w: 64, h: 64, r: 12),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _bloque(t, w: 90, h: 10),
                        const SizedBox(height: 8),
                        _bloque(t, h: 14),
                        const SizedBox(height: 8),
                        _bloque(t, w: 160, h: 10),
                      ]),
                    ),
                  ]),
                ),
            ]);
          }
          return Wrap(
            spacing: widget.espacio,
            runSpacing: widget.espacio,
            children: [
              for (var i = 0; i < widget.columnas * 2; i++)
                Container(
                  width: widget.anchoTarjeta,
                  decoration:
                      BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                  clipBehavior: Clip.antiAlias,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _bloque(t, h: 150, r: 0),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _bloque(t, h: 14),
                        const SizedBox(height: 8),
                        _bloque(t, w: widget.anchoTarjeta * 0.55, h: 14),
                        const SizedBox(height: 14),
                        _bloque(t, w: 110, h: 10),
                        const SizedBox(height: 16),
                        _bloque(t, h: 42, r: 12),
                      ]),
                    ),
                  ]),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Nivel de stock (agotado / bajo / medio / alto).
// ---------------------------------------------------------------------------

({String texto, Color color, int nivel}) nivelStock(num stock) {
  if (stock <= 0) return (texto: 'Agotado', color: AppColors.bad, nivel: 0);
  if (stock <= 3) return (texto: 'Últimas ${stock.toInt()}', color: AppColors.warn, nivel: 1);
  if (stock <= 10) return (texto: 'Disponible', color: AppColors.ok, nivel: 2);
  return (texto: 'Stock alto', color: AppColors.ok, nivel: 3);
}

/// Tres barritas que se llenan según el nivel de stock.
class BarrasStock extends StatelessWidget {
  final num stock;
  const BarrasStock({super.key, required this.stock});

  @override
  Widget build(BuildContext context) {
    final n = nivelStock(stock);
    return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (var i = 1; i <= 3; i++)
        Container(
          width: 4,
          height: 5.0 + i * 3,
          margin: const EdgeInsets.only(right: 2),
          decoration: BoxDecoration(
            color: i <= n.nivel ? n.color : AppColors.paper2,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Fila de la vista en lista (pensada para talleres: código, nombre, stock).
// ---------------------------------------------------------------------------

class FilaRepuesto extends StatefulWidget {
  final Repuesto producto;
  final VoidCallback onReservar;
  final VoidCallback? onMeInteresa;
  final bool compacta;
  const FilaRepuesto({
    super.key,
    required this.producto,
    required this.onReservar,
    this.onMeInteresa,
    this.compacta = false,
  });

  @override
  State<FilaRepuesto> createState() => _FilaRepuestoState();
}

class _FilaRepuestoState extends State<FilaRepuesto> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.producto;
    final agotado = p.stock <= 0;
    final n = nivelStock(p.stock);
    final foto = fotoDe(p);
    final vehiculo = [p.marca, p.modelo]
        .where((e) => e.isNotEmpty && e != 'General' && e != 'Compatible')
        .join(' · ');
    final miniatura = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: widget.compacta ? 56 : 68,
        height: widget.compacta ? 56 : 68,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF4A0F14), Color(0xFF1A1A1C)]),
          ),
          child: foto == null
              ? Icon(iconoCategoria(p.categoria), color: Colors.white54, size: 26)
              : agotado
                  ? ColorFiltered(
                      colorFilter: const ColorFilter.mode(Colors.grey, BlendMode.saturation),
                      child: Image(image: foto, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                    )
                  : Image(image: foto, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
        ),
      ),
    );

    final boton = agotado
        ? OutlinedButton(
            onPressed: widget.onMeInteresa,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.char,
              side: const BorderSide(color: AppColors.paper2),
              padding: EdgeInsets.symmetric(horizontal: widget.compacta ? 10 : 16, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: widget.compacta
                ? const Icon(Icons.notifications_active_outlined, size: 18)
                : const Text('Me interesa'),
          )
        : ElevatedButton(
            onPressed: widget.onReservar,
            style: ElevatedButton.styleFrom(
              padding: EdgeInsets.symmetric(horizontal: widget.compacta ? 10 : 18, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: widget.compacta
                ? const Icon(Icons.add_shopping_cart_rounded, size: 18)
                : const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.add_shopping_cart_rounded, size: 17),
                    SizedBox(width: 6),
                    Text('Reservar'),
                  ]),
          );

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.only(bottom: 10),
        padding: EdgeInsets.all(widget.compacta ? 10 : 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _hover ? AppColors.red.withValues(alpha: 0.45) : Colors.transparent),
          boxShadow: [
            BoxShadow(
              color: _hover ? const Color(0x22D91E2B) : const Color(0x0F000000),
              blurRadius: _hover ? 18 : 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(children: [
          miniatura,
          SizedBox(width: widget.compacta ? 12 : 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Flexible(child: _CodigoCopiable(sku: p.sku, claro: true)),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    p.categoria.isEmpty ? 'General' : p.categoria,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.red, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.3),
                  ),
                ),
              ]),
              const SizedBox(height: 5),
              Text(p.nombre,
                  maxLines: widget.compacta ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.char,
                      fontSize: widget.compacta ? 13.5 : 15)),
              const SizedBox(height: 4),
              Row(children: [
                BarrasStock(stock: p.stock),
                const SizedBox(width: 6),
                Text(n.texto,
                    style: TextStyle(color: n.color, fontSize: 12, fontWeight: FontWeight.w700)),
                if (vehiculo.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  const Icon(Icons.directions_car_filled_outlined, size: 14, color: AppColors.steel),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(vehiculo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.steel, fontSize: 12)),
                  ),
                ],
              ]),
            ]),
          ),
          SizedBox(width: widget.compacta ? 8 : 16),
          boton,
        ]),
      ),
    );
  }
}

/// SKU en tipografía de código; al tocarlo se copia.
class _CodigoCopiable extends StatelessWidget {
  final String sku;
  final bool claro;
  const _CodigoCopiable({required this.sku, this.claro = false});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Copiar código',
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: () => copiarCodigo(context, sku),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: claro ? AppColors.paper : Colors.black.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(7),
            border: claro ? Border.all(color: AppColors.paper2) : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: Text(sku,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: claro ? AppColors.char : Colors.white)),
            ),
            const SizedBox(width: 4),
            Icon(Icons.content_copy_rounded, size: 11, color: claro ? AppColors.steel : Colors.white70),
          ]),
        ),
      ),
    );
  }
}

/// Versión pública para las tarjetas.
class CodigoCopiable extends StatelessWidget {
  final String sku;
  const CodigoCopiable({super.key, required this.sku});

  @override
  Widget build(BuildContext context) => _CodigoCopiable(sku: sku);
}
