// Notificaciones de reservas (RF04): WhatsApp Cloud API (Meta) y correo SMTP.
// Si WhatsApp falla, se envía el respaldo por correo (HU-04, escenario 2).
// Nada se envía si las variables de entorno no están configuradas.
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';

import 'pdf_reserva.dart';

class ResultadoNotificacion {
  final bool whatsapp;
  final bool email;
  const ResultadoNotificacion({required this.whatsapp, required this.email});
}

class Notificador {
  final Map<String, String> env;
  Notificador(this.env);

  /// Basta el token y el número emisor: el aviso al cliente usa el teléfono
  /// de la reserva y el aviso al equipo es opcional (WHATSAPP_DESTINO).
  bool get whatsappConfigurado =>
      (env['WHATSAPP_TOKEN'] ?? '').isNotEmpty && (env['WHATSAPP_PHONE_ID'] ?? '').isNotEmpty;

  /// CallMeBot: servicio gratuito que envía WhatsApp a UN número propio, que
  /// lo autorizó una vez enviando un mensaje al bot. Sirve para avisar al
  /// equipo sin cuenta de Meta; no puede escribir a los clientes.
  bool get callmebotConfigurado =>
      (env['CALLMEBOT_TELEFONO'] ?? '').isNotEmpty && (env['CALLMEBOT_APIKEY'] ?? '').isNotEmpty;

  Future<void> _enviarCallmebot(String texto) async {
    final uri = Uri.https('api.callmebot.com', '/whatsapp.php', {
      'phone': '+${normalizarTelefono(env['CALLMEBOT_TELEFONO']!)}',
      'text': texto.length > 1500 ? '${texto.substring(0, 1499)}…' : texto,
      'apikey': env['CALLMEBOT_APIKEY']!.trim(),
    });
    final resp = await http.get(uri).timeout(const Duration(seconds: 15));
    final cuerpo = resp.body.toLowerCase();
    // CallMeBot responde 200 incluso con algunos errores: se revisa el texto.
    if (resp.statusCode != 200 || cuerpo.contains('error') || cuerpo.contains('apikey is invalid')) {
      final limpio = resp.body.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      throw StateError('CallMeBot: ${limpio.length > 160 ? limpio.substring(0, 160) : limpio}');
    }
  }

  String get _idioma => (env['WHATSAPP_PLANTILLA_IDIOMA'] ?? '').trim().isEmpty
      ? 'es'
      : env['WHATSAPP_PLANTILLA_IDIOMA']!.trim();
  String get _plantillaCliente => (env['WHATSAPP_PLANTILLA_CLIENTE'] ?? '').trim();
  String get _plantillaEquipo => (env['WHATSAPP_PLANTILLA_EQUIPO'] ?? '').trim();

  bool get smtpConfigurado =>
      (env['SMTP_HOST'] ?? '').isNotEmpty &&
      (env['SMTP_USER'] ?? '').isNotEmpty &&
      (env['SMTP_PASS'] ?? '').isNotEmpty &&
      (env['EMAIL_DESTINO'] ?? '').isNotEmpty;

  String _resumen(Map<String, dynamic> r, List<String> lineas) {
    final b = StringBuffer()
      ..writeln('Nueva reserva ${r['folio']} - Maykel Repuestos 2')
      ..writeln('Cliente: ${r['nombre']}')
      ..writeln('Teléfono: ${r['telefono']}')
      ..writeln('Correo: ${r['email']}');
    if ((r['nota'] ?? '').toString().isNotEmpty) {
      b.writeln('Nota: ${r['nota']}');
    }
    b.writeln('Repuestos:');
    for (final l in lineas) {
      b.writeln('- $l');
    }
    return b.toString();
  }

  /// Número en formato internacional sin «+» (el que exige Meta).
  /// Acepta los formatos chilenos habituales: «9 1234 5678», «+56 9…», «56 9…».
  static String normalizarTelefono(String numero) {
    final d = numero.replaceAll(RegExp(r'\D'), '');
    if (d.length == 9 && d.startsWith('9')) return '56$d';
    if (d.length == 8) return '569$d';
    return d;
  }

  /// Meta no acepta saltos de línea, tabulaciones ni más de 4 espacios seguidos
  /// en los parámetros de una plantilla.
  static String _param(String s, {int max = 300}) {
    final limpio = s.replaceAll(RegExp(r'[\r\n\t]+'), ' · ').replaceAll(RegExp(r' {2,}'), ' ').trim();
    return limpio.length > max ? '${limpio.substring(0, max - 1)}…' : (limpio.isEmpty ? '-' : limpio);
  }

