import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../config.dart';
import '../models.dart';
import 'diseno.dart';

/// Logo de una red o servicio (assets/images/iconos/`nombre`.svg) pintado de [color].
class IconoMarca extends StatelessWidget {
  final String nombre;
  final double size;
  final Color color;
  const IconoMarca(this.nombre, {super.key, this.size = 22, this.color = Colors.white});

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
        'assets/images/iconos/$nombre.svg',
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      );
}

/// Logo de WhatsApp: círculo verde con el ícono oficial en blanco.
class LogoWhatsapp extends StatelessWidget {
  final double size;
  const LogoWhatsapp({super.key, this.size = 30});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: Color(0xFF25D366), shape: BoxShape.circle),
        child: IconoMarca('whatsapp', size: size * 0.62),
      );
}

/// Ícono dentro de un círculo con degradado, anillo y brillo.
class InsigniaIcono extends StatelessWidget {
  final IconData? icono;
  final Widget? hijo;
  final double tam;
  final List<Color> colores;
  const InsigniaIcono({
    super.key,
    this.icono,
    this.hijo,
    this.tam = 64,
    this.colores = const [AppColors.red, AppColors.redDark],
  });

  @override
  Widget build(BuildContext context) => Container(
        width: tam,
        height: tam,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
              colors: colores, begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: Border.all(color: Colors.white.withValues(alpha: 0.45), width: 2.5),
          boxShadow: [
            BoxShadow(
                color: colores.first.withValues(alpha: 0.45),
                blurRadius: 18,
                offset: const Offset(0, 8)),
          ],
        ),
        child: hijo ?? Icon(icono, color: Colors.white, size: tam * 0.48),
      );
}

/// Número que sube de 0 al valor cuando entra en pantalla.
class ContadorAnimado extends StatefulWidget {
  final int valor;
  final String sufijo;
  final TextStyle estilo;
  const ContadorAnimado(
      {super.key, required this.valor, this.sufijo = '', required this.estilo});

  @override
  State<ContadorAnimado> createState() => _ContadorAnimadoState();
}

class _ContadorAnimadoState extends State<ContadorAnimado> {
  bool _activo = false;
  ScrollPosition? _pos;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pos?.removeListener(_revisar);
    _pos = Scrollable.maybeOf(context)?.position;
    _pos?.addListener(_revisar);
    WidgetsBinding.instance.addPostFrameCallback((_) => _revisar());
  }

  @override
  void dispose() {
    _pos?.removeListener(_revisar);
    super.dispose();
  }

  void _revisar() {
    if (_activo || !mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    if (box.localToGlobal(Offset.zero).dy < MediaQuery.sizeOf(context).height * 0.95) {
      _pos?.removeListener(_revisar);
      setState(() => _activo = true);
    }
  }

  static String _miles(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: _activo ? widget.valor.toDouble() : 0),
        duration: const Duration(milliseconds: 1500),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Text('${_miles(v.round())}${widget.sufijo}', style: widget.estilo),
      );
}

/// Paginador numérico: « 1 2 3 … 12 ».
class Paginador extends StatelessWidget {
  final int pagina;
  final int total;
  final ValueChanged<int> onPagina;
  const Paginador({super.key, required this.pagina, required this.total, required this.onPagina});

  Widget _boton(String texto, {int? destino, bool activo = false, IconData? icono}) {
    final habilitado = destino != null && destino != pagina;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: habilitado ? () => onPagina(destino) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: activo ? AppColors.red : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: activo ? AppColors.red : AppColors.paper2),
            boxShadow: activo
                ? [BoxShadow(color: AppColors.red.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))]
                : null,
          ),
          // Center con factor 1: el botón mide lo que su contenido (mínimo 42 px)
          // y no se estira a todo el ancho disponible.
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: icono != null
                ? Icon(icono, size: 20, color: destino == null ? AppColors.paper2 : AppColors.char)
                : Text(texto,
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: activo ? Colors.white : AppColors.char)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (total <= 1) return const SizedBox.shrink();
    final paginas = <int>{1, total, pagina - 1, pagina, pagina + 1}
        .where((p) => p >= 1 && p <= total)
        .toList()
      ..sort();
    final hijos = <Widget>[
      _boton('', icono: Icons.chevron_left, destino: pagina > 1 ? pagina - 1 : null),
    ];
    for (var i = 0; i < paginas.length; i++) {
      if (i > 0 && paginas[i] - paginas[i - 1] > 1) {
        hijos.add(const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text('…', style: TextStyle(color: AppColors.steel, fontWeight: FontWeight.w800))));
      }
      hijos.add(_boton('${paginas[i]}', destino: paginas[i], activo: paginas[i] == pagina));
    }
    hijos.add(_boton('', icono: Icons.chevron_right, destino: pagina < total ? pagina + 1 : null));
    return Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 8,
        children: hijos);
  }
}

/// Mensaje con que se abre el chat al tocar «Escríbenos».
const mensajeWhatsappConsulta = 'Hola Maykel Repuestos 2, me gustaría hacer una consulta sobre un repuesto.';

/// Enlace a WhatsApp del local con un mensaje ya escrito.
Uri enlaceWhatsapp([String texto = mensajeWhatsappConsulta]) =>
    Uri.parse('https://wa.me/${SiteContent.actual.contactoWhatsapp}?text=${Uri.encodeComponent(texto)}');

