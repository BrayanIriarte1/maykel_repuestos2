import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../config.dart';
import 'diseno.dart' show logoDeMarca;
import 'efectos.dart' show PausaFueraDePantalla;

/// Cinta de logos que se desplaza sola de lado a lado (estilo "marcas que nos respaldan").
/// Se pausa al pasar el mouse y cada logo se puede tocar para filtrar el catálogo.
///
/// Pensada para ser liviana en celulares: su reloj se DETIENE fuera de pantalla
/// y con el mouse encima (antes solo dejaba de mover, pero seguía pidiendo un
/// cuadro por refresco y mantenía el navegador ocupado),
/// se redibuja aislada del resto (RepaintBoundary) y el difuminado de los bordes
/// es un degradado encima, no una máscara (que obligaría a recomponer cada cuadro).
class CintaMarcas extends StatefulWidget {
  final List<String> marcas;
  final void Function(String marca) onTap;
  final bool haciaLaDerecha;
  final double altoLogo;
  final double anchoItem;
  final Color fondo;

  /// Píxeles por segundo.
  final double velocidad;

  const CintaMarcas({
    super.key,
    required this.marcas,
    required this.onTap,
    this.haciaLaDerecha = false,
    this.altoLogo = 80,
    this.anchoItem = 220,
    this.velocidad = 45,
    this.fondo = Colors.white,
  });

  @override
  State<CintaMarcas> createState() => _CintaMarcasState();
}

class _CintaMarcasState extends State<CintaMarcas>
    with SingleTickerProviderStateMixin, PausaFueraDePantalla {
  late final Ticker _ticker;
  final _desplazamiento = ValueNotifier<double>(0);
  Duration _ultimo = Duration.zero;
  bool _pausada = false;

  double get _anchoTira => widget.marcas.length * widget.anchoItem;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((t) {
      final dt = (t - _ultimo).inMicroseconds / 1e6;
      _ultimo = t;
      if (_anchoTira <= 0) return;
      // dt acotado: al reanudar no "salta" lo que avanzó el reloj mientras estuvo detenido.
      _desplazamiento.value =
          (_desplazamiento.value + widget.velocidad * dt.clamp(0, 0.05)) % _anchoTira;
    })..start();
    _ticker.muted = true; // arranca cuando se sepa que está a la vista
  }

  /// Corre solo si se ve y no tiene el mouse encima.
  void _actualizarMarcha() => _ticker.muted = _pausada || !visibleEnPantalla;

  @override
  void alCambiarVisibilidad(bool visible) => _actualizarMarcha();

  @override
  void dispose() {
    _ticker.dispose();
    _desplazamiento.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.marcas.isEmpty) return const SizedBox.shrink();
    final alto = widget.altoLogo + 56; // tarjeta + margen para la sombra y la elevación al pasar el mouse
    final tira = Row(
      mainAxisSize: MainAxisSize.min,
      children: [for (final m in widget.marcas) _item(m)],
    );
    Widget borde(Alignment inicio) => IgnorePointer(
          child: Container(
            width: 60,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: inicio,
                end: -inicio,
                colors: [widget.fondo, widget.fondo.withValues(alpha: 0)],
              ),
            ),
          ),
        );

    return MouseRegion(
      onEnter: (_) {
        _pausada = true;
        _actualizarMarcha();
      },
      onExit: (_) {
        _pausada = false;
        _actualizarMarcha();
      },
      child: SizedBox(
        height: alto,
        child: LayoutBuilder(builder: (context, c) {
          // Se repite la tira las veces necesarias para cubrir pantallas anchas sin huecos.
          final copias = (c.maxWidth / _anchoTira).ceil() + 1;
          return Stack(children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.centerLeft,
                    minWidth: 0,
                    maxWidth: double.infinity,
                    child: ValueListenableBuilder<double>(
                      valueListenable: _desplazamiento,
                      builder: (_, d, child) {
                        final x = widget.haciaLaDerecha ? d - _anchoTira : -d;
                        return Transform.translate(offset: Offset(x, 0), child: child);
                      },
                      // Capa propia: al desplazarse solo se mueve la capa ya dibujada.
                      child: RepaintBoundary(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [for (var i = 0; i < copias; i++) tira],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(left: 0, top: 0, bottom: 0, child: borde(Alignment.centerLeft)),
            Positioned(right: 0, top: 0, bottom: 0, child: borde(Alignment.centerRight)),
          ]);
        }),
      ),
    );
  }

  Widget _item(String marca) {
    return SizedBox(
      width: widget.anchoItem,
      child: Center(
        child: _LogoCinta(
          nombre: marca,
          logo: logoDeMarca(marca),
          alto: widget.altoLogo,
          ancho: widget.anchoItem - 36,
          onTap: () => widget.onTap(marca),
        ),
      ),
    );
  }
}

class _LogoCinta extends StatefulWidget {
  final String nombre;
  final String? logo;
  final double alto;
  final double ancho;
  final VoidCallback onTap;
  const _LogoCinta({
    required this.nombre,
    required this.logo,
    required this.alto,
    required this.ancho,
    required this.onTap,
  });

  @override
  State<_LogoCinta> createState() => _LogoCintaState();
}

class _LogoCintaState extends State<_LogoCinta> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final texto = Text(
      widget.nombre.toUpperCase(),
      textAlign: TextAlign.center,
      maxLines: 1,
      style: TextStyle(
        fontSize: widget.alto * 0.32,
        fontWeight: FontWeight.w900,
        letterSpacing: 1,
        color: AppColors.char,
      ),
    );
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final altoLogo = widget.alto * 0.82;
    // Tarjeta blanca redondeada con el logo y el nombre de la marca; al pasar el
    // mouse se eleva y toma el borde rojo de la marca Maykel.
    return Tooltip(
      message: 'Ver repuestos ${widget.nombre.toUpperCase()}',
      waitDuration: const Duration(milliseconds: 400),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: widget.ancho,
            height: widget.alto + 22,
            transform: Matrix4.translationValues(0, _hover ? -4 : 0, 0),
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 7),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: _hover ? AppColors.red : const Color(0xFFE8E4DC), width: _hover ? 1.6 : 1),
              boxShadow: [
                BoxShadow(
                  color: (_hover ? AppColors.red : Colors.black).withValues(alpha: _hover ? 0.16 : 0.06),
                  blurRadius: _hover ? 18 : 10,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(children: [
              Expanded(
                child: Center(
                  child: widget.logo == null
                      ? FittedBox(fit: BoxFit.scaleDown, child: texto)
                      : Image.asset(
                          widget.logo!,
                          fit: BoxFit.contain,
                          height: altoLogo,
                          // Decodifica el logo al tamaño en que se muestra (menos memoria).
                          cacheHeight: (altoLogo * ratio).round(),
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, __, ___) => FittedBox(fit: BoxFit.scaleDown, child: texto),
                        ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.nombre.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w800,
                  color: _hover ? AppColors.red : AppColors.steel,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
