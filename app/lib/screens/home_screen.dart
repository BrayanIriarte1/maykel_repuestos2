import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api_service.dart';
import '../config.dart';
import '../models.dart';
import '../utils/carrito.dart';
import '../widgets/admin_login_dialog.dart';
import '../widgets/carrusel_productos.dart';
import '../widgets/catalogo_tecnico.dart';
import '../widgets/cinta_marcas.dart';
import '../widgets/diseno.dart';
import '../widgets/efectos.dart';
import '../widgets/flyer_sucursal.dart';
import '../widgets/mapa_ubicacion.dart';
import '../widgets/portada_extra.dart';
import '../widgets/product_card.dart';
import '../widgets/reserva_dialog.dart';
import 'aviso_legal_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _historiaKey = GlobalKey();
  final _serviciosKey = GlobalKey();
  final _catalogoKey = GlobalKey();
  final _contactoKey = GlobalKey();
  final _scrollController = ScrollController();
  final _busquedaCtrl = TextEditingController();

  List<Repuesto> _productos = []; // pool para carruseles y hero
  bool _cargando = true;
  String? _error;

  // Catálogo paginado desde el servidor
  List<Repuesto> _items = [];
  List<String> _sugerencias = [];
  int _total = 0;
  int _totalGeneral = 0;
  int _pagina = 1;
  bool _cargandoCat = false;
  String? _errorCat;
  static const _porPagina = 8;
  final _resultadosKey = GlobalKey();

  /// Cambia con cada búsqueda nueva: los resultados entran con una animación
  /// escalonada (el refresco silencioso no la repite).
  int _generacion = 0;
  bool _vistaLista = false;

  String _busqueda = '';
  String? _marca;
  String? _modelo;
  String? _categoria;
  bool _soloDisponibles = false;
  List<(String, int)> _marcas = [];
  List<(String, int)> _modelos = [];
  List<String> _categoriasLista = [];
  List<(String, int)> _categoriasConteo = [];
  final _marcasKey = GlobalKey();
  final _categoriasKey = GlobalKey();
  bool _mostrarSubir = false;
  Timer? _debounce;
  Timer? _autoRefresco;
  EstadoInventario? _estadoInv;
  bool _refrescando = false;

  @override
  void initState() {
    super.initState();
    _cargarProductos();
    _cargarContenido();
    _cargarEstado();
    // Lo primero que se ve al abrir la página: el flyer de la casa matriz.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) mostrarFlyerSucursal(context);
    });
    // El stock cambia con cada sincronización (cada 30 min) y con cada venta:
    // el catálogo se actualiza solo cada 2 minutos mientras la pestaña esté abierta.
    _autoRefresco = Timer.periodic(const Duration(minutes: 2), (_) => _refrescarSilencioso());
    _scrollController.addListener(() {
      final mostrar = _scrollController.hasClients && _scrollController.offset > 700;
      if (mostrar != _mostrarSubir) setState(() => _mostrarSubir = mostrar);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _autoRefresco?.cancel();
    _scrollController.dispose();
    _busquedaCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarEstado() async {
    try {
      final e = await ApiService.instance.getEstadoInventario();
      if (mounted) setState(() => _estadoInv = e);
    } catch (_) {
      // El indicador es informativo: si falla simplemente no se muestra.
    }
  }

  /// Vuelve a pedir lo que se está viendo, sin spinners ni perder la posición.
  Future<void> _refrescarSilencioso({bool avisar = false}) async {
    if (_refrescando || _cargandoCat) return;
    setState(() => _refrescando = true);
    try {
      // Las tres consultas son independientes: van en paralelo y se esperan
      // juntas (.wait), así un fallo de cualquiera cae en el catch de abajo.
      final (estado, r, pool) = await (
        ApiService.instance.getEstadoInventario(),
        ApiService.instance.getRepuestosPagina(
          buscar: _busqueda.trim(),
          categoria: _categoria,
          marca: _marca,
          modelo: _modelo,
          soloDisponibles: _soloDisponibles,
          pagina: _pagina,
          limite: _porPagina,
        ),
        ApiService.instance.getRepuestosPagina(limite: 200, soloDisponibles: true),
      ).wait;
      if (!mounted) return;
      setState(() {
        _estadoInv = estado;
        _items = r.items;
        _total = r.total;
        _productos = pool.items;
      });
      if (avisar) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Inventario actualizado.'), duration: Duration(seconds: 2)),
        );
      }
    } catch (_) {
      if (avisar && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo actualizar. Revisa tu conexión.')),
        );
      }
    } finally {
      if (mounted) setState(() => _refrescando = false);
    }
  }

  Future<void> _cargarProductos() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    // Filtros y página del catálogo no dependen del grupo de destacados: se
    // piden a la vez (antes esperaban a que llegara, una cadena de 4 viajes).
    _cargarFiltros();
    _buscarCatalogo();
    try {
      final pool = await ApiService.instance
          .getRepuestosPagina(limite: 200, soloDisponibles: true);
      if (!mounted) return;
      setState(() {
        // Si los "variados" llegaron antes, se conservan al final sin repetir.
        final ids = pool.items.map((p) => p.id).toSet();
        _productos = [...pool.items, ..._productos.where((p) => !ids.contains(p.id))];
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _cargando = false;
      });
    }
  }

  Future<void> _cargarFiltros() async {
    try {
      // En paralelo y esperadas juntas (.wait): un fallo de cualquiera cae en el catch.
      final (f, cats) = await (
        ApiService.instance.getFiltrosCatalogo(marca: _marca),
        ApiService.instance.getCategorias(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _marcas = f.marcas;
        _modelos = f.modelos;
        _categoriasConteo = f.categorias;
        _categoriasLista = cats;
      });
      _cargarVariados();
    } catch (_) {
      // Los filtros son opcionales: si fallan, el catálogo sigue con búsqueda por texto.
    }
  }

  /// Suma al grupo de los carruseles productos de las categorías más populares con foto,
  /// para que no sean siempre los primeros del orden alfabético.
  Future<void> _cargarVariados() async {
    try {
      final cats = _categoriasConteo
          .where((c) => imagenReferencial(c.$1, '') != null)
          .take(10)
          .map((c) => c.$1)
          .toList();
      final variados = await ApiService.instance.getVariados(cats, por: 10);
      if (!mounted) return;
      final ids = _productos.map((p) => p.id).toSet();
      final nuevos = variados.where((p) => !ids.contains(p.id)).toList();
      if (nuevos.isNotEmpty) setState(() => _productos = [..._productos, ...nuevos]);
    } catch (_) {
      // Opcional: sin esto los carruseles usan el grupo original.
    }
  }

  /// Carga una página del catálogo (8 por página: liviana y rápida de dibujar).
  Future<void> _buscarCatalogo({int pagina = 1, bool scroll = false}) async {
    setState(() {
      _cargandoCat = true;
      _errorCat = null;
      _pagina = pagina;
    });
    try {
      final r = await ApiService.instance.getRepuestosPagina(
        buscar: _busqueda.trim(),
        categoria: _categoria,
        marca: _marca,
        modelo: _modelo,
        soloDisponibles: _soloDisponibles,
        pagina: pagina,
        limite: _porPagina,
      );
      if (!mounted) return;
      setState(() {
        _items = r.items;
        _total = r.total;
        _sugerencias = r.sugerencias;
        if (_busqueda.trim().isEmpty &&
            _marca == null &&
            _modelo == null &&
            _categoria == null &&
            !_soloDisponibles) {
          _totalGeneral = r.total;
        }
        _cargandoCat = false;
        _generacion++;
      });
      if (scroll) _scrollA(_resultadosKey);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorCat = e.toString();
        _cargandoCat = false;
      });
    }
  }

  void _filtrar(VoidCallback cambio, {bool recargarFiltros = false}) {
    setState(cambio);
    _buscarCatalogo();
    if (recargarFiltros) _cargarFiltros();
  }

  Future<void> _cargarContenido() async {
    try {
      final contenido = await ApiService.instance.getContenido();
      if (!mounted) return;
      setState(() => SiteContent.actual = contenido);
    } catch (_) {
      // Si falla, el sitio sigue mostrando el contenido de referencia
      // (SiteContent.actual ya trae ContenidoSitio.porDefecto() por defecto).
    }
  }

  /// Reparte los productos entre categorías para que el carrusel no sea monótono.
  List<Repuesto> _variados(Iterable<Repuesto> origen, int max) {
    final porCat = <String, List<Repuesto>>{};
    for (final p in origen) {
      porCat.putIfAbsent(p.categoria, () => []).add(p);
    }
    final listas = porCat.values.toList();
    final res = <Repuesto>[];
    for (var i = 0; res.length < max; i++) {
      var agregado = false;
      for (final l in listas) {
        if (i < l.length && res.length < max) {
          res.add(l[i]);
          agregado = true;
        }
      }
      if (!agregado) break;
    }
    return res;
  }

  /// Prioriza los que tienen foto (propia o referencial) para que el carrusel luzca mejor.
  List<Repuesto> _conFotoPrimero(Iterable<Repuesto> origen, int max) {
    final lista = origen.toList();
    final con = lista.where((p) => fotoDe(p) != null);
    final res = _variados(con, max);
    if (res.length >= max) return res;
    return [...res, ..._variados(lista.where((p) => fotoDe(p) == null), max - res.length)];
  }

  List<Repuesto> get _destacados =>
      _conFotoPrimero(_productos.where((p) => p.stock > 3), 12);

  List<Repuesto> get _ultimas =>
      _conFotoPrimero(_productos.where((p) => p.stock > 0 && p.stock <= 3), 12);

  void _irAMarca(String marca) {
    _filtrar(() {
      _marca = marca;
      _modelo = null;
      _modelos = [];
    }, recargarFiltros: true);
    _scrollA(_catalogoKey);
  }

  void _irACategoria(String categoria) {
    _filtrar(() => _categoria = categoria);
    _scrollA(_catalogoKey);
  }

  /// Marcas de vehículo para la cinta de logos: se omiten las genéricas
  /// («Universal», «Genérico», «Sin marca»…), que no son una marca de auto.
  static final _marcaGenerica = RegExp(r'^(universal|gen[eé]ric[oa]s?|sin marca|otr[oa]s?|varios|varias|n/?a|-)$');

  List<(String, int)> get _marcasTop {
    final l = [
      for (final m in _marcas)
        if (!_marcaGenerica.hasMatch(m.$1.trim().toLowerCase())) m
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return l.take(30).toList();
  }

  /// "Trabajamos con estas marcas": cuadrícula de tarjetas; al tocar una se filtra el catálogo.
  Widget _buildMarcasRapidas(bool esAngosto) {
    if (_marcasTop.isEmpty) return const SizedBox.shrink();
    return Container(
      key: _marcasKey,
      width: double.infinity,
      color: Colors.white,
      padding: EdgeInsets.symmetric(
          horizontal: _padX(esAngosto), vertical: esAngosto ? 40 : 90),
      child: Centrado(
        child: Column(
          children: [
            Revelar(
              child: Column(children: [
                Text(SiteContent.actual.marcasTitulo,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: esAngosto ? 28 : 40,
                        fontWeight: FontWeight.w900,
                        color: AppColors.char,
                        height: 1.2)),
                const SizedBox(height: 14),
                Container(
                  width: 76,
                  height: 5,
                  decoration: BoxDecoration(
                      color: AppColors.red, borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(height: 14),
                Text(SiteContent.actual.marcasSubtitulo,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: esAngosto ? 15 : 18, color: AppColors.steel)),
              ]),
            ),
            SizedBox(height: esAngosto ? 28 : 44),
            // Logos en movimiento (dos cintas en sentidos opuestos si hay muchas marcas).
            Builder(builder: (_) {
              final nombres = [for (final m in _marcasTop) m.$1];
              final dosFilas = nombres.length > 8;
              final mitad = (nombres.length / 2).ceil();
              final alto = esAngosto ? 56.0 : 80.0;
              final ancho = esAngosto ? 160.0 : 230.0;
              return Column(children: [
                CintaMarcas(
                  marcas: dosFilas ? nombres.sublist(0, mitad) : nombres,
                  onTap: _irAMarca,
                  altoLogo: alto,
                  anchoItem: ancho,
                ),
                if (dosFilas) ...[
                  SizedBox(height: esAngosto ? 8 : 18),
                  CintaMarcas(
                    marcas: nombres.sublist(mitad),
                    onTap: _irAMarca,
                    haciaLaDerecha: true,
                    altoLogo: alto,
                    anchoItem: ancho,
                  ),
                ],
              ]);
            }),
          ],
        ),
      ),
    );
  }
  /// "Explora por categoría": tarjetas con foto, ordenadas por cantidad de productos
  /// (primero las que tienen una foto adecuada).
  Widget _buildCategoriasRapidas(bool esAngosto) {
    // Una foto por categoría (sin repetir) y completa con tarjetas sin foto.
    final usadas = <String>{};
    final conFoto = <(String, int)>[];
    final resto = <(String, int)>[];
    for (final c in _categoriasConteo) {
      final img = imagenReferencial(c.$1, '');
      if (img != null && usadas.add(img) && conFoto.length < 8) {
        conFoto.add(c);
      } else if (img == null) {
        resto.add(c);
      }
    }
    final cats = [...conFoto, ...resto.take(4)];
    if (cats.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: AppColors.paper,
      padding: EdgeInsets.symmetric(
          horizontal: _padX(esAngosto), vertical: esAngosto ? 36 : 96),
      child: Centrado(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Revelar(
              child: TituloSeccion(
                  kicker: 'Todo para tu vehículo', titulo: 'Explora por categoría'),
            ),
            const SizedBox(height: 40),
            LayoutBuilder(builder: (context, c) {
              final cols = esAngosto ? 2 : (c.maxWidth / 300).floor().clamp(2, 4);
              const gap = 22.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < cats.length; i++)
                    SizedBox(
                      width: w,
                      child: Revelar(
                        retrasoMs: (i % cols) * 90,
                        child: TarjetaCategoria(
                          nombre: cats[i].$1,
                          total: cats[i].$2,
                          alto: esAngosto ? 140 : 210,
                          onTap: () => _irACategoria(cats[i].$1),
                        ),
                      ),
                    ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  /// Fila de accesos rápidos justo bajo el hero.
  Widget _buildInfoCards(bool esAngosto) {
    final wa = enlaceWhatsapp();
    final tarjetas = [
      TarjetaInfo(
        icono: Icons.storefront_outlined,
        titulo: 'Retiro en sucursal',
        texto: 'Reserva online y retira en Vargas #2275, Calama, sin filas.',
        boton: 'Cómo llegar',
        onTap: () => _scrollA(_contactoKey),
      ),
      TarjetaInfo(
        icono: Icons.event_available_outlined,
        titulo: 'Reserva en línea',
        texto: 'Elige tu repuesto, reserva y te confirmamos por WhatsApp o correo.',
        boton: 'Ver catálogo',
        onTap: () => _scrollA(_catalogoKey),
      ),
      TarjetaInfo(
        icono: Icons.directions_car_outlined,
        titulo: 'Marcas chinas y más',
        texto: 'Chery, Great Wall, Changan, JAC, Maxus, MG, Geely, BYD y muchas más.',
        boton: 'Ver marcas',
        onTap: () => _scrollA(_marcasKey),
      ),
      TarjetaInfo(
        icono: Icons.engineering_outlined,
        titulo: 'Talleres y faena minera',
        texto: 'Atención especial para talleres e insumos de faena minera.',
        boton: 'Escríbenos',
        onTap: () => launchUrl(wa, mode: LaunchMode.externalApplication),
      ),
    ];
    return Container(
      width: double.infinity,
      color: AppColors.paper,
      padding: EdgeInsets.fromLTRB(_padX(esAngosto), esAngosto ? 28 : 64, _padX(esAngosto), esAngosto ? 28 : 72),
      child: Centrado(
        child: Column(children: [
          LayoutBuilder(builder: (context, c) {
            final cols = esAngosto ? 1 : (c.maxWidth >= 1000 ? 4 : 2);
            const gap = 24.0;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < tarjetas.length; i++)
                  SizedBox(width: w, child: Revelar(retrasoMs: i * 110, child: tarjetas[i])),
              ],
            );
          }),
          SizedBox(height: esAngosto ? 28 : 56),
          Revelar(child: _bandaConfianza(esAngosto)),
        ]),
      ),
    );
  }

  /// Cifras de la tienda (animadas) y un llamado directo a WhatsApp.
  Widget _bandaConfianza(bool esAngosto) {
    final anios = (DateTime.now().year - 2015).clamp(1, 99);
    final cifras = <(IconData, int, String, String)>[
      (Icons.calendar_month_outlined, anios, '', 'años atendiendo Calama'),
      (Icons.inventory_2_outlined, _totalGeneral > 0 ? _totalGeneral : _productos.length, '', 'repuestos en catálogo'),
      (Icons.directions_car_outlined, _marcas.isNotEmpty ? _marcas.length : 30, '+', 'marcas chinas y más'),
      (Icons.bolt_outlined, 30, ' min', 'sincronización de stock'),
    ];
    final tarjeta = Container(
      padding: EdgeInsets.all(esAngosto ? 20 : 32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.paper2),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceEvenly,
        runSpacing: 22,
        spacing: 28,
        children: [
          for (final c in cifras)
            SizedBox(
              width: esAngosto ? 150 : 250,
              child: Row(children: [
                InsigniaIcono(icono: c.$1, tam: esAngosto ? 46 : 58),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ContadorAnimado(
                        valor: c.$2,
                        sufijo: c.$3,
                        estilo: TextStyle(
                            fontSize: esAngosto ? 26 : 34,
                            fontWeight: FontWeight.w900,
                            color: AppColors.char,
                            height: 1.1)),
                    Text(c.$4,
                        style: const TextStyle(color: AppColors.steel, fontSize: 13.5, height: 1.3)),
                  ]),
                ),
              ]),
            ),
        ],
      ),
    );
    final wa = Container(
      padding: EdgeInsets.symmetric(horizontal: esAngosto ? 22 : 40, vertical: esAngosto ? 24 : 30),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [Color(0xFF0E6B3A), Color(0xFF25D366)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: const Color(0xFF25D366).withValues(alpha: 0.35), blurRadius: 28, offset: const Offset(0, 12))],
      ),
      child: Flex(
        direction: esAngosto ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: esAngosto ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: const LogoWhatsapp(size: 54),
          ),
          SizedBox(width: esAngosto ? 0 : 24, height: esAngosto ? 14 : 0),
          Flexible(
            flex: esAngosto ? 0 : 1,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('¿No encuentras tu repuesto?',
                    style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
                SizedBox(height: 4),
                Text('Cuéntanos marca, modelo y año por WhatsApp y lo buscamos por ti.',
                    style: TextStyle(color: Colors.white, fontSize: 16, height: 1.4)),
              ],
            ),
          ),
          SizedBox(width: esAngosto ? 0 : 24, height: esAngosto ? 16 : 0),
          ElevatedButton.icon(
            onPressed: _solicitarReservaEspecial,
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('Escribir por WhatsApp'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF0E6B3A),
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
              textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(34)),
            ),
          ),
        ],
      ),
    );
    return Column(children: [tarjeta, const SizedBox(height: 22), wa]);
  }

  /// Cinta animada bajo el hero con datos reales del inventario y de la tienda.
  Widget _buildMarquesina() {
    final items = <String>[
      if (_totalGeneral > 0) '$_totalGeneral productos en catálogo',
      if (_estadoInv != null) '${_estadoInv!.disponibles} disponibles hoy',
      'Retiro en Vargas #2275 · Calama',
      'Reserva online y paga en tienda',
      for (final m in _marcasTop.take(6)) '${m.$1}: ${m.$2} repuestos',
      for (final p in _ultimas.take(4)) '¡Quedan ${p.stock}! ${p.nombre}',
      'Atención por WhatsApp',
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Marquesina(
      fondo: AppColors.red,
      items: [
        for (final t in items)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 26),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.bolt, size: 16, color: Colors.white70),
              const SizedBox(width: 8),
              Text(t,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
            ]),
          ),
      ],
    );
  }

  /// Sección "Reserva en 3 pasos".
  Widget _buildPasos(bool esAngosto) {
    const pasos = [
      (Icons.search, 'Busca tu repuesto', 'Usa el buscador o filtra por marca, modelo y categoría. Ves el stock al instante.'),
      (Icons.event_available_outlined, 'Reserva online', 'Elige la cantidad y deja tus datos. Recibes un comprobante con folio único.'),
      (Icons.storefront_outlined, 'Retira en tienda', 'Te confirmamos por WhatsApp o correo y retiras en Vargas #2275, Calama.'),
    ];
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1A1A1C), Color(0xFF2B1013)]),
      ),
      padding: EdgeInsets.symmetric(
          horizontal: _padX(esAngosto), vertical: esAngosto ? 40 : 100),
      child: Centrado(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Revelar(
              child: TituloSeccion(
                  kicker: 'Así de simple', titulo: 'Reserva en 3 pasos', oscuro: true),
            ),
            const SizedBox(height: 44),
            LayoutBuilder(builder: (context, c) {
              final cols = esAngosto ? 1 : 3;
              const gap = 28.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < pasos.length; i++)
                    SizedBox(
                      width: w,
                      child: Revelar(
                        retrasoMs: i * 140,
                        child: PasoReserva(
                          numero: i + 1,
                          icono: pasos[i].$1,
                          titulo: pasos[i].$2,
                          texto: pasos[i].$3,
                        ),
                      ),
                    ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  /// Panel lateral de "Últimas unidades": urgencia + acceso al catálogo.
  Widget _panelUltimas() {
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFC145), Color(0xFFFF8A00)]),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: const Color(0xFFFF8A00).withValues(alpha: 0.4), blurRadius: 30, offset: const Offset(0, 14))],
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            right: -30,
            bottom: -34,
            child: Icon(Icons.local_fire_department, size: 190, color: Colors.white.withValues(alpha: 0.22)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const InsigniaIcono(
                  icono: Icons.local_fire_department,
                  tam: 70,
                  colores: [Color(0xFFD91E2B), Color(0xFF8E1520)]),
              const SizedBox(height: 18),
              const Text('¡Quedan pocas!',
                  style: TextStyle(color: AppColors.char, fontSize: 32, fontWeight: FontWeight.w900, height: 1.1)),
              const SizedBox(height: 10),
              const Text(
                  'Son las últimas unidades en bodega. Reserva online tu repuesto y retíralo en tienda antes de que se agote.',
                  style: TextStyle(color: Color(0xFF3A2A00), fontSize: 16, height: 1.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () => _scrollA(_catalogoKey),
                icon: const Icon(Icons.arrow_forward, size: 18),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.char,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 18),
                  textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                ),
                label: const Text('Ver catálogo completo'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _scrollA(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 400), curve: Curves.easeInOut);
    }
  }

  Future<void> _abrirAdmin() async {
    final ok = ApiService.instance.sesionAdminActiva || await mostrarLoginAdmin(context) == true;
    if (ok && mounted) {
      // Los avisos del cliente ("Agregado a tu reserva") no deben seguir en el panel.
      ScaffoldMessenger.of(context).clearSnackBars();
      await Navigator.of(context).pushNamed('/admin');
      _cargarProductos();
    }
  }

  void _abrirReserva(Repuesto p) {
    final agregado = CarritoReserva.instance.agregar(p);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      duration: const Duration(seconds: 4),
      // Con botón, Flutter deja el aviso fijo hasta cerrarlo; así se va solo.
      persist: false,
      content: Text(agregado
          ? 'Agregado a tu reserva: ${p.nombre}'
          : 'Ya tienes todo el stock disponible de este repuesto en tu reserva.'),
      action: SnackBarAction(label: 'Ver mi reserva', onPressed: _verReserva),
    ));
  }

  void _verReserva() => mostrarDialogoReserva(context, _cargarProductos);

  void _meInteresa(Repuesto p) {
    ApiService.instance.registrarInteresAgotado(p);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      duration: const Duration(seconds: 6),
      persist: false,
      content: Text('Registramos tu interés en ${p.nombre}. Consúltanos por su reposición.'),
      action: SnackBarAction(
        label: 'WhatsApp',
        onPressed: () => launchUrl(
          Uri.parse('https://wa.me/${SiteContent.actual.contactoWhatsapp}?text='
              '${Uri.encodeComponent('Hola, me interesa ${p.nombre}. ¿Cuándo vuelve a haber stock?')}'),
          mode: LaunchMode.externalApplication,
        ),
      ),
    ));
  }

  void _solicitarReservaEspecial() {
    final partes = [
      if (_busquedaCtrl.text.trim().isNotEmpty) _busquedaCtrl.text.trim(),
      if (_marca != null) _marca!,
      if (_modelo != null) _modelo!,
      if (_categoria != null) _categoria!,
    ];
    final texto = Uri.encodeComponent(
        'Hola, busco un repuesto que no aparece en el catálogo'
        '${partes.isEmpty ? '' : ': ${partes.join(' · ')}'}. ¿Pueden cotizarlo o conseguirlo?');
    launchUrl(Uri.parse('https://wa.me/${SiteContent.actual.contactoWhatsapp}?text=$texto'),
        mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width;
    final esAngosto = ancho < 760;

    return Scaffold(
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AnimatedScale(
            scale: _mostrarSubir ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: FloatingActionButton.small(
              heroTag: 'subir',
              tooltip: 'Volver arriba',
              onPressed: () => _scrollController.animateTo(0,
                  duration: const Duration(milliseconds: 600), curve: Curves.easeInOutCubic),
              backgroundColor: AppColors.char,
              foregroundColor: Colors.white,
              child: const Icon(Icons.keyboard_arrow_up),
            ),
          ),
          const SizedBox(height: 10),
          ListenableBuilder(
            listenable: CarritoReserva.instance,
            builder: (_, __) {
              final c = CarritoReserva.instance;
              if (c.vacio) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FloatingActionButton.extended(
                  heroTag: 'reserva',
                  onPressed: _verReserva,
                  backgroundColor: AppColors.red,
                  foregroundColor: Colors.white,
                  icon: Badge(
                    label: Text('${c.totalUnidades}'),
                    child: const Icon(Icons.event_available),
                  ),
                  label: const Text('Mi reserva'),
                ),
              );
            },
          ),
          FloatingActionButton.extended(
            heroTag: 'wa',
            onPressed: () =>
                launchUrl(enlaceWhatsapp(), mode: LaunchMode.externalApplication),
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF128C4A),
            elevation: 6,
            icon: const LogoWhatsapp(size: 34),
            label: esAngosto
                ? const SizedBox.shrink()
                : const Text('Escríbenos', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildNavbar(esAngosto),
          Expanded(
            child: DesplazamientoConTeclado(
              controller: _scrollController,
              child: SingleChildScrollView(
              controller: _scrollController,
              child: Column(
                // Cada sección en su propia capa (RepaintBoundary): al desplazarse, pasar
                // el mouse o animarse algo, solo se redibuja esa sección y no la página entera.
                children: [
                  for (final seccion in <Widget>[
                  _buildHero(esAngosto),
                  _buildMarquesina(),
                  _buildInfoCards(esAngosto),
                  if (!_cargando && _error == null)
                    Revelar(
                      child: SeccionCarrusel(
                        kicker: 'Lo más buscado',
                        titulo: 'Productos destacados',
                        productos: _destacados,
                        onReservar: _abrirReserva,
                        accion: OutlinedButton.icon(
                          onPressed: () => _scrollA(_catalogoKey),
                          icon: const Icon(Icons.grid_view_rounded, size: 18),
                          label: const Text('Ver todo el catálogo'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.red,
                            side: const BorderSide(color: AppColors.red, width: 1.6),
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                          ),
                        ),
                      ),
                    ),
                  _buildMarcasRapidas(esAngosto),
                  Container(key: _historiaKey, child: Revelar(child: _buildHistoria(esAngosto))),
                  Container(key: _serviciosKey, child: Revelar(child: _buildServicios(esAngosto))),
                  if (!_cargando && _error == null)
                    Revelar(
                      child: SeccionCarrusel(
                        kicker: 'No te quedes sin ellos',
                        titulo: 'Últimas unidades',
                        productos: _ultimas,
                        onReservar: _abrirReserva,
                        rojo: true,
                        lateral: esAngosto ? null : _panelUltimas(),
                      ),
                    ),
                  Container(key: _categoriasKey, child: _buildCategoriasRapidas(esAngosto)),
                  _buildPasos(esAngosto),
                  Container(key: _catalogoKey, child: _buildCatalogo(esAngosto)),
                  Container(key: _contactoKey, child: Revelar(child: _buildContacto(esAngosto))),
                  _buildFooter(esAngosto),
                  ])
                    RepaintBoundary(child: seccion),
                ],
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }

  double _padX(bool esAngosto) => esAngosto ? 20 : 60;

  // ---------- Navbar ----------

  Widget _buildNavbar(bool esAngosto) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [Color(0xFF141416), Color(0xFF241013), Color(0xFF141416)]),
        border: Border(bottom: BorderSide(color: AppColors.red, width: 3)),
        boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(0, 4))],
      ),
      padding: EdgeInsets.symmetric(horizontal: esAngosto ? 16 : 48, vertical: esAngosto ? 10 : 14),
      child: Row(
        children: [
          HoverLift(
            onTap: () => _scrollController.animateTo(0,
                duration: const Duration(milliseconds: 600), curve: Curves.easeInOutCubic),
            builder: (_, hover) => AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                      color: AppColors.red.withValues(alpha: hover ? 0.55 : 0.25),
                      blurRadius: hover ? 28 : 16),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset('assets/images/logo_maykel.jpg',
                    height: esAngosto ? 46 : 74, fit: BoxFit.contain),
              ),
            ),
          ),
          const SizedBox(width: 24),
          if (!esAngosto && MediaQuery.sizeOf(context).width >= 1500)
            const Expanded(child: HorarioMarquesina())
          else
            const Spacer(),
          const SizedBox(width: 12),
          if (!esAngosto) ...[
            EnlaceNav('Historia', Icons.history_edu_outlined, () => _scrollA(_historiaKey)),
            EnlaceNav('Marcas', Icons.directions_car_outlined, () => _scrollA(_marcasKey)),
            EnlaceNav('Categorías', Icons.category_outlined, () => _scrollA(_categoriasKey)),
            EnlaceNav('Servicios', Icons.build_circle_outlined, () => _scrollA(_serviciosKey)),
            EnlaceNav('Catálogo', Icons.grid_view_rounded, () => _scrollA(_catalogoKey)),
            EnlaceNav('Contacto', Icons.mail_outline, () => _scrollA(_contactoKey)),
            const SizedBox(width: 20),
          ],
          ElevatedButton.icon(
            onPressed: _abrirAdmin,
            icon: const Icon(Icons.lock_outline, size: 18),
            label: const Text('Admin'),
            style: ElevatedButton.styleFrom(
              padding: EdgeInsets.symmetric(
                  horizontal: esAngosto ? 14 : 24, vertical: esAngosto ? 10 : 16),
              textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Hero ----------

  Widget _buildHero(bool esAngosto) {
    final grande = MediaQuery.sizeOf(context).width >= 1600;
    final textos = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.red.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.red.withValues(alpha: 0.5)),
          ),
          child: const Text('CALAMA · REGIÓN DE ANTOFAGASTA',
              style: TextStyle(
                  color: AppColors.yellow,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4)),
        ),
        const SizedBox(height: 22),
        Text(
          SiteContent.actual.heroTitulo,
          style: TextStyle(
            color: Colors.white,
            fontSize: esAngosto ? 36 : (grande ? 82 : 66),
            fontWeight: FontWeight.w900,
            height: 1.03,
          ),
        ),
        const SizedBox(height: 22),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Text(
            SiteContent.actual.heroSubtitulo,
            style: TextStyle(
                color: Colors.white70, fontSize: esAngosto ? 16 : (grande ? 21 : 19), height: 1.55),
          ),
        ),
        const SizedBox(height: 34),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            ElevatedButton.icon(
              onPressed: () => _scrollA(_catalogoKey),
              icon: const Icon(Icons.search, size: 22),
              style: ElevatedButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: esAngosto ? 24 : 34, vertical: esAngosto ? 16 : 22),
                textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(34)),
              ),
              label: Text(SiteContent.actual.heroBotonCatalogo),
            ),
            OutlinedButton(
              onPressed: () => _scrollA(_contactoKey),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white54, width: 1.5),
                padding: EdgeInsets.symmetric(horizontal: esAngosto ? 24 : 34, vertical: esAngosto ? 16 : 22),
                textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(34)),
              ),
              child: Text(SiteContent.actual.heroBotonContacto),
            ),
          ],
        ),
        const SizedBox(height: 44),
        Wrap(
          spacing: 18,
          runSpacing: 18,
          children: [
            _statHero(_totalGeneral > 0 ? '$_totalGeneral' : '${_productos.length}', SiteContent.actual.heroEstadisticaProductosEtiqueta),
            _statHero(_marcas.isNotEmpty ? '${_marcas.length}+' : SiteContent.actual.heroEstadisticaMarcasValor,
                SiteContent.actual.heroEstadisticaMarcasEtiqueta),
            _statHero(SiteContent.actual.heroEstadisticaCategoriasValor,
                SiteContent.actual.heroEstadisticaCategoriasEtiqueta),
          ],
        ),
      ],
    );

    final destacados = _productos.where((p) => p.stock > 0).take(5).toList();
    final carrusel = (!_cargando && destacados.isNotEmpty)
        ? HeroCarrusel(
            productos: destacados,
            onReservar: _abrirReserva,
            alto: esAngosto ? 300 : (grande ? 470 : 400))
        : const SizedBox.shrink();

    return Container(
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A1A1C), Color(0xFF2B1013), Color(0xFF1A1A1C)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -120,
            top: -120,
            child: Container(
              width: 380,
              height: 380,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.red.withValues(alpha: 0.12),
              ),
            ),
          ),
          Positioned(
            left: -80,
            bottom: -140,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.03),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
                horizontal: _padX(esAngosto), vertical: esAngosto ? 40 : 100),
            child: Centrado(
              child: esAngosto
                  ? Column(children: [textos, const SizedBox(height: 32), carrusel])
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(flex: 11, child: textos),
                        const SizedBox(width: 64),
                        Expanded(flex: 10, child: carrusel),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statHero(String numero, String etiqueta) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.white.withValues(alpha: 0.10), Colors.white.withValues(alpha: 0.03)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(numero,
              style: const TextStyle(
                  color: AppColors.yellow, fontSize: 40, fontWeight: FontWeight.w900, height: 1.1)),
          const SizedBox(height: 2),
          Text(etiqueta, style: const TextStyle(color: Colors.white70, fontSize: 14)),
        ],
      ),
    );
  }

  // ---------- Historia ----------

  static const _iconosFicha = [
    Icons.place_outlined,
    Icons.storefront_outlined,
    Icons.stars_outlined,
    Icons.calendar_month_outlined,
    Icons.support_agent_outlined,
  ];

  Widget _buildHistoria(bool esAngosto) {
    final fichas = SiteContent.actual.historiaFichas;
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: EdgeInsets.symmetric(
          horizontal: _padX(esAngosto), vertical: esAngosto ? 40 : 100),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          if (!esAngosto)
            Positioned(
              left: -20,
              bottom: -60,
              child: Text('${DateTime.now().year - 2015}',
                  style: TextStyle(
                      fontSize: 420,
                      height: 1,
                      fontWeight: FontWeight.w900,
                      color: AppColors.red.withValues(alpha: 0.035))),
            ),
          Positioned(
            right: -120,
            top: -120,
            child: Container(
              width: 380,
              height: 380,
              decoration: BoxDecoration(
                  shape: BoxShape.circle, color: AppColors.red.withValues(alpha: 0.06)),
            ),
          ),
          Centrado(
        child: Flex(
          direction: esAngosto ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: esAngosto ? 0 : 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TituloSeccion(
                      kicker: SiteContent.actual.historiaKicker,
                      titulo: SiteContent.actual.historiaTitulo),
                  const SizedBox(height: 28),
                  Text(
                    SiteContent.actual.historiaTexto,
                    style: TextStyle(
                        color: AppColors.steel, fontSize: esAngosto ? 15 : 18, height: 1.8),
                  ),
                  const SizedBox(height: 36),
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      _chipHistoria(Icons.verified_outlined, 'Desde 2015', 'en Calama'),
                      _chipHistoria(Icons.directions_car_outlined, 'Marcas chinas', 'y de faena minera'),
                      _chipHistoria(Icons.handshake_outlined, 'Atención técnica', 'personalizada'),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(width: esAngosto ? 0 : 72, height: esAngosto ? 28 : 0),
            Expanded(
              flex: esAngosto ? 0 : 5,
              child: Column(
                children: [
                  for (var i = 0; i < fichas.length; i++)
                    _filaFicha(_iconosFicha[i % _iconosFicha.length], fichas[i].etiqueta,
                        fichas[i].valor),
                ],
              ),
            ),
          ],
        ),
      ),
        ],
      ),
    );
  }

  Widget _chipHistoria(IconData icono, String titulo, String sub) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 22, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(40),
        border: Border.all(color: AppColors.paper2),
        boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 14, offset: Offset(0, 6))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        InsigniaIcono(icono: icono, tam: 46),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(titulo,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: AppColors.char)),
          Text(sub, style: const TextStyle(fontSize: 12.5, color: AppColors.steel)),
        ]),
      ]),
    );
  }

  Widget _filaFicha(IconData icono, String etiqueta, String valor) {
    return HoverLift(
      builder: (_, hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: hover ? Colors.white : AppColors.paper,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: hover ? AppColors.red : AppColors.paper2, width: 1.4),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: hover ? 0.10 : 0),
                blurRadius: 20,
                offset: const Offset(0, 8)),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: hover
                        ? const [AppColors.red, AppColors.redDark]
                        : [AppColors.red.withValues(alpha: 0.14), AppColors.red.withValues(alpha: 0.06)]),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icono, color: hover ? Colors.white : AppColors.red, size: 30),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(etiqueta.toUpperCase(),
                      style: const TextStyle(
                          fontSize: 12,
                          letterSpacing: 1,
                          color: AppColors.steel,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(valor,
                      style: const TextStyle(
                          fontSize: 17, color: AppColors.char, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Servicios ----------

  static const _iconosServicio = [
    Icons.directions_car_filled_outlined,
    Icons.engineering_outlined,
    Icons.picture_as_pdf_outlined,
    Icons.build_outlined,
    Icons.local_shipping_outlined,
    Icons.verified_outlined,
  ];

  Widget _buildServicios(bool esAngosto) {
    final servicios = SiteContent.actual.servicios;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0F1B33), Color(0xFF1B2F55)],
        ),
      ),
      padding: EdgeInsets.symmetric(
          horizontal: _padX(esAngosto), vertical: esAngosto ? 40 : 100),
      child: Centrado(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TituloSeccion(
                kicker: SiteContent.actual.serviciosKicker,
                titulo: SiteContent.actual.serviciosTitulo,
                oscuro: true),
            const SizedBox(height: 44),
            LayoutBuilder(builder: (context, c) {
              final cols = esAngosto ? 1 : (c.maxWidth > 900 ? 4 : 2);
              const gap = 24.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < servicios.length; i++)
                    SizedBox(
                      width: w,
                      child: HoverLift(
                        onTap: () => launchUrl(
                            Uri.parse('https://wa.me/${SiteContent.actual.contactoWhatsapp}?text=${Uri.encodeComponent('Hola, quiero consultar por: ${servicios[i].titulo}')}'),
                            mode: LaunchMode.externalApplication),
                        builder: (context, hover) => AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          height: esAngosto ? 270 : 340,
                          padding: const EdgeInsets.all(30),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: hover
                                  ? const [Color(0xFF2A4A8A), Color(0xFF1B2F55)]
                                  : const [Color(0xFF1F3560), Color(0xFF16264A)],
                            ),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                                color: hover ? const Color(0xFFFFC145) : Colors.white24, width: 1.6),
                            boxShadow: [
                              BoxShadow(
                                  color: const Color(0xFFFFC145).withValues(alpha: hover ? 0.28 : 0),
                                  blurRadius: 30,
                                  offset: const Offset(0, 12)),
                            ],
                          ),
                          child: Stack(
                            clipBehavior: Clip.hardEdge,
                            children: [
                              Positioned(
                                right: -6,
                                top: -22,
                                child: Text('0${i + 1}',
                                    style: TextStyle(
                                        fontSize: 100,
                                        fontWeight: FontWeight.w900,
                                        height: 1,
                                        color: Colors.white.withValues(alpha: 0.07))),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AnimatedScale(
                                    scale: hover ? 1.1 : 1,
                                    duration: const Duration(milliseconds: 220),
                                    child: InsigniaIcono(
                                      icono: _iconosServicio[i % _iconosServicio.length],
                                      tam: 68,
                                      colores: const [Color(0xFFFFC145), Color(0xFFFF8A00)],
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  Text(servicios[i].titulo,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 20)),
                                  const SizedBox(height: 8),
                                  Expanded(
                                    child: Text(servicios[i].descripcion,
                                        overflow: TextOverflow.fade,
                                        style: const TextStyle(
                                            color: Colors.white70, fontSize: 15.5, height: 1.55)),
                                  ),
                                  Row(children: [
                                    Text('Consultar',
                                        style: TextStyle(
                                            color: hover ? const Color(0xFFFFC145) : Colors.white60,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14)),
                                    const SizedBox(width: 6),
                                    Icon(Icons.arrow_forward,
                                        size: 16,
                                        color: hover ? const Color(0xFFFFC145) : Colors.white60),
                                  ]),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  // ---------- Catálogo ----------

  Widget _buildCatalogo(bool esAngosto) {
    final totalPaginas = (_total / _porPagina).ceil().clamp(1, 9999);
    final desde = _total == 0 ? 0 : (_pagina - 1) * _porPagina + 1;
    final hasta = ((_pagina - 1) * _porPagina + _items.length).clamp(0, _total);
    final primeraCarga = _cargandoCat && _items.isEmpty;
    final recargando = _cargandoCat && _items.isNotEmpty;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.paper, Color(0xFFE9E3D6)]),
      ),
      padding: EdgeInsets.symmetric(
          horizontal: esAngosto ? 12 : _padX(esAngosto), vertical: esAngosto ? 28 : 80),
      child: Centrado(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _cabeceraCatalogo(esAngosto),
            SizedBox(key: _resultadosKey, height: esAngosto ? 22 : 34),
            // ---------- Barra de resultados ----------
            Padding(
              padding: EdgeInsets.symmetric(horizontal: esAngosto ? 6 : 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      layoutBuilder: (actual, previos) => Stack(
                          alignment: Alignment.centerLeft, children: [...previos, if (actual != null) actual]),
                      child: _errorCat != null || primeraCarga
                          ? const SizedBox(height: 44, key: ValueKey('vacio'))
                          : Column(
                              key: ValueKey('$_total|$_pagina'),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text.rich(
                                  TextSpan(children: [
                                    TextSpan(
                                        text: _total == 0 ? 'Sin resultados' : milesCL(_total),
                                        style: TextStyle(
                                            fontSize: esAngosto ? 20 : 24,
                                            fontWeight: FontWeight.w900,
                                            color: AppColors.char)),
                                    if (_total > 0)
                                      TextSpan(
                                          text: _total == 1 ? '  repuesto' : '  repuestos',
                                          style: const TextStyle(
                                              fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.steel)),
                                  ]),
                                ),
                                if (_total > 0)
                                  Text(
                                      'Mostrando $desde–$hasta · página $_pagina de ${milesCL(totalPaginas)}',
                                      style: const TextStyle(color: AppColors.steel, fontSize: 12.5)),
                              ],
                            ),
                    ),
                  ),
                  SelectorVista(
                    lista: _vistaLista,
                    onCambio: (v) => setState(() {
                      _vistaLista = v;
                      _generacion++;
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Barra fina de progreso: los resultados anteriores siguen a la vista.
            // Solo existe mientras carga: una barra indeterminada oculta con
            // opacidad 0 seguía animándose y pedía cuadros sin parar (CPU en reposo).
            SizedBox(
              height: 3,
              child: recargando
                  ? const LinearProgressIndicator(
                      color: AppColors.red,
                      backgroundColor: Colors.transparent,
                      borderRadius: BorderRadius.all(Radius.circular(3)),
                    )
                  : null,
            ),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth < 330
                  ? 1
                  : esAngosto
                      ? 2
                      : (c.maxWidth / 270).floor().clamp(2, 6);
              final gap = esAngosto ? 12.0 : 22.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              final compacta = w < 230;

              if (primeraCarga || (_cargandoCat && _generacion == 0)) {
                return EsqueletoCatalogo(
                    columnas: cols, anchoTarjeta: w, espacio: gap, lista: _vistaLista);
              }
              if (_errorCat != null) return _estadoErrorCatalogo();
              if (_items.isEmpty) return _estadoVacioCatalogo();

              final Widget resultados = _vistaLista
                  ? Column(children: [
                      for (var i = 0; i < _items.length; i++)
                        AparicionEscalonada(
                          key: ValueKey('l$_generacion-${_items[i].id}'),
                          indice: i,
                          child: FilaRepuesto(
                            producto: _items[i],
                            compacta: esAngosto,
                            onReservar: () => _abrirReserva(_items[i]),
                            onMeInteresa: () => _meInteresa(_items[i]),
                          ),
                        ),
                    ])
                  : Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (var i = 0; i < _items.length; i++)
                          SizedBox(
                            key: ValueKey('g$_generacion-${_items[i].id}'),
                            width: w,
                            child: AparicionEscalonada(
                              indice: i,
                              child: ProductCard(
                                producto: _items[i],
                                compacta: compacta,
                                onReservar: () => _abrirReserva(_items[i]),
                                onMeInteresa: () => _meInteresa(_items[i]),
                              ),
                            ),
                          ),
                      ],
                    );
              return IgnorePointer(
                ignoring: recargando,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: recargando ? 0.45 : 1,
                  child: resultados,
                ),
              );
            }),
            if (!primeraCarga && _errorCat == null && _items.isNotEmpty) ...[
              const SizedBox(height: 40),
              Center(child: Paginador(
                pagina: _pagina,
                total: totalPaginas,
                onPagina: (p) => _buscarCatalogo(pagina: p, scroll: true),
              )),
            ],
          ],
        ),
      ),
    );
  }

  /// Panel oscuro tipo «plano técnico»: título, indicadores, buscador,
  /// categorías y filtros por vehículo.
  Widget _cabeceraCatalogo(bool esAngosto) {
    final c = SiteContent.actual;
    final e = _estadoInv;
    final hace = e == null ? '—' : EstadoInventario.textoHace(e.haceSegundos);
    final datos = <Widget>[
      DatoCatalogo(
        icono: Icons.inventory_2_outlined,
        valor: milesCL(e?.total ?? _totalGeneral),
        etiqueta: 'repuestos en catálogo',
        compacto: esAngosto,
      ),
      DatoCatalogo(
        icono: Icons.check_circle_outline_rounded,
        valor: milesCL(e?.disponibles ?? 0),
        etiqueta: 'con stock ahora',
        acento: const Color(0xFF3DDC84),
        compacto: esAngosto,
      ),
      Tooltip(
        message: 'Actualizar ahora',
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _refrescando ? null : () => _refrescarSilencioso(avisar: true),
          child: DatoCatalogo(
            icono: Icons.sync,
            valor: hace.isEmpty ? hace : hace[0].toUpperCase() + hace.substring(1),
            etiqueta: _refrescando ? 'actualizando…' : 'sincronizado con el local',
            acento: (e?.desactualizado ?? false) ? const Color(0xFFFFC14D) : const Color(0xFF3DDC84),
            pulso: true,
            compacto: esAngosto,
          ),
        ),
      ),
    ];

    final titulo = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 22, height: 2, color: AppColors.red),
          const SizedBox(width: 10),
          Text(c.catalogoKicker.toUpperCase(),
              style: const TextStyle(
                  color: Color(0xFFFF8A92), fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 2.4)),
        ]),
        const SizedBox(height: 10),
        Text(c.catalogoTitulo,
            style: TextStyle(
                color: Colors.white,
                fontSize: esAngosto ? 27 : 40,
                height: 1.1,
                fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Text(
          'Busca por nombre, marca o vehículo. El stock se sincroniza con el local cada 30 minutos.',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.62), fontSize: esAngosto ? 13.5 : 15, height: 1.45),
        ),
      ],
    );

    final hayFiltros = _marca != null ||
        _modelo != null ||
        _categoria != null ||
        _soloDisponibles ||
        _busqueda.trim().isNotEmpty;

    return FondoPlanoTecnico(
      radio: BorderRadius.circular(esAngosto ? 22 : 30),
      child: Padding(
        padding: EdgeInsets.fromLTRB(esAngosto ? 18 : 44, esAngosto ? 24 : 42, esAngosto ? 18 : 44, esAngosto ? 20 : 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Con espacio, los tres indicadores van en una fila a la derecha del
            // título; si no, debajo.
            LayoutBuilder(
              builder: (_, c) => c.maxWidth >= 1080
                  ? Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(child: titulo),
                      const SizedBox(width: 30),
                      for (var i = 0; i < datos.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        datos[i],
                      ],
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      titulo,
                      SizedBox(height: esAngosto ? 18 : 22),
                      if (esAngosto)
                        IntrinsicHeight(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            for (var i = 0; i < datos.length; i++) ...[
                              if (i > 0) const SizedBox(width: 8),
                              Expanded(child: datos[i]),
                            ],
                          ]),
                        )
                      else
                        Wrap(spacing: 10, runSpacing: 8, children: datos),
                    ]),
            ),
            SizedBox(height: esAngosto ? 20 : 30),
            BuscadorTecnico(
              controller: _busquedaCtrl,
              buscando: _cargandoCat && _busqueda.trim().isNotEmpty,
              compacto: esAngosto,
              onChanged: (v) {
                _busqueda = v;
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 320), _buscarCatalogo);
              },
              onLimpiar: () {
                _busquedaCtrl.clear();
                _busqueda = '';
                _buscarCatalogo();
              },
            ),
            if (_categoriasConteo.isNotEmpty) ...[
              SizedBox(height: esAngosto ? 16 : 22),
              CintaCategorias(
                categorias: _categoriasConteo.take(16).toList(),
                seleccionada: _categoria,
                onSeleccion: (v) => _filtrar(() => _categoria = v),
              ),
            ],
            SizedBox(height: esAngosto ? 18 : 24),
            Row(children: [
              const Icon(Icons.tune_rounded, size: 16, color: Color(0xFFFF8A92)),
              const SizedBox(width: 8),
              Text('AFINA POR TU VEHÍCULO',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.6)),
              const SizedBox(width: 12),
              Expanded(child: Container(height: 1, color: Colors.white.withValues(alpha: 0.08))),
            ]),
            const SizedBox(height: 14),
            _buildFiltros(esAngosto),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topLeft,
              child: !hayFiltros
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (_busqueda.trim().isNotEmpty)
                            _chipActivo('"${_busqueda.trim()}"', Icons.search_rounded, () {
                              _busquedaCtrl.clear();
                              _busqueda = '';
                              _buscarCatalogo();
                            }),
                          if (_marca != null)
                            _chipActivo(_marca!, Icons.directions_car_outlined, () => _filtrar(() {
                                  _marca = null;
                                  _modelo = null;
                                  _modelos = [];
                                }, recargarFiltros: true)),
                          if (_modelo != null)
                            _chipActivo(_modelo!, Icons.badge_outlined, () => _filtrar(() => _modelo = null)),
                          if (_categoria != null)
                            _chipActivo(_categoria!, iconoCategoria(_categoria!),
                                () => _filtrar(() => _categoria = null)),
                          if (_soloDisponibles)
                            _chipActivo('Solo con stock', Icons.inventory_2_outlined,
                                () => _filtrar(() => _soloDisponibles = false)),
                          TextButton.icon(
                            style: TextButton.styleFrom(foregroundColor: Colors.white),
                            onPressed: () {
                              _busquedaCtrl.clear();
                              _busqueda = '';
                              _filtrar(() {
                                _marca = null;
                                _modelo = null;
                                _categoria = null;
                                _soloDisponibles = false;
                                _modelos = [];
                              }, recargarFiltros: true);
                            },
                            icon: const Icon(Icons.restart_alt_rounded, size: 18),
                            label: const Text('Limpiar todo'),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chipActivo(String texto, IconData icono, VoidCallback onQuitar) => Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
        decoration: BoxDecoration(
          color: AppColors.red.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.red.withValues(alpha: 0.6)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icono, size: 14, color: const Color(0xFFFF8A92)),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(texto,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
          const SizedBox(width: 4),
          InkWell(
            customBorder: const CircleBorder(),
            onTap: onQuitar,
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(Icons.close_rounded, size: 16, color: Colors.white70),
            ),
          ),
        ]),
      );

  Widget _estadoErrorCatalogo() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [
          const Icon(Icons.wifi_off_rounded, size: 42, color: AppColors.bad),
          const SizedBox(height: 12),
          const Text('No se pudo cargar el catálogo.',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: AppColors.char)),
          const SizedBox(height: 4),
          const Text('Revisa tu conexión e inténtalo de nuevo.', style: TextStyle(color: AppColors.steel)),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => _buscarCatalogo(pagina: _pagina),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Reintentar'),
          ),
        ]),
      );

  Widget _estadoVacioCatalogo() => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 50, horizontal: 24),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
        child: Column(
          children: [
            const InsigniaIcono(icono: Icons.search_off, tam: 72),
            const SizedBox(height: 18),
            const Text('No encontramos repuestos con esos filtros.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.char, fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Prueba con otra palabra o quita algún filtro. También podemos conseguirlo por ti.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.steel)),
            if (_sugerencias.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('¿Quisiste decir…?',
                  style: TextStyle(color: AppColors.steel, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final s in _sugerencias)
                    ActionChip(
                      avatar: const Icon(Icons.search, size: 16, color: AppColors.red),
                      label: Text(s),
                      onPressed: () {
                        _busquedaCtrl.text = s;
                        _busqueda = s;
                        _buscarCatalogo();
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _solicitarReservaEspecial,
              icon: const LogoWhatsapp(size: 24),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
              ),
              label: const Text('Solicitar reserva especial de este repuesto'),
            ),
          ],
        ),
      );

  Widget _desplegable({
    required String etiqueta,
    required IconData icono,
    required String? valor,
    required List<DropdownMenuItem<String?>> items,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String?>(
      key: ValueKey('$etiqueta|$valor'),
      initialValue: valor,
      isExpanded: true,
      dropdownColor: const Color(0xFF232327),
      borderRadius: BorderRadius.circular(14),
      menuMaxHeight: 380,
      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
      icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFFFF8A92)),
      decoration: InputDecoration(
        labelText: etiqueta,
        labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
        floatingLabelStyle: const TextStyle(color: Color(0xFFFF8A92), fontWeight: FontWeight.w700),
        prefixIcon: Icon(icono, color: const Color(0xFFFF8A92), size: 21),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.07),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.red, width: 2),
        ),
      ),
      items: items,
      onChanged: onChanged,
    );
  }

  /// Filtro jerárquico Marca → Modelo, más categoría y disponibilidad, en una sola fila.
  Widget _buildFiltros(bool esAngosto) {
    final marca = _desplegable(
      etiqueta: 'Marca del vehículo',
      icono: Icons.directions_car_outlined,
      valor: _marca,
      items: [
        const DropdownMenuItem<String?>(value: null, child: Text('Todas las marcas')),
        ..._marcas.map((m) =>
            DropdownMenuItem<String?>(value: m.$1, child: Text('${m.$1} (${m.$2})'))),
      ],
      onChanged: (v) => _filtrar(() {
        _marca = v;
        _modelo = null;
        _modelos = [];
      }, recargarFiltros: true),
    );
    final modelo = _desplegable(
      etiqueta: 'Modelo',
      icono: Icons.badge_outlined,
      valor: _modelos.any((m) => m.$1 == _modelo) ? _modelo : null,
      items: [
        DropdownMenuItem<String?>(
            value: null, child: Text(_marca == null ? 'Primero elige una marca' : 'Todos los modelos')),
        ..._modelos.map((m) =>
            DropdownMenuItem<String?>(value: m.$1, child: Text('${m.$1} (${m.$2})'))),
      ],
      onChanged: _marca == null ? (_) {} : (v) => _filtrar(() => _modelo = v),
    );
    final categoria = _desplegable(
      etiqueta: 'Categoría',
      icono: Icons.category_outlined,
      valor: _categoria,
      items: [
        const DropdownMenuItem<String?>(value: null, child: Text('Todas las categorías')),
        ..._categoriasLista.map((c) => DropdownMenuItem<String?>(value: c, child: Text(c))),
      ],
      onChanged: (v) => _filtrar(() => _categoria = v),
    );
    final stock = InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _filtrar(() => _soloDisponibles = !_soloDisponibles),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 56,
        padding: const EdgeInsets.only(left: 14, right: 6),
        decoration: BoxDecoration(
          color: _soloDisponibles
              ? const Color(0xFF3DDC84).withValues(alpha: 0.14)
              : Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: _soloDisponibles
                  ? const Color(0xFF3DDC84).withValues(alpha: 0.5)
                  : Colors.white.withValues(alpha: 0.12)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.inventory_2_outlined,
              color: _soloDisponibles ? const Color(0xFF3DDC84) : const Color(0xFFFF8A92), size: 21),
          const SizedBox(width: 10),
          const Text('Solo con stock',
              style: TextStyle(fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(width: 4),
          Switch(
            value: _soloDisponibles,
            activeThumbColor: Colors.white,
            activeTrackColor: const Color(0xFF2EB872),
            inactiveThumbColor: Colors.white70,
            inactiveTrackColor: Colors.white.withValues(alpha: 0.12),
            trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
            onChanged: (v) => _filtrar(() => _soloDisponibles = v),
          ),
        ]),
      ),
    );
    if (esAngosto) {
      return Column(children: [
        marca,
        const SizedBox(height: 10),
        modelo,
        const SizedBox(height: 10),
        categoria,
        const SizedBox(height: 10),
        Align(alignment: Alignment.centerLeft, child: stock),
      ]);
    }
    return Row(children: [
      Expanded(child: marca),
      const SizedBox(width: 12),
      Expanded(child: modelo),
      const SizedBox(width: 12),
      Expanded(child: categoria),
      const SizedBox(width: 12),
      stock,
    ]);
  }

  // ---------- Contacto ----------

  Widget _buildContacto(bool esAngosto) {
    final c = SiteContent.actual;
    final estado = EstadoHorario.de(c.contactoHorario);
    final tarjetas = <({Widget logo, String titulo, String valor, String accion, VoidCallback? onTap})>[
      (
        logo: const LogoWhatsapp(size: 64),
        titulo: 'WhatsApp',
        valor: '+${c.contactoWhatsapp}',
        accion: 'Escribir ahora',
        onTap: () => launchUrl(enlaceWhatsapp(), mode: LaunchMode.externalApplication),
      ),
      (
        logo: InsigniaIcono(hijo: const IconoMarca('gmail', size: 30), tam: 64, colores: const [Color(0xFFEA4335), Color(0xFFB3261E)]),
        titulo: 'Correo',
        valor: c.contactoEmail,
        accion: 'Enviar correo',
        onTap: () => launchUrl(Uri.parse('mailto:${c.contactoEmail}')),
      ),
      (
        logo: InsigniaIcono(hijo: const IconoMarca('googlemaps', size: 30), tam: 64, colores: const [Color(0xFF34A853), Color(0xFF1B6B33)]),
        titulo: 'Dirección',
        valor: c.contactoDireccion,
        accion: 'Cómo llegar',
        onTap: () => launchUrl(Uri.parse(c.contactoMapsUrl), mode: LaunchMode.externalApplication),
      ),
      (
        logo: const InsigniaIcono(icono: Icons.schedule, tam: 64, colores: [Color(0xFFFFC145), Color(0xFFFF8A00)]),
        titulo: 'Horario de atención',
        valor: c.contactoHorario,
        accion: estado == null ? 'Atención presencial' : (estado.abierto ? 'Atendiendo · ${estado.detalle.toLowerCase()}' : estado.detalle),
        onTap: null,
      ),
    ];

    return Container(
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1A1A1C), Color(0xFF2B1013), Color(0xFF1A1A1C)]),
      ),
      padding: EdgeInsets.symmetric(
          horizontal: _padX(esAngosto), vertical: esAngosto ? 40 : 100),
      child: Stack(
        children: [
          Positioned(
            right: -150,
            top: -150,
            child: Container(
              width: 460,
              height: 460,
              decoration: BoxDecoration(
                  shape: BoxShape.circle, color: AppColors.red.withValues(alpha: 0.10)),
            ),
          ),
          Centrado(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TituloSeccion(kicker: c.contactoKicker, titulo: c.contactoTitulo, oscuro: true),
                const SizedBox(height: 40),
                LayoutBuilder(builder: (context, box) {
                  final cols = esAngosto ? 1 : (box.maxWidth > 1000 ? 4 : 2);
                  const gap = 24.0;
                  final w = (box.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: tarjetas
                        .map((t) => Revelar(child: _tarjetaContacto(t, w, estado)))
                        .toList(),
                  );
                }),
                const SizedBox(height: 40),
                ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: MapaUbicacion(
                    consulta: c.contactoDireccion,
                    alto: esAngosto ? 300 : 460,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaContacto(
      ({Widget logo, String titulo, String valor, String accion, VoidCallback? onTap}) t,
      double ancho,
      EstadoHorario? estado) {
    final esHorario = t.onTap == null;
    final colorAccion = esHorario
        ? (estado?.abierto == true ? const Color(0xFF58D68D) : const Color(0xFFFF7B7B))
        : const Color(0xFFFFC145);
    return SizedBox(
      width: ancho,
      child: HoverLift(
        onTap: t.onTap,
        builder: (context, hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 256,
          padding: const EdgeInsets.all(26),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: hover && !esHorario
                  ? const [Color(0xFF3A1317), Color(0xFF241012)]
                  : [Colors.white.withValues(alpha: 0.08), Colors.white.withValues(alpha: 0.03)],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: hover && !esHorario ? AppColors.red : Colors.white24, width: 1.5),
            boxShadow: [
              BoxShadow(
                  color: AppColors.red.withValues(alpha: hover && !esHorario ? 0.25 : 0),
                  blurRadius: 28,
                  offset: const Offset(0, 12)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedScale(
                  scale: hover && !esHorario ? 1.08 : 1,
                  duration: const Duration(milliseconds: 220),
                  child: t.logo),
              const SizedBox(height: 18),
              Text(t.titulo,
                  style: const TextStyle(
                      color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 0.6)),
              const SizedBox(height: 6),
              Expanded(
                child: Text(t.valor,
                    overflow: TextOverflow.fade,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700, height: 1.4)),
              ),
              Row(children: [
                if (esHorario) Icon(Icons.circle, size: 10, color: colorAccion),
                if (esHorario) const SizedBox(width: 8),
                Text(t.accion,
                    style: TextStyle(color: colorAccion, fontWeight: FontWeight.w800, fontSize: 14.5)),
                if (!esHorario) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.arrow_forward, size: 16, color: colorAccion),
                ],
              ]),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- Footer ----------

  Widget _buildFooter(bool esAngosto) {
    final c = SiteContent.actual;
    Widget enlace(String t, VoidCallback onTap) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(t, style: const TextStyle(color: Colors.white70, fontSize: 15)),
          ),
        );
    Widget titulo(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(t.toUpperCase(),
              style: const TextStyle(
                  color: AppColors.yellow, fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 1.4)),
        );
    final marca = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset('assets/images/logo_maykel.jpg', height: 76, fit: BoxFit.contain),
        ),
        const SizedBox(height: 16),
        const Text(
            'Repuestos para marcas chinas e insumos de faena minera. Consulta compatibilidad y reserva en línea; retira en tienda.',
            style: TextStyle(color: Colors.white60, fontSize: 14.5, height: 1.6)),
        const SizedBox(height: 18),
        ElevatedButton.icon(
          onPressed: () => launchUrl(enlaceWhatsapp(),
              mode: LaunchMode.externalApplication),
          icon: const LogoWhatsapp(size: 26),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF0E6B3A),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            textStyle: const TextStyle(fontWeight: FontWeight.w900),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          ),
          label: const Text('Escríbenos'),
        ),
      ],
    );
    final enlaces = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        titulo('Navegación'),
        enlace('Inicio', () => _scrollController.animateTo(0,
            duration: const Duration(milliseconds: 600), curve: Curves.easeInOutCubic)),
        enlace('Marcas', () => _scrollA(_marcasKey)),
        enlace('Categorías', () => _scrollA(_categoriasKey)),
        enlace('Servicios', () => _scrollA(_serviciosKey)),
        enlace('Catálogo', () => _scrollA(_catalogoKey)),
        enlace('Contacto', () => _scrollA(_contactoKey)),
      ],
    );
    final horario = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        titulo('Horario'),
        for (final l in c.contactoHorario.split(RegExp(r'[\n;]')).where((e) => e.trim().isNotEmpty))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Text(l.trim(), style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.4)),
          ),
        const SizedBox(height: 10),
        const Text('Dirección', style: TextStyle(color: Colors.white38, fontSize: 12.5)),
        const SizedBox(height: 4),
        InkWell(
          onTap: () => launchUrl(Uri.parse(c.contactoMapsUrl), mode: LaunchMode.externalApplication),
          child: Text(c.contactoDireccion,
              style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.4)),
        ),
      ],
    );
    final contacto = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        titulo('Contacto'),
        enlace('WhatsApp +${c.contactoWhatsapp}', () => launchUrl(
            enlaceWhatsapp(), mode: LaunchMode.externalApplication)),
        enlace(c.contactoEmail, () => launchUrl(Uri.parse('mailto:${c.contactoEmail}'))),
        enlace('Aviso legal', () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const AvisoLegalScreen()))),
        enlace('Acceso administrador', _abrirAdmin),
      ],
    );
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.char,
        border: Border(top: BorderSide(color: AppColors.red, width: 4)),
      ),
      padding: EdgeInsets.fromLTRB(esAngosto ? 20 : 60, esAngosto ? 36 : 64, esAngosto ? 20 : 60, 24),
      child: Centrado(
        child: Column(
          children: [
            if (esAngosto)
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                marca,
                const SizedBox(height: 28),
                enlaces,
                const SizedBox(height: 24),
                horario,
                const SizedBox(height: 24),
                contacto,
              ])
            else
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 4, child: marca),
                const SizedBox(width: 48),
                Expanded(flex: 2, child: enlaces),
                const SizedBox(width: 32),
                Expanded(flex: 3, child: horario),
                const SizedBox(width: 32),
                Expanded(flex: 3, child: contacto),
              ]),
            const SizedBox(height: 36),
            const Divider(color: Colors.white12),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 6,
              children: [
                Text('© ${DateTime.now().year} ${c.footerDerechos}',
                    style: const TextStyle(color: Colors.white38, fontSize: 12.5)),
                const Text('Hecho en Calama, Región de Antofagasta',
                    style: TextStyle(color: Colors.white38, fontSize: 12.5)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