  /// Envía por la API de WhatsApp Cloud. Con [plantilla] usa un mensaje de
  /// plantilla aprobado (obligatorio para escribir primero a una persona);
  /// sin ella envía texto libre, que Meta solo entrega si esa persona le
  /// escribió al negocio en las últimas 24 horas.
  /// Lanza [StateError] con el motivo que informa Meta si el envío falla.
  Future<void> _enviarWhatsapp(String destino,
      {String? texto, String? plantilla, String? idioma, List<String> parametros = const []}) async {
    final version = (env['WHATSAPP_API_VERSION'] ?? '').trim().isEmpty ? 'v23.0' : env['WHATSAPP_API_VERSION']!.trim();
    final cuerpo = <String, dynamic>{
      'messaging_product': 'whatsapp',
      'to': normalizarTelefono(destino),
      if (plantilla != null && plantilla.isNotEmpty) ...{
        'type': 'template',
        'template': {
          'name': plantilla,
          'language': {'code': idioma ?? _idioma},
          if (parametros.isNotEmpty)
            'components': [
              {
                'type': 'body',
                'parameters': [for (final p in parametros) {'type': 'text', 'text': _param(p)}],
              }
            ],
        },
      } else ...{
        'type': 'text',
        'text': {'body': texto ?? ''},
      },
    };
    final resp = await http
        .post(
          Uri.parse('https://graph.facebook.com/$version/${env['WHATSAPP_PHONE_ID']}/messages'),
          headers: {
            'Authorization': 'Bearer ${env['WHATSAPP_TOKEN']}',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(cuerpo),
        )
        .timeout(const Duration(seconds: 8));
    if (resp.statusCode >= 200 && resp.statusCode < 300) return;
    var motivo = 'HTTP ${resp.statusCode}';
    try {
      final err = (jsonDecode(resp.body) as Map)['error'] as Map;
      final detalle = (err['error_data'] as Map?)?['details'];
      motivo = '${err['message']}${detalle != null ? ' ($detalle)' : ''} [código ${err['code']}]';
    } catch (_) {}
    throw StateError('WhatsApp: $motivo');
  }

  /// Resumen de los repuestos en una línea (para el parámetro de la plantilla).
  static String _repuestosEnLinea(List<String> lineas) => lineas.join('; ');

  Future<bool> _enviarEmail(String asunto, String texto,
      {List<int>? pdf, String? nombrePdf, List<String>? para}) async {
    if (!smtpConfigurado) return false;
    final servidor = SmtpServer(
      env['SMTP_HOST']!,
      port: int.tryParse(env['SMTP_PORT'] ?? '') ?? 587,
      username: env['SMTP_USER'],
      password: env['SMTP_PASS'],
      ssl: (env['SMTP_SSL'] ?? 'false') == 'true',
    );
    final destinos = para ??
        env['EMAIL_DESTINO']!.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final mensaje = Message()
      ..from = Address(env['SMTP_FROM'] ?? env['SMTP_USER']!, 'Maykel Repuestos 2')
      ..recipients.addAll(destinos)
      ..subject = asunto
      ..text = texto;
    if (pdf != null) {
      mensaje.attachments.add(StreamAttachment(
          Stream.value(pdf), 'application/pdf',
          fileName: nombrePdf ?? 'reserva.pdf'));
    }
    await send(mensaje, servidor).timeout(const Duration(seconds: 12));
    return true;
  }

  /// Correo con el enlace para crear una nueva contraseña del panel.
  Future<bool> enviarRecuperacionClave(
      String correo, String nombre, String usuario, String enlace) {
    final texto = '''
Hola $nombre:

Recibimos una solicitud para restablecer la contraseña del panel de Maykel Repuestos 2 (usuario: $usuario).

Para crear una nueva contraseña abre este enlace:
$enlace

El enlace sirve una sola vez y vence en 30 minutos.

Si no fuiste tú, ignora este correo: tu contraseña actual sigue funcionando.

Maykel Repuestos 2
''';
    return _enviarEmail('Restablecer tu contraseña del panel', texto,
        para: [correo]);
  }

  /// Qué canales están listos y qué variables faltan (sin revelar secretos).
  Map<String, dynamic> estado() {
    String enmascarar(String v) => v.length <= 4 ? '••••' : '${v.substring(0, 2)}••••${v.substring(v.length - 2)}';
    final faltaSmtp = [
      for (final k in ['SMTP_HOST', 'SMTP_USER', 'SMTP_PASS', 'EMAIL_DESTINO'])
        if ((env[k] ?? '').isEmpty) k
    ];
    final faltaWa = [
      for (final k in ['WHATSAPP_TOKEN', 'WHATSAPP_PHONE_ID'])
        if ((env[k] ?? '').isEmpty) k
    ];
    return {
      'correo': {
        'configurado': smtpConfigurado,
        'servidor': env['SMTP_HOST'] ?? '',
        'puerto': env['SMTP_PORT'] ?? '587',
        'usuario': enmascarar(env['SMTP_USER'] ?? ''),
        'destinatarios': (env['EMAIL_DESTINO'] ?? '')
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
        'faltantes': faltaSmtp,
      },
      'whatsapp': {
        'configurado': whatsappConfigurado || callmebotConfigurado,
        // «meta»: API oficial (puede escribir al cliente); «callmebot»: solo al número del equipo.
        'modo': whatsappConfigurado ? 'meta' : (callmebotConfigurado ? 'callmebot' : ''),
        'destino': callmebotConfigurado && !whatsappConfigurado
            ? enmascarar(normalizarTelefono(env['CALLMEBOT_TELEFONO']!))
            : ((env['WHATSAPP_DESTINO'] ?? '').isEmpty ? '' : enmascarar(env['WHATSAPP_DESTINO']!)),
        'plantillaCliente': _plantillaCliente,
        'plantillaEquipo': _plantillaEquipo,
        'faltantes': faltaWa,
      },
    };
  }

  /// Envía un mensaje de prueba por el canal indicado y devuelve el resultado o el motivo del fallo.
  Future<Map<String, dynamic>> probar(String canal, {String? destinoCorreo, String? destinoWhatsapp}) async {
    final inicio = DateTime.now();
    try {
      bool ok;
      if (canal == 'whatsapp' && !whatsappConfigurado && callmebotConfigurado) {
        await _enviarCallmebot('Prueba de Maykel Repuestos 2: las notificaciones de reservas por WhatsApp funcionan.');
        ok = true;
      } else if (canal == 'whatsapp') {
        if (!whatsappConfigurado) {
          return {'ok': false, 'error': 'Faltan variables: ${(estado()['whatsapp'] as Map)['faltantes']}'};
        }
        final destino = (destinoWhatsapp ?? '').trim().isNotEmpty ? destinoWhatsapp!.trim() : (env['WHATSAPP_DESTINO'] ?? '');
        if (normalizarTelefono(destino).length < 10) {
          return {'ok': false, 'error': 'Indica el número de WhatsApp de destino (por ejemplo, +56 9 1234 5678).'};
        }
        // La prueba usa la misma plantilla que recibe el cliente, con datos de ejemplo;
        // sin plantilla configurada, «hello_world», que Meta crea en toda cuenta nueva.
        if (_plantillaCliente.isNotEmpty) {
          await _enviarWhatsapp(destino,
              plantilla: _plantillaCliente,
              parametros: ['Cliente de prueba', 'RES-0000', 'Filtro de aceite (1 u.)']);
        } else {
          await _enviarWhatsapp(destino, plantilla: 'hello_world', idioma: 'en_US');
        }
        ok = true;
      } else {
        if (!smtpConfigurado) {
          return {'ok': false, 'error': 'Faltan variables: ${(estado()['correo'] as Map)['faltantes']}'};
        }
        ok = await _enviarEmail('Prueba de correo - Maykel Repuestos 2',
            'Si recibes este mensaje, el envío de correos de la plataforma funciona correctamente.',
            para: (destinoCorreo != null && destinoCorreo.contains('@')) ? [destinoCorreo] : null);
      }
      return {
        'ok': ok,
        'ms': DateTime.now().difference(inicio).inMilliseconds,
        if (!ok) 'error': 'El proveedor rechazó el mensaje. Revisa el token o el número.',
      };
    } catch (e) {
      var msg = e.toString();
      if (msg.contains('Authentication') || msg.contains('535') || msg.contains('Username and Password')) {
        msg = 'Gmail rechazó la contraseña. Usa una «contraseña de aplicación» de 16 letras (no la clave normal) y verifica que la verificación en 2 pasos esté activa.';
      } else if (msg.contains('TimeoutException')) {
        msg = 'Tiempo de espera agotado: revisa SMTP_HOST/SMTP_PORT y que el servidor tenga salida a internet por ese puerto.';
      } else if (msg.length > 220) {
        msg = '${msg.substring(0, 220)}…';
      }
      return {'ok': false, 'error': msg};
    }
  }

  /// Nunca lanza: un fallo de mensajería no debe romper la reserva del cliente.
  Future<ResultadoNotificacion> notificarReserva(
      Map<String, dynamic> reserva, List<String> lineas,
      {List<String>? lineasCliente, Uint8List? pdfListo}) async {
    // [lineas] lleva los códigos internos (aviso al equipo); al cliente se le
    // envían solo nombre y cantidad.
    final lineasPublicas = lineasCliente ?? lineas;
    final texto = _resumen(reserva, lineas);
    var okWa = false;
    var okMail = false;
    if (whatsappConfigurado) {
      // 1) Confirmación al cliente, al teléfono que dejó en la reserva.
      final telefonoCliente = '${reserva['telefono'] ?? ''}';
      if (_plantillaCliente.isNotEmpty && normalizarTelefono(telefonoCliente).length >= 10) {
        try {
          await _enviarWhatsapp(telefonoCliente,
              plantilla: _plantillaCliente,
              parametros: ['${reserva['nombre']}', '${reserva['folio']}', _repuestosEnLinea(lineasPublicas)]);
          okWa = true;
        } catch (e) {
          print('⚠️ WhatsApp al cliente falló (${reserva['folio']}): $e');
        }
      }
      // 2) Aviso al equipo (opcional): con plantilla si existe; si no, texto libre.
      final destinoEquipo = env['WHATSAPP_DESTINO'] ?? '';
      if (destinoEquipo.isNotEmpty) {
        try {
          if (_plantillaEquipo.isNotEmpty) {
            await _enviarWhatsapp(destinoEquipo, plantilla: _plantillaEquipo, parametros: [
              '${reserva['folio']}',
              '${reserva['nombre']}',
              '${reserva['telefono']}',
              _repuestosEnLinea(lineas),
            ]);
          } else {
            await _enviarWhatsapp(destinoEquipo, texto: texto);
          }
          okWa = true;
        } catch (e) {
          print('⚠️ WhatsApp al equipo falló (${reserva['folio']}): $e');
        }
      }
    }
    // 3) Aviso al número del equipo por CallMeBot (sin cuenta de Meta).
    if (callmebotConfigurado) {
      try {
        await _enviarCallmebot(texto);
        okWa = true;
      } catch (e) {
        print('⚠️ CallMeBot falló (${reserva['folio']}): $e');
      }
    }
    try {
      final pdf = pdfListo ?? await generarPdfReserva(reserva, lineasPublicas);
      okMail = await _enviarEmail('Nueva reserva ${reserva['folio']}', texto,
          pdf: pdf, nombrePdf: '${reserva['folio']}.pdf');
      // Confirmación al cliente con su comprobante; si falla no afecta al aviso interno.
      final correoCliente = '${reserva['email'] ?? ''}'.trim();
      if (smtpConfigurado && correoCliente.contains('@')) {
        try {
          await _enviarEmail(
              'Recibimos tu reserva ${reserva['folio']} - Maykel Repuestos 2',
              'Hola ${reserva['nombre']},\n\n'
              'Recibimos tu reserva ${reserva['folio']}. Adjuntamos tu comprobante en PDF.\n'
              'Un ejecutivo confirmará la disponibilidad y te avisará por WhatsApp o correo cuando '
              'puedas retirar en Vargas #2275, Calama.\n\n'
              'Repuestos:\n${lineasPublicas.map((l) => '- $l').join('\n')}\n\n'
              'Este comprobante no constituye una venta ni un cobro.\n'
              'Maykel Repuestos 2',
              pdf: pdf,
              nombrePdf: '${reserva['folio']}.pdf',
              para: [correoCliente]);
        } catch (e) {
          print('⚠️ No se pudo confirmar al cliente (${reserva['folio']}): $e');
        }
      }
    } catch (e) {
      print('⚠️ SMTP falló (${reserva['folio']}): $e');
    }
    return ResultadoNotificacion(whatsapp: okWa, email: okMail);
  }
}
