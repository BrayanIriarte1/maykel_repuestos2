import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:web/web.dart' as web;

/// Mapa embebido (Google Maps, sin API key) que muestra la ubicación de la
/// sucursal. Mientras no se haga clic, una capa transparente deja que la rueda del
/// mouse siga desplazando la página; al hacer clic el mapa se activa (zoom y arrastre)
/// y se desactiva al sacar el mouse.
class MapaUbicacion extends StatefulWidget {
  final String consulta;
  final double alto;

  const MapaUbicacion({super.key, required this.consulta, this.alto = 320});

  static final Set<String> _registrados = {};

  @override
  State<MapaUbicacion> createState() => _MapaUbicacionState();
}

class _MapaUbicacionState extends State<MapaUbicacion> {
  bool _activo = false;

  /// El mapa real (un iframe de Google) es pesado para Flutter Web: obliga a
  /// recomponer la página en cada cuadro mientras está en pantalla y hacía que
  /// la sección de contacto se sintiera lenta. Se carga solo cuando el
  /// visitante lo pide; antes se muestra una vista previa liviana.
  bool _cargado = false;

  Widget _vistaPrevia() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Material(
        color: const Color(0xFFE8EEF2),
        child: InkWell(
          onTap: () => setState(() => _cargado = true),
          child: SizedBox(
            height: widget.alto,
            width: double.infinity,
            child: Stack(children: [
              // Cuadrícula tenue que sugiere un plano, sin descargar nada.
              Positioned.fill(child: CustomPaint(painter: _PlanoPainter())),
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.location_on, size: 54, color: Color(0xFFD91E2B)),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(widget.consulta,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF1A1A1C))),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A1C),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.map_outlined, color: Colors.white, size: 18),
                      SizedBox(width: 8),
                      Text('Ver mapa', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  // El mapa es de Google: se informa antes de cargarlo (aviso legal, sección de cookies).
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Text('Al abrir el mapa, Google puede usar sus propias cookies.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: Color(0xFF5F646D))),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_cargado) return _vistaPrevia();
    final viewType = 'mapa-${widget.consulta.hashCode}';
    if (MapaUbicacion._registrados.add(viewType)) {
      final url = 'https://maps.google.com/maps?q=${Uri.encodeComponent(widget.consulta)}'
          '&z=17&output=embed';
      ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
        return web.HTMLIFrameElement()
          ..src = url
          ..title = 'Mapa de ubicación'
          ..style.border = '0'
          ..style.width = '100%'
          ..style.height = '100%'
          ..loading = 'lazy'
          ..referrerPolicy = 'no-referrer-when-downgrade';
      });
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: MouseRegion(
        onExit: (_) {
          if (_activo) setState(() => _activo = false);
        },
        child: SizedBox(
          height: widget.alto,
          width: double.infinity,
          child: Stack(
            children: [
              Positioned.fill(child: HtmlElementView(viewType: viewType)),
              if (!_activo)
                Positioned.fill(
                  child: PointerInterceptor(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _activo = true),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: const Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.touch_app_outlined, color: Colors.white, size: 18),
                            SizedBox(width: 8),
                            Text('Haz clic para mover o acercar el mapa',
                                style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Calles simuladas para la vista previa del mapa.
class _PlanoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final calle = Paint()
      ..color = Colors.white
      ..strokeWidth = 10;
    final secundaria = Paint()
      ..color = Colors.white.withValues(alpha: 0.7)
      ..strokeWidth = 4;
    for (var x = -40.0; x < size.width + 40; x += 120) {
      canvas.drawLine(Offset(x, 0), Offset(x + 60, size.height), calle);
    }
    for (var y = 30.0; y < size.height; y += 90) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - 20), secundaria);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
