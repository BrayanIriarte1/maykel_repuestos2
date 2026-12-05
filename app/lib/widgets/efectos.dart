import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';

/// Ancho máximo del contenido para que no se estire en pantallas grandes.
const double kAnchoMaximo = 1480;

/// Centra el contenido y limita su ancho.
class Centrado extends StatelessWidget {
  final Widget child;
  const Centrado({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kAnchoMaximo),
          child: child,
        ),
      );
}

/// true si el widget está (aunque sea en parte) dentro de la pantalla.
/// Las animaciones continuas lo usan para no gastar batería/CPU cuando no se ven.
bool enPantalla(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return false;
  final arriba = box.localToGlobal(Offset.zero).dy;
  final alto = MediaQuery.sizeOf(context).height;
  return arriba < alto && arriba + box.size.height > 0;
}

/// Avisa cuando un widget entra o sale de la pantalla al hacer scroll, para
/// DETENER sus animaciones continuas mientras no se ve.
///
/// Importante en Flutter Web: un Ticker o AnimationController en marcha pide un
/// cuadro nuevo en cada refresco aunque no cambie nada, y cada cuadro vuelve a
/// componer la escena completa. Con solo "no mover" el contenido fuera de
/// pantalla el navegador seguía ocupado ~40 % en reposo; detenerlos lo deja en 0.
mixin PausaFueraDePantalla<T extends StatefulWidget> on State<T> {
  ScrollPosition? _posicionVigilada;
  bool _visibleEnPantalla = false;

  /// true mientras el widget está (aunque sea en parte) a la vista.
  bool get visibleEnPantalla => _visibleEnPantalla;

  /// Se llama solo cuando cambia la visibilidad (no en cada scroll).
  void alCambiarVisibilidad(bool visible);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final pos = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (!identical(pos, _posicionVigilada)) {
      _posicionVigilada?.removeListener(_revisarVisibilidad);
      _posicionVigilada = pos?..addListener(_revisarVisibilidad);
    }
    // El tamaño y la posición se conocen recién después del primer cuadro.
    WidgetsBinding.instance.addPostFrameCallback((_) => _revisarVisibilidad());
  }

  void _revisarVisibilidad() {
    if (!mounted) return;
    final visible = enPantalla(context);
    if (visible == _visibleEnPantalla) return;
    _visibleEnPantalla = visible;
    alCambiarVisibilidad(visible);
  }

  @override
  void dispose() {
    _posicionVigilada?.removeListener(_revisarVisibilidad);
    super.dispose();
  }
}

/// false cuando la pestaña del navegador está oculta o minimizada.
/// Los refrescos automáticos lo usan para no pedir datos que nadie está viendo.
bool pestanaVisible() {
  final estado = WidgetsBinding.instance.lifecycleState;
  return estado == null || estado == AppLifecycleState.resumed;
}

/// Eleva y agranda levemente el hijo al pasar el mouse.
class HoverLift extends StatefulWidget {
  final Widget Function(BuildContext, bool hover) builder;
  final VoidCallback? onTap;
  const HoverLift({super.key, required this.builder, this.onTap});

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hover = false;
  ScrollPosition? _pos;

  // Al desplazarse la página el mouse queda quieto pero el elemento se mueve:
  // Flutter no avisa que salió, así que se apaga el efecto para que no quede «pegado».
  void _alScroll() {
    if (_hover && mounted) setState(() => _hover = false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pos?.removeListener(_alScroll);
    _pos = Scrollable.maybeOf(context)?.position;
    _pos?.addListener(_alScroll);
  }

  @override
  void dispose() {
    _pos?.removeListener(_alScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          offset: _hover ? const Offset(0, -0.025) : Offset.zero,
          child: widget.builder(context, _hover),
        ),
      ),
    );
  }
}

/// Encabezado de sección: kicker rojo, título y una línea de acento.
class TituloSeccion extends StatelessWidget {
  final String kicker;
  final String titulo;
  final bool oscuro;
  const TituloSeccion({
    super.key,
    required this.kicker,
    required this.titulo,
    this.oscuro = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(kicker.toUpperCase(),
            style: TextStyle(
                color: oscuro ? AppColors.yellow : AppColors.red,
                fontWeight: FontWeight.w800,
                fontSize: 13,
                letterSpacing: 1.8)),
        const SizedBox(height: 8),
        Text(titulo,
            style: TextStyle(
                fontSize: 38,
                height: 1.15,
                fontWeight: FontWeight.w900,
                color: oscuro ? Colors.white : AppColors.char)),
        const SizedBox(height: 14),
        Container(
          width: 76,
          height: 5,
          decoration: BoxDecoration(
              color: AppColors.red, borderRadius: BorderRadius.circular(4)),
        ),
      ],
    );
  }
}