/// Estado del local según el horario publicado (zona horaria de Chile).
/// Primer tramo del horario: lunes a viernes; segundo: sábado; domingo cerrado.
class EstadoHorario {
  final bool abierto;

  /// Texto corto del estado: «Atendiendo ahora» o «Fuera de horario».
  final String titulo;

  /// Complemento: hasta qué hora se atiende o cuándo se vuelve a abrir.
  final String detalle;
  const EstadoHorario(this.abierto, this.titulo, this.detalle);

  static const _dias = ['', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

  static EstadoHorario? de(String horario, {DateTime? ahora}) {
    // Acepta «9:00 – 18:30» y también «9:00 AM – 18:30 PM».
    final tramos = RegExp(r'(\d{1,2}):(\d{2})\s*(?:[AaPp]\.?\s*[Mm]\.?)?\s*[–-]\s*(\d{1,2}):(\d{2})')
        .allMatches(horario)
        .toList();
    if (tramos.isEmpty) return null;
    final utc = (ahora ?? DateTime.now()).toUtc();
    // Chile: UTC-3 en horario de verano (sept-abril) y UTC-4 el resto.
    final chile = utc.subtract(Duration(hours: (utc.month >= 5 && utc.month <= 8) ? 4 : 3));
    String hora(RegExpMatch m, int h, int mi) => '${int.parse(m.group(h)!)}:${m.group(mi)}';
    int minutos(RegExpMatch m, int h, int mi) => int.parse(m.group(h)!) * 60 + int.parse(m.group(mi)!);
    // Tramo de cada día de la semana (1 = lunes ... 7 = domingo).
    RegExpMatch? tramoDe(int dia) {
      if (dia <= 5) return tramos.first;
      if (dia == 6) return tramos.length > 1 ? tramos[1] : null;
      return null;
    }

    final hoy = chile.weekday;
    final ahoraMin = chile.hour * 60 + chile.minute;
    final tramoHoy = tramoDe(hoy);
    if (tramoHoy != null) {
      final abre = minutos(tramoHoy, 1, 2);
      final cierra = minutos(tramoHoy, 3, 4);
      if (ahoraMin >= abre && ahoraMin < cierra) {
        return EstadoHorario(true, 'Atendiendo ahora', 'Hasta las ${hora(tramoHoy, 3, 4)}');
      }
      if (ahoraMin < abre) {
        return EstadoHorario(false, 'Fuera de horario', 'Abrimos hoy ${hora(tramoHoy, 1, 2)}');
      }
    }
    // Busca el próximo día con atención (el domingo no se abre).
    for (var i = 1; i <= 7; i++) {
      final dia = (hoy - 1 + i) % 7 + 1;
      final tramo = tramoDe(dia);
      if (tramo == null) continue;
      final cuando = i == 1 ? 'mañana ${_dias[dia]}' : 'el ${_dias[dia]}';
      return EstadoHorario(false, 'Fuera de horario', 'Abrimos $cuando ${hora(tramo, 1, 2)}');
    }
    return null;
  }
}

/// Cinta de horario y datos de la sucursal que se desplaza sola (barra superior).
class HorarioMarquesina extends StatelessWidget {
  const HorarioMarquesina({super.key});

  @override
  Widget build(BuildContext context) {
    final c = SiteContent.actual;
    final estado = EstadoHorario.de(c.contactoHorario);
    final lineas = c.contactoHorario.split(RegExp(r'[\n;]')).map((e) => e.trim()).where((e) => e.isNotEmpty);
    Widget chip(IconData i, String t, {Color color = Colors.white70, FontWeight peso = FontWeight.w600}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(i, size: 16, color: AppColors.yellow),
            const SizedBox(width: 8),
            Text(t, style: TextStyle(color: color, fontSize: 14, fontWeight: peso)),
          ]),
        );
    final items = <Widget>[
      if (estado != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: (estado.abierto ? AppColors.ok : AppColors.bad).withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: (estado.abierto ? const Color(0xFF58D68D) : const Color(0xFFFF7B7B))),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.circle, size: 10, color: estado.abierto ? const Color(0xFF58D68D) : const Color(0xFFFF7B7B)),
              const SizedBox(width: 8),
              Text('${estado.titulo.toUpperCase()} · ${estado.detalle}',
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      for (final l in lineas) chip(Icons.schedule, l),
      chip(Icons.place_outlined, c.contactoDireccion),
      chip(Icons.event_available_outlined, 'Reserva online y retira en tienda'),
      chip(Icons.chat_bubble_outline, 'WhatsApp +${c.contactoWhatsapp}'),
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          border: Border.all(color: Colors.white12),
          borderRadius: BorderRadius.circular(30),
        ),
        // Difuminado de los bordes con un degradado encima (no ShaderMask, que
        // obligaba a recomponer la cinta completa en cada cuadro).
        child: Stack(children: [
          Marquesina(items: items, alto: 46, velocidad: 38, fondo: Colors.transparent),
          for (final izquierda in [true, false])
            Positioned(
              left: izquierda ? 0 : null,
              right: izquierda ? null : 0,
              top: 0,
              bottom: 0,
              width: 56,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: izquierda ? Alignment.centerLeft : Alignment.centerRight,
                      end: izquierda ? Alignment.centerRight : Alignment.centerLeft,
                      colors: [const Color(0xFF1F1416), const Color(0xFF1F1416).withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
