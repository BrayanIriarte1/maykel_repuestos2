import 'package:flutter/material.dart';

import '../config.dart';
import '../models.dart';
import 'catalogo_tecnico.dart';
import 'diseno.dart';
import 'efectos.dart';

/// Tarjeta de producto del catálogo público: foto (o ícono de la categoría),
/// código copiable, estado del stock con barritas, nombre, vehículo y botón.
/// Con [compacta] se adapta a dos columnas en el celular.
class ProductCard extends StatelessWidget {
  final Repuesto producto;
  final VoidCallback onReservar;

  /// Si se entrega, un producto agotado muestra «Me interesa» (registra demanda).
  final VoidCallback? onMeInteresa;
  final bool compacta;

  const ProductCard({
    super.key,
    required this.producto,
    required this.onReservar,
    this.onMeInteresa,
    this.compacta = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = producto;
    final agotado = p.stock <= 0;
    final foto = fotoDe(p);
    final referencial = esFotoReferencial(p);
    final n = nivelStock(p.stock);
    final vehiculo = [p.marca, p.modelo]
        .where((e) => e.isNotEmpty && e != 'General' && e != 'Compatible')
        .join(' · ');
    final altoFoto = compacta ? 118.0 : 156.0;

    return RepaintBoundary(
      child: HoverLift(
        builder: (context, hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: hover ? AppColors.red.withValues(alpha: 0.55) : const Color(0xFFEDE8DF)),
            boxShadow: [
              BoxShadow(
                color: hover ? const Color(0x38D91E2B) : const Color(0x12000000),
                blurRadius: hover ? 30 : 12,
                offset: Offset(0, hover ? 14 : 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ---------- Imagen ----------
              SizedBox(
                height: altoFoto,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: agotado
                              ? const [Color(0xFF3A3A3D), Color(0xFF1A1A1C)]
                              : const [Color(0xFF5A1018), Color(0xFF1A1A1C)],
                        ),
                      ),
                    ),
                    if (foto != null)
                      AnimatedScale(
                        scale: hover ? 1.07 : 1,
                        duration: const Duration(milliseconds: 520),
                        curve: Curves.easeOutCubic,
                        child: agotado
                            ? ColorFiltered(
                                colorFilter: const ColorFilter.mode(Colors.grey, BlendMode.saturation),
                                child: Image(image: foto, fit: BoxFit.cover, errorBuilder: _sinFoto),
                              )
                            : Image(image: foto, fit: BoxFit.cover, errorBuilder: _sinFoto),
                      )
                    else
                      Center(
                        child: AnimatedScale(
                          scale: hover ? 1.12 : 1,
                          duration: const Duration(milliseconds: 260),
                          child: Icon(iconoCategoria(p.categoria),
                              color: Colors.white.withValues(alpha: 0.28), size: compacta ? 40 : 54),
                        ),
                      ),
                    // Velo para que el texto encima siempre se lea.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x80000000), Color(0x00000000), Color(0x00000000), Color(0x8C000000)],
                          stops: [0, 0.38, 0.6, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      top: 10,
                      right: compacta ? 10 : 110,
                      child: Align(alignment: Alignment.centerLeft, child: CodigoCopiable(sku: p.sku)),
                    ),
                    if (!compacta)
                      Positioned(right: 10, top: 10, child: _EstadoPill(texto: n.texto, color: n.color)),
                    Positioned(
                      left: 10,
                      bottom: 10,
                      right: 40,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _CategoriaPill(categoria: p.categoria, compacta: compacta),
                      ),
                    ),
                    if (referencial)
                      const Positioned(
                        right: 10,
                        bottom: 10,
                        child: Tooltip(
                          message: 'Imagen referencial',
                          child: Icon(Icons.photo_camera_back_outlined, size: 16, color: Colors.white70),
                        ),
                      ),
                    // Línea de acento que crece al pasar el mouse.
                    Positioned(
                      left: 0,
                      bottom: 0,
                      height: 3,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        width: hover ? 400 : 0,
                        color: AppColors.red,
                      ),
                    ),
                  ],
                ),
              ),
              // ---------- Datos ----------
              Padding(
                padding: EdgeInsets.fromLTRB(compacta ? 11 : 15, compacta ? 10 : 13, compacta ? 11 : 15, compacta ? 11 : 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: compacta ? 36 : 40,
                      child: Text(
                        p.nombre,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compacta ? 13 : 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.char,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 18,
                      child: Row(children: [
                        BarrasStock(stock: p.stock),
                        const SizedBox(width: 6),
                        Text(n.texto,
                            style: TextStyle(color: n.color, fontSize: 12, fontWeight: FontWeight.w800)),
                        if (vehiculo.isNotEmpty && !compacta) ...[
                          const SizedBox(width: 10),
                          const Icon(Icons.directions_car_filled_outlined, size: 14, color: AppColors.steel),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(vehiculo,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: AppColors.steel)),
                          ),
                        ],
                      ]),
                    ),
                    SizedBox(height: compacta ? 10 : 14),
                    _BotonTarjeta(
                      agotado: agotado,
                      hover: hover,
                      compacta: compacta,
                      onPressed: agotado ? onMeInteresa : onReservar,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _sinFoto(BuildContext _, Object __, StackTrace? ___) => const SizedBox.shrink();
}

class _EstadoPill extends StatelessWidget {
  final String texto;
  final Color color;
  const _EstadoPill({required this.texto, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 4, 9, 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(texto,
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

class _CategoriaPill extends StatelessWidget {
  final String categoria;
  final bool compacta;
  const _CategoriaPill({required this.categoria, required this.compacta});

  @override
  Widget build(BuildContext context) {
    final texto = categoria.isEmpty ? 'General' : categoria;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 9, 4),
      decoration: BoxDecoration(
        color: AppColors.red,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(iconoCategoria(categoria), size: 13, color: Colors.white),
        const SizedBox(width: 5),
        Flexible(
          child: Text(texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: Colors.white,
                  fontSize: compacta ? 10.5 : 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2)),
        ),
      ]),
    );
  }
}

class _BotonTarjeta extends StatelessWidget {
  final bool agotado;
  final bool hover;
  final bool compacta;
  final VoidCallback? onPressed;
  const _BotonTarjeta({
    required this.agotado,
    required this.hover,
    required this.compacta,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final texto = agotado
        ? (compacta ? 'Me interesa' : 'Agotado · Me interesa')
        : (compacta ? 'Reservar' : 'Agregar a reserva');
    final fondo = agotado ? (hover ? AppColors.char : const Color(0xFFF1EEE8)) : (hover ? AppColors.redDark : AppColors.red);
    final frente = agotado && !hover ? AppColors.char : Colors.white;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: compacta ? 38 : 44,
          decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(agotado ? Icons.notifications_active_outlined : Icons.add_shopping_cart_rounded,
                size: compacta ? 15 : 17, color: frente),
            const SizedBox(width: 7),
            Flexible(
              child: Text(texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: frente, fontWeight: FontWeight.w800, fontSize: compacta ? 12.5 : 13.5)),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: hover && !compacta
                  ? Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(Icons.arrow_forward_rounded, size: 16, color: frente),
                    )
                  : const SizedBox.shrink(),
            ),
          ]),
        ),
      ),
    );
  }
}
