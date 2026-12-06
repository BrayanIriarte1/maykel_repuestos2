import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

import 'api_service.dart';
import 'screens/admin_screen.dart';
import 'screens/aviso_legal_screen.dart';
import 'screens/home_screen.dart';
import 'screens/restablecer_clave_screen.dart';

/// Pantallas con dirección propia en el navegador (#/aviso-legal, #/admin...).
///
/// Cada pantalla que se abre con un clic agrega una entrada al historial del
/// navegador, así que sus flechas atrás/adelante se mueven dentro del sitio
/// en vez de salir de él.
enum Pantalla { inicio, avisoLegal, admin, restablecer }

const _rutas = {
  Pantalla.inicio: '/',
  Pantalla.avisoLegal: '/aviso-legal',
  Pantalla.admin: '/admin',
  Pantalla.restablecer: '/restablecer',
};

/// Lo que muestra la dirección: la pantalla, su posición en el historial de
/// esta pestaña (0 = primera entrada del sitio) y, solo al llegar desde el
/// correo de recuperación, el enlace para cambiar la contraseña.
class RutaApp {
  const RutaApp(this.pantalla, {this.indice = 0, this.token = ''});
  final Pantalla pantalla;
  final int indice;
  final String token;
}

class LectorRutas extends RouteInformationParser<RutaApp> {
  const LectorRutas();

  @override
  Future<RutaApp> parseRouteInformation(RouteInformation routeInformation) async {
    final info = routeInformation;
    final ruta = info.uri.path.isEmpty ? '/' : info.uri.path;
    final pantalla = _rutas.entries
        .firstWhere((e) => e.value == ruta, orElse: () => const MapEntry(Pantalla.inicio, '/'))
        .key;
    final estado = info.state;
    final indice = estado is Map && estado['i'] is num ? (estado['i'] as num).toInt() : 0;
    return RutaApp(pantalla, indice: indice, token: info.uri.queryParameters['t'] ?? '');
  }

  /// El enlace del correo no se guarda en la dirección ni en el historial.
  @override
  RouteInformation restoreRouteInformation(RutaApp ruta) =>
      RouteInformation(uri: Uri.parse(_rutas[ruta.pantalla]!), state: {'i': ruta.indice});
}

enum _Reporte { agregar, reemplazar, omitir }

/// Escribe la dirección en el navegador: agrega una entrada solo cuando se
/// abre una pantalla con un clic; en los demás casos (recarga, redirecciones,
/// flechas del navegador) reemplaza la actual.
class ProveedorRutas extends RouteInformationProvider with WidgetsBindingObserver, ChangeNotifier {
  ProveedorRutas()
      : _value = RouteInformation(
          uri: Uri.parse(WidgetsBinding.instance.platformDispatcher.defaultRouteName),
          state: {'i': _indiceInicial()},
        );

  RouteInformation _value;

  @override
  RouteInformation get value => _value;

  /// Al recargar, el navegador conserva el estado de la entrada: así se sabe
  /// si hay páginas del sitio antes de esta.
  static int _indiceInicial() {
    try {
      final estado = web.window.history.state.dartify();
      if (estado is Map) {
        final interno = estado['state'];
        if (interno is Map && interno['i'] is num) return (interno['i'] as num).toInt();
      }
    } catch (_) {}
    return 0;
  }

  @override
  void routerReportsNewRouteInformation(
    RouteInformation routeInformation, {
    RouteInformationReportingType type = RouteInformationReportingType.none,
  }) {
    final reporte = RutasApp.instancia._tomarReporte();
    _value = routeInformation;
    if (reporte == _Reporte.omitir) return;
    SystemNavigator.selectMultiEntryHistory();
    SystemNavigator.routeInformationUpdated(
      uri: routeInformation.uri,
      state: routeInformation.state,
      replace: reporte == _Reporte.reemplazar,
    );
  }