/// Enlace del menú superior: ícono + texto, con subrayado rojo animado al pasar el mouse.
class EnlaceNav extends StatefulWidget {
  final String texto;
  final IconData icono;
  final VoidCallback onTap;
  const EnlaceNav(this.texto, this.icono, this.onTap, {super.key});

  @override
  State<EnlaceNav> createState() => _EnlaceNavState();
}

class _EnlaceNavState extends State<EnlaceNav> {
  bool _hover = false;
  bool _desmontado = false;

  @override
  void dispose() {
    _desmontado = true;
    super.dispose();
  }

  void _poner(bool v) {
    if (!_desmontado && _hover != v) setState(() => _hover = v);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _poner(true),
      onExit: (_) => _poner(false),
      child: GestureDetector(
        onTap: () {
          _poner(false);
          widget.onTap();
        },
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: _hover ? Colors.white.withValues(alpha: 0.08) : Colors.transparent,
            borderRadius: BorderRadius.circular(30),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(widget.icono, size: 18, color: _hover ? AppColors.red : Colors.white54),
                const SizedBox(width: 8),
                Text(widget.texto,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _hover ? Colors.white : Colors.white70)),
              ]),
              const SizedBox(height: 4),
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                height: 3,
                width: _hover ? 34 : 0,
                decoration: BoxDecoration(
                    color: AppColors.red, borderRadius: BorderRadius.circular(3)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ícono según la categoría del producto.
IconData iconoCategoria(String categoria) {
  final c = categoria.toLowerCase();
  if (c.contains('filtro')) return Icons.filter_alt_outlined;
  if (c.contains('freno')) return Icons.album_outlined;
  if (c.contains('minero') || c.contains('faena')) return Icons.engineering_outlined;
  if (c.contains('motor') || c.contains('distrib')) return Icons.settings_suggest_outlined;
  if (c.contains('suspens') || c.contains('direcc')) return Icons.swap_vert_circle_outlined;
  if (c.contains('electr')) return Icons.bolt_outlined;
  return Icons.build_circle_outlined;
}

/// Desplazamiento de la página con el teclado y barra de desplazamiento visible.
///
/// Flechas ↑ ↓, Re Pág / Av Pág, Espacio (Mayús+Espacio sube), Inicio y Fin
/// mueven la página. Si el foco está en un campo de texto (por ejemplo el
/// buscador), las teclas siguen escribiendo y moviendo el cursor como siempre.
/// La barra es más gruesa y con el rojo de la marca para que se vea a simple vista.
///
/// Escucha el teclado de forma global (no depende de dónde esté el foco), pero
/// solo actúa si esta pantalla es la que está al frente (sin diálogos abiertos
/// ni el panel encima) y nadie está escribiendo en un campo.
class DesplazamientoConTeclado extends StatefulWidget {
  final ScrollController controller;
  final Widget child;
  const DesplazamientoConTeclado({super.key, required this.controller, required this.child});

  @override
  State<DesplazamientoConTeclado> createState() => _DesplazamientoConTecladoState();
}

class _DesplazamientoConTecladoState extends State<DesplazamientoConTeclado> {
  /// Destino de la animación en curso: las pulsaciones seguidas se suman.
  double? _destino;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_tecla);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_tecla);
    super.dispose();
  }

  bool get _escribiendo {
    final f = FocusManager.instance.primaryFocus;
    return f?.context?.widget is EditableText;
  }

  void _mover(double delta) {
    final c = widget.controller;
    final p = c.position;
    final base = (_destino != null && p.isScrollingNotifier.value) ? _destino! : p.pixels;
    final destino = (base + delta).clamp(p.minScrollExtent, p.maxScrollExtent);
    _destino = destino;
    c.animateTo(destino, duration: const Duration(milliseconds: 180), curve: Curves.easeOutCubic);
  }

  bool _tecla(KeyEvent e) {
    if (e is KeyUpEvent || !mounted || _escribiendo || !widget.controller.hasClients) return false;
    // Con un diálogo abierto o el panel admin encima, las teclas no son de la página.
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    final p = widget.controller.position;
    final alto = p.viewportDimension;
    final k = e.logicalKey;
    final mayus = HardwareKeyboard.instance.isShiftPressed;
    if (k == LogicalKeyboardKey.arrowDown) {
      _mover(100);
    } else if (k == LogicalKeyboardKey.arrowUp) {
      _mover(-100);
    } else if (k == LogicalKeyboardKey.pageDown || (k == LogicalKeyboardKey.space && !mayus)) {
      _mover(alto * 0.85);
    } else if (k == LogicalKeyboardKey.pageUp || (k == LogicalKeyboardKey.space && mayus)) {
      _mover(-alto * 0.85);
    } else if (k == LogicalKeyboardKey.home) {
      _destino = null;
      _mover(-p.pixels);
    } else if (k == LogicalKeyboardKey.end) {
      _destino = null;
      _mover(p.maxScrollExtent - p.pixels);
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return RawScrollbar(
      controller: widget.controller,
      thumbVisibility: true,
      interactive: true,
      thickness: 10,
      radius: const Radius.circular(8),
      thumbColor: AppColors.red.withValues(alpha: 0.75),
      trackVisibility: true,
      trackColor: Colors.black.withValues(alpha: 0.06),
      trackBorderColor: Colors.transparent,
      child: ScrollConfiguration(
        // Se oculta la barra por defecto para no mostrar dos.
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: widget.child,
      ),
    );
  }
}

