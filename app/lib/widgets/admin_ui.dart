import 'package:flutter/material.dart';

import '../config.dart';
import 'portada_extra.dart';

/// Paleta y piezas visuales compartidas por todo el panel de administración.
class AdminColores {
  static const azul = [Color(0xFF3B82C4), Color(0xFF1B4F8A)];
  static const verde = [Color(0xFF2EB88A), Color(0xFF14785C)];
  static const ambar = [Color(0xFFFFC145), Color(0xFFF08A00)];
  static const violeta = [Color(0xFF9B6BD8), Color(0xFF5A2FA0)];
  static const rojo = [Color(0xFFE53945), Color(0xFF9E1119)];
  static const gris = [Color(0xFF6B7585), Color(0xFF38404D)];

  static const fondo = Color(0xFFF4F1EC);
  static const borde = Color(0xFFE9E4DA);
}

/// Limita el ancho del contenido en pantallas muy anchas y lo centra.
class AdminAncho extends StatelessWidget {
  final Widget child;
  final double max;
  const AdminAncho({super.key, required this.child, this.max = 1680});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: max), child: child),
      );
}

/// Tarjeta blanca con cabecera (ícono, título, acción) para agrupar contenido.
class AdminPanel extends StatelessWidget {
  final String? titulo;
  final String? subtitulo;
  final IconData? icono;
  final List<Color> colores;
  final Widget? accion;
  final Widget child;
  final EdgeInsets padding;
  const AdminPanel({
    super.key,
    this.titulo,
    this.subtitulo,
    this.icono,
    this.colores = AdminColores.rojo,
    this.accion,
    required this.child,
    this.padding = const EdgeInsets.all(22),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AdminColores.borde),
        boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 18, offset: Offset(0, 8))],
      ),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (titulo != null) ...[
            Row(children: [
              if (icono != null) ...[
                InsigniaIcono(icono: icono, tam: 40, colores: colores),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo!,
                      style: const TextStyle(
                          fontSize: 16.5, fontWeight: FontWeight.w900, color: AppColors.char)),
                  if (subtitulo != null)
                    Text(subtitulo!,
                        style: const TextStyle(fontSize: 12.5, color: AppColors.steel)),
                ]),
              ),
              if (accion != null) accion!,
            ]),
            const SizedBox(height: 18),
          ],
          child,
        ],
      ),
    );
  }
}

/// Indicador grande con ícono en degradado y valor destacado.
class KpiTile extends StatelessWidget {
  final String valor;
  final String etiqueta;
  final IconData icono;
  final List<Color> colores;
  final String? nota;
  final VoidCallback? onTap;
  const KpiTile({
    super.key,
    required this.valor,
    required this.etiqueta,
    required this.icono,
    this.colores = AdminColores.rojo,
    this.nota,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) => _tarjeta(c.maxWidth < 220));
  }

  /// [compacta]: tarjeta angosta (2 columnas en celular). Ícono y márgenes más
  /// chicos para que la etiqueta no se corte a mitad de palabra.
  Widget _tarjeta(bool compacta) {
    return MouseRegion(
      cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          clipBehavior: Clip.hardEdge,
          padding: EdgeInsets.all(compacta ? 14 : 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AdminColores.borde),
            boxShadow: [
              BoxShadow(color: colores.first.withValues(alpha: 0.12), blurRadius: 22, offset: const Offset(0, 10)),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                right: -22,
                bottom: -26,
                child: Icon(icono, size: 110, color: colores.first.withValues(alpha: 0.07)),
              ),
              Row(children: [
                InsigniaIcono(icono: icono, tam: compacta ? 38 : 54, colores: colores),
                SizedBox(width: compacta ? 10 : 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(valor,
                          style: const TextStyle(
                              fontSize: 28, fontWeight: FontWeight.w900, color: AppColors.char, height: 1.05)),
                    ),
                    const SizedBox(height: 2),
                    Text(etiqueta,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: compacta ? 12 : 13, color: AppColors.steel, height: 1.25)),
                    if (nota != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(nota!,
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w800, color: colores.last)),
                      ),
                  ]),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Etiqueta de estado (Disponible, Pendiente, etc.).
class PillEstado extends StatelessWidget {
  final String texto;
  final Color color;
  final IconData? icono;
  const PillEstado(this.texto, this.color, {super.key, this.icono});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icono != null) ...[Icon(icono, size: 13, color: color), const SizedBox(width: 5)],
          Text(texto, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: color)),
        ]),
      );
}

/// Banner de bienvenida o de sección con degradado oscuro y círculos decorativos.
/// Fotos de fondo de los encabezados del panel (una por sección, del rubro
/// del local). Si se agrega una foto real de la sucursal en
/// assets/images/local_maykel2.jpg (y en pubspec.yaml), basta cambiarla aquí.
class FondosPanel {
  static const inicio = 'assets/images/repuestos/aceites.webp';
  static const catalogo = 'assets/images/repuestos/filtro_aire.webp';
  static const stock = 'assets/images/repuestos/bateria.webp';
  static const reservas = 'assets/images/repuestos/frenos.webp';
  static const usuarios = 'assets/images/repuestos/encendido.webp';
  static const analitica = 'assets/images/repuestos/luces.webp';
  static const configuracion = 'assets/images/repuestos/radiador.webp';
}