  /// Flechas atrás/adelante del navegador.
  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    _value = routeInformation;
    notifyListeners();
    return true;
  }

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) WidgetsBinding.instance.addObserver(this);
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) WidgetsBinding.instance.removeObserver(this);
  }
}

/// Pila de pantallas: el inicio siempre abajo y, encima, como mucho una
/// pantalla (aviso legal, panel o restablecer contraseña).
class RutasApp extends RouterDelegate<RutaApp>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<RutaApp> {
  RutasApp._();
  static final instancia = RutasApp._();

  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  Pantalla? _arriba;
  String _token = '';
  int _indice = 0;
  _Reporte _reporte = _Reporte.reemplazar;
  Completer<void>? _alSalir;

  _Reporte _tomarReporte() {
    final r = _reporte;
    _reporte = _Reporte.reemplazar;
    return r;
  }

  @override
  RutaApp get currentConfiguration => RutaApp(_arriba ?? Pantalla.inicio, indice: _indice);

  /// Abre una pantalla por un clic: queda en el historial del navegador.
  /// Termina cuando el usuario sale de ella.
  Future<void> abrir(Pantalla pantalla) {
    _cerrarArriba();
    _arriba = pantalla == Pantalla.inicio ? null : pantalla;
    _indice++;
    _reporte = _Reporte.agregar;
    notifyListeners();
    return (_alSalir = Completer<void>()).future;
  }

  /// Cambia de pantalla sin dejar la actual en el historial (por ejemplo,
  /// al terminar de restablecer la contraseña).
  void reemplazar(Pantalla pantalla) {
    _cerrarArriba();
    _arriba = pantalla == Pantalla.inicio ? null : pantalla;
    _reporte = _Reporte.reemplazar;
    notifyListeners();
  }

  void _cerrarArriba() {
    final c = _alSalir;
    _alSalir = null;
    if (c != null && !c.isCompleted) c.complete();
  }

  /// El navegador cambió la dirección (flechas, recarga o enlace directo).
  @override
  Future<void> setNewRoutePath(RutaApp ruta) async {
    var pantalla = ruta.pantalla;
    // Sin sesión, #/admin muestra el inicio (y la dirección se corrige).
    if (pantalla == Pantalla.admin && !ApiService.instance.sesionAdminActiva) {
      pantalla = Pantalla.inicio;
    }
    final nueva = pantalla == Pantalla.inicio ? null : pantalla;
    if (nueva != _arriba) _cerrarArriba();
    _arriba = nueva;
    _indice = ruta.indice;
    if (pantalla == Pantalla.restablecer) _token = ruta.token;
    _reporte = _Reporte.reemplazar;
    notifyListeners();
  }

  /// Se cerró la pantalla de arriba desde la app (flecha de la barra,
  /// "Cerrar sesión" o sesión vencida): equivale a la flecha del navegador.
  void _alQuitarPagina(Page<Object?> pagina) {
    if (pagina.key == const ValueKey(Pantalla.inicio)) return;
    _cerrarArriba();
    _arriba = null;
    if (_indice > 0) {
      // La entrada anterior del historial es el inicio: se vuelve a ella
      // para que "adelante" siga funcionando como en cualquier sitio.
      _indice--;
      _reporte = _Reporte.omitir;
      notifyListeners();
      web.window.history.back();
    } else {
      _reporte = _Reporte.reemplazar;
      notifyListeners();
    }
  }

  Widget _pantalla(Pantalla p) => switch (p) {
        Pantalla.inicio => const HomeScreen(),
        Pantalla.avisoLegal => const AvisoLegalScreen(),
        Pantalla.admin => const AdminScreen(),
        Pantalla.restablecer => RestablecerClaveScreen(token: _token),
      };

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: navigatorKey,
      pages: [
        for (final p in [Pantalla.inicio, if (_arriba case final a?) a])
          MaterialPage<void>(key: ValueKey(p), name: _rutas[p], child: _pantalla(p)),
      ],
      onDidRemovePage: _alQuitarPagina,
    );
  }
}