/// Teclado y barra de desplazamiento para el panel administrativo.
///
/// Cada sección del panel tiene su propia lista desplazable (sin un
/// controlador común), así que se busca la lista vertical principal de la
/// sección visible (la de mayor alto) y se mueve esa. Mismas teclas que en la
/// página pública. La barra se muestra siempre, en rojo y más gruesa.
class TecladoPanel extends StatefulWidget {
  final Widget child;
  const TecladoPanel({super.key, required this.child});

  @override
  State<TecladoPanel> createState() => _TecladoPanelState();
}

class _TecladoPanelState extends State<TecladoPanel> {
  double? _destino;
  ScrollPosition? _ultima;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_tecla);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_tecla);
    super.dispose();
  }

  /// Lista vertical más alta dentro del panel (la de la sección activa).
  ScrollPosition? _principal() {
    ScrollPosition? mejor;
    void visitar(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final s = e.state as ScrollableState;
        final p = s.position;
        if (axisDirectionToAxis(s.axisDirection) == Axis.vertical &&
            p.hasContentDimensions &&
            p.hasViewportDimension &&
            p.maxScrollExtent > 0 &&
            (mejor == null || p.viewportDimension > mejor!.viewportDimension)) {
          mejor = p;
        }
      }
      e.visitChildElements(visitar);
    }

    (context as Element).visitChildElements(visitar);
    return mejor;
  }

  bool _tecla(KeyEvent e) {
    if (e is KeyUpEvent || !mounted) return false;
    if (FocusManager.instance.primaryFocus?.context?.widget is EditableText) return false;
    if (ModalRoute.of(context)?.isCurrent == false) return false; // diálogo abierto
    final k = e.logicalKey;
    final mayus = HardwareKeyboard.instance.isShiftPressed;
    final teclas = {
      LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.pageDown,
      LogicalKeyboardKey.pageUp, LogicalKeyboardKey.home, LogicalKeyboardKey.end,
    };
    // Espacio solo si no hay un botón u otro control con el foco (lo activaría).
    final espacioLibre = k == LogicalKeyboardKey.space &&
        (FocusManager.instance.primaryFocus == null ||
            FocusManager.instance.primaryFocus == FocusManager.instance.rootScope ||
            FocusManager.instance.primaryFocus is FocusScopeNode);
    if (!teclas.contains(k) && !espacioLibre) return false;
    final p = _principal();
    if (p == null) return false;
    if (!identical(p, _ultima)) _destino = null;
    _ultima = p;
    final alto = p.viewportDimension;
    double delta;
    if (k == LogicalKeyboardKey.arrowDown) {
      delta = 100;
    } else if (k == LogicalKeyboardKey.arrowUp) {
      delta = -100;
    } else if (k == LogicalKeyboardKey.pageDown || (k == LogicalKeyboardKey.space && !mayus)) {
      delta = alto * 0.85;
    } else if (k == LogicalKeyboardKey.pageUp || (k == LogicalKeyboardKey.space && mayus)) {
      delta = -alto * 0.85;
    } else if (k == LogicalKeyboardKey.home) {
      _destino = null;
      delta = -p.pixels;
    } else {
      _destino = null;
      delta = p.maxScrollExtent - p.pixels;
    }
    final base = (_destino != null && p.isScrollingNotifier.value) ? _destino! : p.pixels;
    final destino = (base + delta).clamp(p.minScrollExtent, p.maxScrollExtent);
    _destino = destino;
    p.animateTo(destino, duration: const Duration(milliseconds: 180), curve: Curves.easeOutCubic);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    // Barra visible en todas las listas del panel (antes solo aparecía al
    // pasar el mouse y costaba encontrarla).
    return Theme(
      data: Theme.of(context).copyWith(
        scrollbarTheme: ScrollbarThemeData(
          thumbVisibility: WidgetStateProperty.all(true),
          trackVisibility: WidgetStateProperty.all(true),
          thickness: WidgetStateProperty.all(10),
          radius: const Radius.circular(8),
          thumbColor: WidgetStateProperty.resolveWith((s) =>
              AppColors.red.withValues(alpha: s.contains(WidgetState.dragged) || s.contains(WidgetState.hovered) ? 0.9 : 0.6)),
          trackColor: WidgetStateProperty.all(Colors.black.withValues(alpha: 0.05)),
          trackBorderColor: WidgetStateProperty.all(Colors.transparent),
          crossAxisMargin: 2,
        ),
      ),
      child: widget.child,
    );
  }
}