class AdminHero extends StatelessWidget {
  final String titulo;
  final String subtitulo;
  final IconData icono;
  final Widget? derecha;
  final List<Color> colores;

  /// Foto de fondo (asset). Se oscurece con un degradado para que el texto se lea.
  final String? imagen;

  /// Muestra el logo de Maykel Repuestos 2 en lugar del ícono de la sección.
  final bool logo;
  const AdminHero({
    super.key,
    required this.titulo,
    required this.subtitulo,
    required this.icono,
    this.derecha,
    this.imagen,
    this.logo = false,
    this.colores = const [Color(0xFF1A1A1C), Color(0xFF5A0F16)],
  });

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return Container(
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(colors: colores, begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 26, offset: Offset(0, 12))],
      ),
      child: Stack(
        children: [
          if (imagen != null) ...[
            Positioned.fill(
              child: Image.asset(
                imagen!,
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
                // Se decodifica al ancho en que se muestra: liviano en memoria.
                cacheWidth: (1400 * ratio).round().clamp(600, 2200),
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
            // Degradado: carbón casi opaco a la izquierda (texto legible) y rojo
            // traslúcido a la derecha, donde se deja ver la foto.
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      const Color(0xFF141416).withValues(alpha: 0.94),
                      const Color(0xFF2A0D11).withValues(alpha: 0.82),
                      const Color(0xFF7A1018).withValues(alpha: 0.45),
                    ],
                    stops: const [0, 0.55, 1],
                  ),
                ),
              ),
            ),
            // Línea roja inferior, como la barra de la página pública.
            const Positioned(left: 0, right: 0, bottom: 0, height: 4, child: ColoredBox(color: AppColors.red)),
          ] else ...[
            Positioned(
                right: -40,
                top: -60,
                child: Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.06)))),
            Positioned(
                right: 120,
                bottom: -90,
                child: Container(
                    width: 180,
                    height: 180,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.red.withValues(alpha: 0.18)))),
          ],
          Padding(
            padding: MediaQuery.sizeOf(context).width < 600
                ? const EdgeInsets.all(18)
                : const EdgeInsets.symmetric(horizontal: 30, vertical: 26),
            child: LayoutBuilder(builder: (context, c) {
            // En pantallas angostas (celular) los botones bajan bajo el título;
            // si no, le quitan todo el ancho al texto.
            final angosto = c.maxWidth < 640;
            final textos = Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: angosto ? 21 : 26,
                        fontWeight: FontWeight.w900,
                        height: 1.15)),
                const SizedBox(height: 4),
                Text(subtitulo, style: TextStyle(color: Colors.white70, fontSize: angosto ? 13 : 14.5)),
              ]),
            );
            // En celular el logo (ancho) va sobre el saludo para no aplastar el texto.
            final cabecera = logo && angosto
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const _LogoMaykel(alto: 46),
                    const SizedBox(height: 14),
                    Row(children: [textos]),
                  ])
                : Row(children: [
                    if (logo) _LogoMaykel(alto: 64) else InsigniaIcono(icono: icono, tam: angosto ? 48 : 62),
                    SizedBox(width: angosto ? 14 : 20),
                    textos,
                    if (!angosto && derecha != null) derecha!,
                  ]);
            if (!angosto || derecha == null) return cabecera;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              cabecera,
              const SizedBox(height: 16),
              derecha!,
            ]);
            }),
          ),
        ],
      ),
    );
  }
}

/// Logo de Maykel Repuestos 2 en una placa blanca con brillo rojo.
class _LogoMaykel extends StatelessWidget {
  final double alto;
  const _LogoMaykel({required this.alto});

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return Container(
      height: alto,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: AppColors.red.withValues(alpha: 0.45), blurRadius: 18, offset: const Offset(0, 6)),
        ],
      ),
      child: Image.asset(
        'assets/images/logo_maykel.jpg',
        height: alto - 12,
        cacheHeight: ((alto - 12) * ratio).round(),
        filterQuality: FilterQuality.medium,
        fit: BoxFit.contain,
      ),
    );
  }
}

/// Mensaje cuando no hay datos.
class VacioAdmin extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String? texto;
  final Widget? accion;
  const VacioAdmin({super.key, required this.icono, required this.titulo, this.texto, this.accion});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icono, size: 52, color: AppColors.red.withValues(alpha: 0.35)),
            const SizedBox(height: 12),
            Text(titulo,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.char)),
            if (texto != null) ...[
              const SizedBox(height: 6),
              Text(texto!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.steel)),
            ],
            if (accion != null) ...[const SizedBox(height: 16), accion!],
          ]),
        ),
      );
}

/// Barra horizontal de progreso con etiqueta (para distribuciones).
class BarraProgreso extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final double fraccion;
  final Color color;
  const BarraProgreso(
      {super.key, required this.etiqueta, required this.valor, required this.fraccion, required this.color});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          Row(children: [
            Expanded(
                child: Text(etiqueta,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.char))),
            Text(valor, style: const TextStyle(fontSize: 13, color: AppColors.steel, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: fraccion.clamp(0, 1).toDouble()),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
                minHeight: 9,
                backgroundColor: color.withValues(alpha: 0.12),
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ),
        ]),
      );
}
