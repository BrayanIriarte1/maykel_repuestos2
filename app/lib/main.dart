import 'package:flutter/material.dart';

import 'api_service.dart';
import 'config.dart';
import 'navegacion.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Si el administrador recarga la página, su sesión se recupera (y se valida
  // con el servidor) antes de dibujar la primera pantalla.
  await ApiService.instance.restaurarSesion();
  runApp(const MaykelRepuestosApp());
}

class MaykelRepuestosApp extends StatefulWidget {
  const MaykelRepuestosApp({super.key});

  @override
  State<MaykelRepuestosApp> createState() => _MaykelRepuestosAppState();
}

class _MaykelRepuestosAppState extends State<MaykelRepuestosApp> {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  final _proveedor = ProveedorRutas();

  @override
  void initState() {
    super.initState();
    ApiService.instance.sesionCerrada.addListener(_alCerrarSesion);
  }

  @override
  void dispose() {
    ApiService.instance.sesionCerrada.removeListener(_alCerrarSesion);
    _proveedor.dispose();
    super.dispose();
  }

  /// El servidor rechazó la sesión (venció o el usuario fue desactivado).
  void _alCerrarSesion() {
    RutasApp.instancia.navigatorKey.currentState?.popUntil((r) => r.isFirst);
    _messengerKey.currentState?.showSnackBar(const SnackBar(
      content: Text('Tu sesión expiró. Inicia sesión nuevamente para continuar.'),
      duration: Duration(seconds: 5),
    ));
  }

  @override
  Widget build(BuildContext context) {
    // La dirección del navegador refleja dónde estás (#/aviso-legal, #/admin):
    // las flechas atrás/adelante se mueven entre pantallas del sitio y
    // recargar te deja en el mismo lugar si la sesión sigue activa.
    return MaterialApp.router(
      title: 'Maykel Repuestos 2 | Repuestos automotrices en Calama',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      scaffoldMessengerKey: _messengerKey,
      routerDelegate: RutasApp.instancia,
      routeInformationParser: const LectorRutas(),
      routeInformationProvider: _proveedor,
    );
  }
}
