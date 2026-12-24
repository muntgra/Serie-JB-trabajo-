// =====================================================================================
//  SINCRONIZACIÓN POR WI-FI (APAGADA DE FÁBRICA) — la misma del Registro de Gastos JB
// =====================================================================================
//  Cómo funciona, en criollo:
//
//   · La PC «atiende» (es el servidor) y el celular «llama» (es el cliente). Solo dentro de la
//     red de la casa: nada pasa por internet, no hay cuentas ni servidores de nadie.
//   · Para encontrarse, el celular grita en la red «¿hay algún Presupuestos JB?» (UDP 47355)
//     y la PC contesta con su nombre. Si el celular ya sabe la dirección de la PC, prueba esa
//     primero.
//   · Se EMPAREJAN una sola vez: la PC muestra un QR (o un código de 6 números que dura 10
//     minutos y sirve una vez). Los dos se quedan con una clave secreta larga (en
//     sincronizacion.json, nunca en los respaldos). Cada pedido va FIRMADO con esa clave: otro
//     aparato de la red no puede pedir ni cambiar datos. (Lo que viaja no va cifrado: queda
//     dentro del Wi-Fi de la casa, que ya tiene su contraseña.)
//   · Sincronizar: el celular le pide a la PC su estado (GET /estado), junta los dos con
//     fusionar() (lib/datos/sincro.dart) y, si se borraría mucho de golpe, pregunta. Antes de
//     cambiar nada cada aparato guarda una copia «antes de sincronizar». Después manda el
//     resultado a la PC (POST /aplicar) y lo aplica él también. Los dos quedan iguales.
//   · INSTANTÁNEO: con la app del celular abierta,
//       - cada cambio en el celular se manda a los 1-2 segundos;
//       - el celular deja una «llamada en espera» con la PC (POST /esperar): la PC la contesta
//         apenas cambia algo de su lado, y el celular sincroniza enseguida.
//     Al mandar la app al fondo hace un último envío. Con la app cerrada NO se sincroniza
//     (desde la 1.0.12 nada queda en segundo plano): al abrirla se pone al día.
//   · Si la PC cambió algo entre que el celular pidió y mandó, la PC dice «esperá» (409) y el
//     celular vuelve a empezar: nunca se pisa un cambio.
//   · Versiones distintas: mientras el «idioma» (protocoloSincro) sea el mismo, se entienden, y
//     los datos que una versión no conoce se conservan. Si el idioma cambió, se avisa cuál
//     actualizar y no se toca nada.
//
//  PUERTOS PROPIOS (47354 HTTP y 47355 UDP; el timbre de la app es el 47353): distintos de los de
//  las otras apps JB (Trabajo 47321-47323, Gastos 47333-47335, Reseñas 47343-47345), porque
//  pueden estar todas abiertas en la misma PC.
//  El tema (claro/oscuro), la carpeta de los PDF y lo que se está mirando (filtros, búsqueda) son
//  de cada aparato.
//  Desconectar o apagar la sincronización NUNCA borra datos: solo olvida la clave.
// =====================================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'almacen.dart';
import 'editor.dart';
import 'sincro.dart';

/// «Idioma» de la sincronización. Solo se sube si cambia la forma de hablar entre aparatos.
/// (2: se suman los contactos y lugares frecuentes. 3: el estado «En pausa», que una versión vieja
/// leería como Borrador; un aparato con una versión anterior avisa que hay que actualizar.)
// (Serie JB: puertos, nombre en la red y esquema PROPIOS, distintos de los de la app suelta, para
// que nunca se conecte ni se confunda con ella aunque las dos estén en la misma PC o la misma red.
// Rango de Serie JB: 47360 timbre · 47361-47362 Trabajo · 47364-47365 Gastos · 47367-47368 Presupuestos.)
const protocoloSincro = 3;
/// (No es const solo para que las pruebas usen un puerto libre: en Linux el 47354 cae dentro de los
/// puertos que el sistema presta al azar y a veces está ocupado. La app usa siempre 47354.)
int puertoSincro = 47367;
const puertoBuscar = 47368;
const versionApp = String.fromEnvironment('VERSION', defaultValue: 'de prueba');
const _grito = 'SERIE-JB-PRESUPUESTOS?';
const _minutosCodigo = 10;
const _toleranciaHora = Duration(minutes: 10);
/// Cuánto se queda la PC con la «llamada en espera» antes de contestar «nada nuevo».
const _esperaMax = Duration(seconds: 25);
/// Cuánto espera el celular, después de un cambio, para mandarlo (junta varios cambios seguidos).
const _demoraEnvio = Duration(milliseconds: 1500);
/// Link del QR: lo abre la app del celular (AndroidManifest: esquema seriejbpresupuestos).
const esquemaLink = 'seriejbpresupuestos';
/// Nombre de la app en la red (para no confundirse con las otras apps JB).
const _app = 'serie-jb-presupuestos';

String _azar(int bytes) {
  final r = Random.secure();
  return base64Url.encode(List.generate(bytes, (_) => r.nextInt(256))).replaceAll('=', '');
}

String _firma(String secreto, String metodo, String ruta, String hora, List<int> cuerpo) =>
    Hmac(sha256, utf8.encode(secreto)).convert(utf8.encode('$metodo\n$ruta\n$hora\n${sha256.convert(cuerpo)}')).toString();

bool _iguales(String a, String b) {
  if (a.length != b.length) return false;
  var x = 0;
  for (var i = 0; i < a.length; i++) {
    x |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return x == 0;
}

/// ¿Viene de la red de la casa? Solo se atiende a direcciones privadas (192.168.x.x, 10.x.x.x,
/// 172.16–31.x.x, las «link-local» y la misma PC): aunque el router dejara pasar algo desde
/// internet, la PC no le contesta. (La sincronización es solo por el Wi-Fi de la casa.)
bool esDeLaCasa(InternetAddress? a) {
  if (a == null) return false;
  if (a.isLoopback || a.isLinkLocal) return true;
  if (a.type != InternetAddressType.IPv4) return false;
  final b = a.rawAddress;
  return b[0] == 10 || (b[0] == 172 && b[1] >= 16 && b[1] <= 31) || (b[0] == 192 && b[1] == 168);
}

/// Huella del contenido (para saber si cambió algo).
String huellaEstado(Map est) => sha256.convert(utf8.encode(jsonEncode({'i': est['items'], 'b': est['borrados']}))).toString();

/// Un aparato emparejado.
class ParSincro {
  ParSincro({required this.id, required this.nombre, required this.secreto, this.ip, this.ultimaSincro = 0});
  final String id, secreto;
  String nombre;
  String? ip;
  int ultimaSincro;

  Map<String, dynamic> aMapa() => {'id': id, 'nombre': nombre, 'secreto': secreto, 'ip': ip, 'ultimaSincro': ultimaSincro};
  static ParSincro? deMapa(Object? m) {
    if (m is! Map || m['id'] is! String || m['secreto'] is! String) return null;
    return ParSincro(id: m['id'] as String, nombre: (m['nombre'] ?? 'Aparato').toString(), secreto: m['secreto'] as String, ip: m['ip'] as String?, ultimaSincro: (m['ultimaSincro'] as num? ?? 0).toInt());
  }
}

/// Una PC encontrada en la red.
class PcEncontrada {
  PcEncontrada(this.ip, this.id, this.nombre, this.protocolo, this.version);
  final String ip, id, nombre, version;
  final int protocolo;
}

/// Resumen de la última sincronización con cambios (para mostrar en la ventana).
class ResumenSincro {
  ResumenSincro({required this.hora, required this.con, required this.ok, required this.texto});
  final int hora;
  final String con, texto;
  final bool ok;
  Map<String, dynamic> aMapa() => {'hora': hora, 'con': con, 'ok': ok, 'texto': texto};
  static ResumenSincro? deMapa(Object? m) => m is Map ? ResumenSincro(hora: (m['hora'] as num? ?? 0).toInt(), con: '${m['con'] ?? ''}', ok: m['ok'] == true, texto: '${m['texto'] ?? ''}') : null;
}

/// Cómo está la sincronización, para el puntito de color y la ventana.
enum EstadoSincro {
  /// gris: apagada
  apagada,
  /// gris: activada pero sin el otro aparato conectado todavía
  sinConectar,
  /// verde: hablando con el otro aparato, al día
  alDia,
  /// ámbar: no encuentra al otro aparato (apagado, otro Wi-Fi...) o hay algo para confirmar
  esperando,
}

class _Falla implements Exception {
  _Falla(this.mensaje);
  final String mensaje;
}

/// Maneja todo: la configuración, el servidor de la PC y las llamadas del celular.
class Sincronizador extends ChangeNotifier {
  Sincronizador(this.reg, {bool? esServidor}) : esServidor = esServidor ?? !Platform.isAndroid;

  final Editor reg;
  /// true en la PC (atiende), false en el celular (llama).
  final bool esServidor;
  Almacen? get _almacen => reg.almacen;

  bool activa = false;
  String miId = '';
  String miNombre = '';
  final List<ParSincro> pares = [];
  /// La última sincronización que trajo o llevó algo.
  ResumenSincro? ultimo;
  /// Última vez que se habló bien con el otro aparato (aunque no hubiera cambios).
  int ultimoContacto = 0;
  /// PC: la última «llamada en espera» del celular llegó con la app en el fondo (ver [estado]).
  bool celularEnFondo = false;
  /// Si el último intento falló, por qué (para el estado ámbar).
  String? problema;

  /// Lo que se está haciendo ahora («Sincronizando…»); null si nada.
  String? haciendo;
  bool get ocupado => haciendo != null;
  /// Aviso para mostrar una vez como cartelito («Llegó del celular: 2 presupuestos nuevos»).
  String? aviso;
  int numeroAviso = 0;

  /// La pantalla lo completa para preguntar antes de una sincronización que borraría mucho.
  /// Sin él (segundo plano), esa sincronización no se hace sola y queda esperando.
  Future<bool> Function(ResultadoFusion r)? preguntar;

  // PC
  HttpServer? _http;
  RawDatagramSocket? _udp;
  String? codigo;
  DateTime? codigoVence;
  int _intentosMal = 0;
  String? errorServidor;
  final List<Completer<void>> _enEspera = [];
  // celular
  bool _enPrimerPlano = true;
  /// CELULAR: seguir conectado con la PC aunque la app esté en el fondo. Serie JB lo prende cuando
  /// «Siempre activa» mantiene viva la app con su notificación fija (lib/serie/segundo_plano.dart):
  /// la «llamada en espera» sigue abierta y la PC ve al celular conectado, sin abrir la app.
  bool seguirEnFondo = false;
  bool get _escuchando => _enPrimerPlano || seguirEnFondo;
  int _vueltaEscucha = 0;
  Timer? _envio;
  bool _pendiente = false;
  int _cambiosEnviados = -1;
  String? _huellaPc;
  /// Borrado grande que el usuario canceló (huellas de los dos lados): no se vuelve a preguntar
  /// hasta que cambie algo.
  String? _rechazado;

  EstadoSincro get estado {
    if (!activa) return EstadoSincro.apagada;
    if (pares.isEmpty) return EstadoSincro.sinConectar;
    if (esServidor) {
      if (errorServidor != null) return EstadoSincro.esperando;
      // (celular en el fondo: Android lo hace dormir de a ratos; hasta 30 min sin llamar sigue «al día»)
      return _enEspera.isNotEmpty || DateTime.now().millisecondsSinceEpoch - ultimoContacto < (celularEnFondo ? 30 : 3) * 60000 ? EstadoSincro.alDia : EstadoSincro.esperando;
    }
    if (problema != null) return EstadoSincro.esperando;
    return ultimoContacto > 0 ? EstadoSincro.alDia : EstadoSincro.esperando;
  }

  /// El otro aparato (el celular de la PC, o la PC del celular).
  ParSincro? get otro => pares.isEmpty ? null : pares.last;

  // ── Configuración (sincronizacion.json) ──

  void cargarConfig() {
    final c = _almacen?.leerSincro() ?? {};
    activa = c['activa'] == true;
    miId = c['id'] is String ? c['id'] as String : _azar(12);
    miNombre = c['nombre'] is String ? c['nombre'] as String : _nombreAparato();
    pares
      ..clear()
      ..addAll((c['pares'] is List ? c['pares'] as List : const []).map(ParSincro.deMapa).whereType<ParSincro>());
    ultimo = ResumenSincro.deMapa(c['ultimo']);
    ultimoContacto = (c['ultimoContacto'] as num? ?? 0).toInt();
    if (c['id'] is! String) _guardarConfig();
  }

  void _guardarConfig() {
    try {
      _almacen?.escribirSincro({
        'version': 1, 'activa': activa, 'id': miId, 'nombre': miNombre,
        'pares': [for (final p in pares) p.aMapa()],
        if (ultimo != null) 'ultimo': ultimo!.aMapa(),
        'ultimoContacto': ultimoContacto,
      });
    } catch (_) {}
  }

  static String _nombreAparato() {
    if (Platform.isAndroid) return 'Celular';
    try {
      final n = Platform.localHostname.trim();
      if (n.isNotEmpty) return n;
    } catch (_) {}
    return 'PC';
  }

  Future<void> iniciar() async {
    cargarConfig();
    reg.addListener(_cambioDeDatos);
    if (activa) await _arrancar();
    notifyListeners();
  }

  Future<void> activar(bool v) async {
    activa = v;
    _guardarConfig();
    if (v) {
      await _arrancar();
    } else {
      await _parar();
    }
    notifyListeners();
  }

  Future<void> _arrancar() async {
    if (esServidor) {
      await _abrirServidor();
    } else if (pares.isNotEmpty) {
      _cambiosEnviados = -1;
      unawaited(sincronizar(auto: true));
      _escuchar();
    }
  }

  Future<void> _parar() async {
    _vueltaEscucha++;
    _envio?.cancel();
    _despertar();
    await _http?.close(force: true);
    _http = null;
    _udp?.close();
    _udp = null;
    codigo = null;
  }

  @override
  void dispose() {
    reg.removeListener(_cambioDeDatos);
    _parar();
    super.dispose();
  }

  void _setResumen(String con, bool ok, String texto) {
    ultimo = ResumenSincro(hora: DateTime.now().millisecondsSinceEpoch, con: con, ok: ok, texto: texto);
    _guardarConfig();
  }

  /// Olvida la clave de ese aparato. NO borra ningún dato: cada uno se queda con todo lo suyo.
  void olvidar(ParSincro p) {
    pares.remove(p);
    if (pares.isEmpty) _vueltaEscucha++;
    _guardarConfig();
    notifyListeners();
  }

  /// Direcciones de este aparato en la red de la casa.
  static Future<List<String>> misDirecciones() async {
    try {
      final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4);
      final ips = [for (final i in ifs) for (final a in i.addresses) if (!a.isLoopback && !a.isLinkLocal) a.address];
      // primero las típicas de una casa (192.168.x.x), al final las de máquinas virtuales
      ips.sort((a, b) => (a.startsWith('192.168.') ? 0 : 1).compareTo(b.startsWith('192.168.') ? 0 : 1));
      return ips;
    } catch (_) {
      return [];
    }
  }

  /// Cada cambio en los datos: en la PC despierta a la «llamada en espera» del celular; en el
  /// celular, programa el envío a la PC.
  void _cambioDeDatos() {
    if (!activa || pares.isEmpty) return;
    if (esServidor) {
      _despertar();
    } else if (reg.numeroCambios != _cambiosEnviados) {
      _envio?.cancel();
      _envio = Timer(_demoraEnvio, () => unawaited(sincronizar(auto: true)));
    }
  }

  // =================================================================================
  //  PC: SERVIDOR
  // =================================================================================

  bool get servidorAndando => _http != null;

  Future<void> _abrirServidor() async {
    if (_http != null) return;
    errorServidor = null;
    try {
      _http = await HttpServer.bind(InternetAddress.anyIPv4, puertoSincro, shared: false);
      _http!.listen(_atender, onError: (_) {});
    } catch (e) {
      errorServidor = 'No se pudo abrir la sincronización en esta PC. Probá cerrar Serie JB y volver a abrirla.';
      _http = null;
    }
    try {
      _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, puertoBuscar);
      _udp!.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final dg = _udp?.receive();
        if (dg == null || !esDeLaCasa(dg.address) || utf8.decode(dg.data, allowMalformed: true) != _grito) return;
        final r = utf8.encode(jsonEncode(_hola()));
        _udp?.send(r, dg.address, dg.port);
      });
    } catch (_) {
      // Sin la respuesta al «grito» igual se puede conectar con la dirección del QR.
    }
    notifyListeners();
  }

  Map<String, dynamic> _hola() => {'app': _app, 'protocolo': protocoloSincro, 'version': versionApp, 'id': miId, 'nombre': miNombre, 'puerto': puertoSincro};

  /// Serie JB (lib/serie/sincro_serie.dart): pone el código ÚNICO de la pantalla general (el
  /// mismo en las tres secciones) y arranca de cero la cuenta de intentos equivocados.
  void ponerCodigo(String c, DateTime vence) {
    codigo = c;
    codigoVence = vence;
    _intentosMal = 0;
  }

  /// ¿Se equivocaron 5 veces con el código? (entonces Serie JB arma uno nuevo: el anterior no
  /// se vuelve a poner, así no se puede seguir probando números)
  bool get demasiadosIntentos => _intentosMal >= 5;

  /// El código vigente para emparejar (si no hay o está por vencer, uno nuevo). Dura 10
  /// minutos y sirve una sola vez.
  String asegurarCodigo() {
    final v = codigoVence;
    if (codigo != null && v != null && DateTime.now().isBefore(v.subtract(const Duration(seconds: 30)))) return codigo!;
    codigo = (Random.secure().nextInt(900000) + 100000).toString();
    codigoVence = DateTime.now().add(const Duration(minutes: _minutosCodigo));
    _intentosMal = 0;
    return codigo!;
  }

  /// Lo que lleva el QR: el link que abre la app del celular y se conecta solo.
  String linkConexion(List<String> ips) => Uri(scheme: esquemaLink, host: 'conectar', queryParameters: {
        'c': asegurarCodigo(),
        'id': miId,
        'n': miNombre,
        'ip': ips.join(','),
        'p': '$protocoloSincro',
      }).toString();

  void _despertar() {
    for (final c in _enEspera) {
      if (!c.isCompleted) c.complete();
    }
    _enEspera.clear();
  }

  String _huellaActual() => huellaEstado(reg.estadoSincro());

  Future<void> _atender(HttpRequest q) async {
    final res = q.response;
    Future<void> responder(int estado, Object cuerpo) async {
      res.statusCode = estado;
      res.headers.contentType = ContentType.json;
      res.add(utf8.encode(jsonEncode(cuerpo)));
      await res.close();
    }

    try {
      // (solo la red de la casa: a cualquier otra dirección no se le contesta nada)
      if (!esDeLaCasa(q.connectionInfo?.remoteAddress)) {
        res.statusCode = 403;
        await res.close();
        return;
      }
      final ruta = q.uri.path;
      final abierta = ruta == '/hola' || ruta == '/emparejar';
      // Un aparato que no está conectado solo puede saludar o emparejarse (pedidos chiquitos):
      // si no es uno de los conectados, se lo rechaza ANTES de leer lo que manda.
      if (!abierta && !pares.any((p) => p.id == q.headers.value('x-aparato'))) {
        return await responder(401, {'error': 'Este aparato no está conectado con esta PC. Volvé a conectarlos.'});
      }
      final cuerpo = await _leerCuerpo(q, abierta ? 64 * 1024 : 50 * 1024 * 1024);
      if (q.method == 'GET' && ruta == '/hola') return await responder(200, _hola());
      if (q.method == 'POST' && ruta == '/emparejar') return await responder(200, _emparejar(cuerpo));

      final par = _autenticar(q, cuerpo);
      if (par == null) return await responder(401, {'error': 'Este aparato no está conectado con esta PC. Volvé a conectarlos.'});
      final pedido = cuerpo.isEmpty ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(utf8.decode(cuerpo)) as Map);
      final suyo = (pedido['protocolo'] as num?)?.toInt() ?? protocoloSincro;
      if (suyo != protocoloSincro) return await responder(409, {'error': _textoVersiones(suyo, '${pedido['version'] ?? '?'}')});
      // (nombre del otro aparato: con tope, es solo para mostrar)
      if (pedido['nombre'] is String) par.nombre = _nombreCorto(pedido['nombre'] as String);
      // (el celular avisa si está en el fondo: dormido en el bolsillo puede tardar en volver a
      //  llamar —Android lo hace esperar—, y no por eso está desconectado)
      if (ruta == '/esperar') celularEnFondo = pedido['fondo'] == true;
      par.ip = q.connectionInfo?.remoteAddress.address;
      final antes = estado;
      ultimoContacto = DateTime.now().millisecondsSinceEpoch;
      if (estado != antes) notifyListeners();

      if (q.method == 'POST' && ruta == '/esperar') {
        // «Llamada en espera»: se contesta apenas cambie algo de este lado (o a los 25 s).
        final suya = '${pedido['huella'] ?? ''}';
        final hasta = DateTime.now().add(_esperaMax);
        var h = _huellaActual();
        while (h == suya && activa && DateTime.now().isBefore(hasta)) {
          final c = Completer<void>();
          _enEspera.add(c);
          await c.future.timeout(hasta.difference(DateTime.now()), onTimeout: () {});
          _enEspera.remove(c);
          h = _huellaActual();
        }
        return await responder(200, {'cambio': h != suya, 'huella': h});
      }
      // (si al abrir la app el archivo de datos estaba trabado, la app no tiene tus presupuestos
      // en memoria: no se sincroniza nada hasta volver a abrirla)
      if (reg.trabado != null && (ruta == '/estado' || ruta == '/aplicar')) return await responder(503, {'error': 'La PC no pudo abrir sus presupuestos. Cerrá y volvé a abrir la app en la PC.'});
      if (q.method == 'GET' && ruta == '/estado') {
        await reg.guardarAhora();
        final est = reg.estadoSincro();
        return await responder(200, {'protocolo': protocoloSincro, 'version': versionApp, 'estado': est, 'huella': huellaEstado(est), 'ultimaSincro': par.ultimaSincro});
      }
      if (q.method == 'POST' && ruta == '/aplicar') {
        final actual = reg.estadoSincro();
        if (pedido['huella'] != huellaEstado(actual)) return await responder(409, {'reintentar': true});
        final est = Map<String, dynamic>.from(pedido['estado'] as Map);
        final cambios = CambiosLado.deMapa(pedido['cambiosAca'] is Map ? pedido['cambiosAca'] as Map : const {});
        if (cambios.hayAlgo || pedido['aplicar'] == true) {
          await reg.guardarAhora();
          _almacen?.copiaAntesDeSincronizar();
          reg.aplicarEstadoSincro(est);
          await reg.guardarAhora();
        }
        par.ultimaSincro = (pedido['ahora'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
        if (cambios.hayAlgo) {
          final texto = 'Llegó del ${par.nombre}: ${cambios.texto()}.';
          _setResumen(par.nombre, true, texto);
          aviso = texto;
          numeroAviso++;
        } else {
          _guardarConfig();
        }
        notifyListeners();
        return await responder(200, {'ok': true, 'huella': _huellaActual()});
      }
      return await responder(404, {'error': 'No existe.'});
    } catch (e) {
      try {
        await responder(500, {'error': 'La PC no pudo completar el pedido.'});
      } catch (_) {}
    }
  }

  static Future<List<int>> _leerCuerpo(HttpRequest q, int maximo) async {
    final b = BytesBuilder(copy: false);
    await for (final parte in q) {
      b.add(parte);
      if (b.length > maximo) throw _Falla('Demasiado grande.');
    }
    return b.takeBytes();
  }

  Map<String, dynamic> _emparejar(List<int> cuerpo) {
    final p = jsonDecode(utf8.decode(cuerpo)) as Map;
    final vence = codigoVence;
    if (codigo == null || vence == null || DateTime.now().isAfter(vence)) {
      codigo = null;
      return {'error': 'Ese código ya venció. Abrí de nuevo «Sincronizar con el celular» en la PC y escaneá el QR nuevo.'};
    }
    if ('${p['codigo']}'.trim() != codigo) {
      if (++_intentosMal >= 5) codigo = null;
      notifyListeners();
      return {'error': _intentosMal >= 5 ? 'Demasiados intentos. Abrí de nuevo la ventana en la PC para ver un código nuevo.' : 'El código no coincide con el de la PC.'};
    }
    final suyo = (p['protocolo'] as num?)?.toInt() ?? 0;
    if (suyo != protocoloSincro) return {'error': _textoVersiones(suyo, '${p['version'] ?? '?'}')};
    final id = '${p['id']}';
    // (el id del aparato viaja en cada pedido: largo razonable y sin caracteres raros)
    if (!RegExp(r'^[\w.\-]{1,80}$').hasMatch(id)) return {'error': 'El celular mandó datos inválidos. Actualizá las dos apps y probá de nuevo.'};
    final secreto = _azar(32);
    pares.removeWhere((x) => x.id == id);
    pares.add(ParSincro(id: id, nombre: _nombreCorto('${p['nombre'] ?? 'Celular'}'), secreto: secreto));
    codigo = null; // sirve una sola vez
    ultimoContacto = DateTime.now().millisecondsSinceEpoch;
    _guardarConfig();
    aviso = 'Se conectó «${p['nombre'] ?? 'Celular'}». Desde ahora se sincronizan solos.';
    numeroAviso++;
    notifyListeners();
    return {'ok': true, 'secreto': secreto, 'id': miId, 'nombre': miNombre};
  }

  static String _nombreCorto(String n) {
    final t = n.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ').trim();
    return t.isEmpty ? 'Celular' : (t.length > 40 ? t.substring(0, 40) : t);
  }

  ParSincro? _autenticar(HttpRequest q, List<int> cuerpo) {
    final id = q.headers.value('x-aparato'), hora = q.headers.value('x-hora'), firma = q.headers.value('x-firma');
    if (id == null || hora == null || firma == null) return null;
    ParSincro? par;
    for (final p in pares) {
      if (p.id == id) par = p;
    }
    if (par == null) return null;
    final t = int.tryParse(hora);
    if (t == null || DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(t)).abs() > _toleranciaHora) return null;
    return _iguales(_firma(par.secreto, q.method, q.uri.path, hora, cuerpo), firma) ? par : null;
  }

  static String _textoVersiones(int suyo, String suVersion) => suyo < protocoloSincro
      ? 'El otro aparato tiene una versión vieja ($suVersion). Actualizalo para sincronizar; mientras tanto no se tocó nada.'
      : 'Este aparato tiene una versión vieja ($versionApp). Actualizalo para sincronizar; mientras tanto no se tocó nada.';

  // =================================================================================
  //  CELULAR: CLIENTE
  // =================================================================================

  /// La app del celular pasó al frente (true) o al fondo (false).
  void primerPlano(bool si) {
    if (_enPrimerPlano == si) return;
    _enPrimerPlano = si;
    if (esServidor || !activa || pares.isEmpty) return;
    if (si) {
      unawaited(sincronizar(auto: true));
      _escuchar();
    } else {
      // (con «seguir en el fondo», la llamada en espera NO se corta: la PC lo sigue viendo)
      if (!seguirEnFondo) {
        _vueltaEscucha++; // corta la llamada en espera
        _envio?.cancel();
      }
      // último envío antes de quedar quieta (si quedó algo sin mandar)
      if (reg.numeroCambios != _cambiosEnviados) unawaited(sincronizar(auto: true));
    }
  }

  /// Prende o apaga [seguirEnFondo]. Si la app ya está en el fondo, abre o corta la llamada en espera.
  void ponerSeguirEnFondo(bool v) {
    if (seguirEnFondo == v) return;
    seguirEnFondo = v;
    if (esServidor || !activa || pares.isEmpty || _enPrimerPlano) return;
    if (v) {
      _escuchar();
    } else {
      _vueltaEscucha++;
    }
  }

  /// La «llamada en espera»: mientras la app está abierta, queda esperando que la PC avise
  /// que cambió algo; ahí sincroniza. Si no encuentra la PC, reintenta cada 10 segundos.
  void _escuchar() {
    final vuelta = ++_vueltaEscucha;
    bool sigue() => vuelta == _vueltaEscucha && activa && _escuchando && pares.isNotEmpty && !esServidor;
    Future<void>(() async {
      while (sigue()) {
        final par = pares.first;
        final ip = par.ip;
        if (problema != null) {
          // no encuentra la PC (o hay algo para confirmar): reintenta cada 10 segundos
          await Future<void>.delayed(Duration(seconds: _enPrimerPlano ? 10 : 45)); // (en el fondo, más espaciado: batería)
          if (sigue() && !ocupado) await sincronizar(auto: true);
          continue;
        }
        if (ip == null || _huellaPc == null) {
          // todavía no hubo una sincronización completa: hacerla (o esperar la que está en curso)
          if (ocupado) {
            await Future<void>.delayed(const Duration(milliseconds: 300));
          } else {
            await sincronizar(auto: true);
          }
          continue;
        }
        try {
          final r = await _pedir(ip, 'POST', '/esperar', par: par, cuerpo: {'protocolo': protocoloSincro, 'version': versionApp, 'nombre': miNombre, 'huella': _huellaPc, 'fondo': !_enPrimerPlano}, espera: const Duration(seconds: 40));
          if (!sigue()) break;
          if (r['cambio'] == true) await sincronizar(auto: true);
        } catch (_) {
          if (!sigue()) break;
          _huellaPc = null; // al volver: sincronización completa (que además vuelve a buscar la PC)
          await Future<void>.delayed(Duration(seconds: _enPrimerPlano ? 3 : 15));
        }
      }
    });
  }

  /// Grita en la red y junta las PCs que contestan (tarda ~2 segundos).
  Future<List<PcEncontrada>> buscar({Duration espera = const Duration(seconds: 2)}) async {
    final out = <String, PcEncontrada>{};
    RawDatagramSocket? s;
    try {
      s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      s.broadcastEnabled = true;
      final sock = s;
      sock.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final dg = sock.receive();
        if (dg == null) return;
        try {
          final m = jsonDecode(utf8.decode(dg.data)) as Map;
          if (m['app'] != _app) return;
          out[dg.address.address] = PcEncontrada(dg.address.address, '${m['id']}', '${m['nombre']}', (m['protocolo'] as num?)?.toInt() ?? 0, '${m['version']}');
        } catch (_) {}
      });
      final destinos = <String>{'255.255.255.255'};
      for (final ip in await misDirecciones()) {
        final p = ip.split('.');
        if (p.length == 4) destinos.add('${p[0]}.${p[1]}.${p[2]}.255');
      }
      for (var vuelta = 0; vuelta < 2; vuelta++) {
        for (final d in destinos) {
          try {
            sock.send(utf8.encode(_grito), InternetAddress(d), puertoBuscar);
          } catch (_) {}
        }
        await Future<void>.delayed(Duration(milliseconds: espera.inMilliseconds ~/ 2));
      }
    } catch (_) {
    } finally {
      s?.close();
    }
    return out.values.toList();
  }

  /// Saluda a una dirección. null si no hay un Presupuestos JB ahí.
  Future<PcEncontrada?> saludar(String ip) async {
    try {
      final m = await _pedir(ip.trim(), 'GET', '/hola', espera: const Duration(seconds: 4));
      if (m['app'] != _app) return null;
      return PcEncontrada(ip.trim(), '${m['id']}', '${m['nombre']}', (m['protocolo'] as num?)?.toInt() ?? 0, '${m['version']}');
    } catch (_) {
      return null;
    }
  }

  /// Lee el link del QR (seriejbpresupuestos://conectar?...). null si no es un link de conexión.
  static ({String codigo, String id, String nombre, List<String> ips, int protocolo})? leerLink(Uri u) {
    if (u.scheme != esquemaLink || u.host != 'conectar') return null;
    final q = u.queryParameters;
    final c = q['c'] ?? '';
    if (!RegExp(r'^\d{6}$').hasMatch(c)) return null;
    return (codigo: c, id: q['id'] ?? '', nombre: q['n'] ?? 'PC', ips: (q['ip'] ?? '').split(',').where((x) => x.trim().isNotEmpty).toList(), protocolo: int.tryParse(q['p'] ?? '') ?? 0);
  }

  /// Conecta con la PC del QR. null si salió bien; si no, el mensaje.
  Future<String?> conectarConLink(Uri u) async {
    final l = leerLink(u);
    if (l == null) return 'Ese QR no es de Presupuestos JB.';
    if (l.protocolo != protocoloSincro) {
      return l.protocolo < protocoloSincro ? 'La PC tiene una versión vieja. Actualizá la app de la PC primero.' : 'Este celular tiene una versión vieja ($versionApp). Actualizá la app del celular primero.';
    }
    haciendo = 'Buscando la PC…';
    notifyListeners();
    PcEncontrada? pc;
    try {
      for (final ip in l.ips) {
        final h = await saludar(ip);
        if (h != null && h.id == l.id) {
          pc = h;
          break;
        }
      }
      if (pc == null) {
        for (final x in await buscar()) {
          if (x.id == l.id) pc = x;
        }
      }
    } finally {
      haciendo = null;
      notifyListeners();
    }
    if (pc == null) return 'No encuentro la PC «${l.nombre}». ¿El celular está en el mismo Wi-Fi que la PC?';
    return emparejar(pc, l.codigo);
  }

  /// Empareja con la PC usando su código. null si salió bien; si no, el mensaje.
  Future<String?> emparejar(PcEncontrada pc, String codigoEscrito) async {
    try {
      final m = await _pedir(pc.ip, 'POST', '/emparejar', cuerpo: {'codigo': codigoEscrito.trim(), 'id': miId, 'nombre': miNombre, 'protocolo': protocoloSincro, 'version': versionApp});
      if (m['ok'] != true) return '${m['error'] ?? 'No se pudo conectar.'}';
      pares
        ..clear() // el celular se conecta con UNA PC
        ..add(ParSincro(id: '${m['id']}', nombre: '${m['nombre']}', secreto: '${m['secreto']}', ip: pc.ip));
      activa = true;
      problema = null;
      _guardarConfig();
      notifyListeners();
      _cambiosEnviados = -1;
      unawaited(sincronizar(auto: true));
      _escuchar();
      return null;
    } on _Falla catch (f) {
      return f.mensaje;
    } catch (_) {
      return 'No se pudo hablar con la PC.';
    }
  }

  /// Sincroniza con la PC emparejada. Si se borraría mucho de golpe, pregunta con [confirmar]
  /// (o [preguntar]); sin ninguno no lo hace y queda esperando. Devuelve el mensaje.
  Future<String?> sincronizar({bool auto = false, Future<bool> Function(ResultadoFusion r)? confirmar}) async {
    if (esServidor || !activa || pares.isEmpty) return null;
    if (reg.trabado != null) return 'No se pudieron abrir tus presupuestos: cerrá y volvé a abrir la app.';
    if (ocupado) {
      _pendiente = true; // al terminar la que está en curso, se hace otra
      return null;
    }
    final par = pares.first;
    String? mensaje;
    try {
      haciendo = 'Sincronizando…';
      notifyListeners();
      final ip = await _ubicar(par);
      if (ip == null) throw _Falla('No encuentro la PC «${par.nombre}». Tiene que estar prendida, con Serie JB abierta y en el mismo Wi-Fi.');
      for (var intento = 0; ; intento++) {
        final r = await _unaVuelta(par, ip, confirmar: confirmar ?? preguntar, insistir: confirmar != null);
        if (r != '¡reintentar!') {
          mensaje = r;
          break;
        }
        if (intento >= 2) throw _Falla('La PC estaba cambiando cosas. Se reintenta solo en un momento.');
      }
      problema = null;
      ultimoContacto = DateTime.now().millisecondsSinceEpoch;
      _guardarConfig();
    } on _Falla catch (f) {
      mensaje = f.mensaje;
      problema = f.mensaje;
      _huellaPc = null;
    } catch (_) {
      mensaje = 'Se cortó la comunicación con la PC. No se cambió nada a medias: se reintenta solo.';
      problema = mensaje;
      _huellaPc = null;
    } finally {
      haciendo = null;
      notifyListeners();
    }
    if (_pendiente) {
      _pendiente = false;
      unawaited(Future<void>.delayed(const Duration(milliseconds: 200), () => sincronizar(auto: true)));
    }
    return mensaje;
  }

  /// [insistir]: la pidió el usuario («Sincronizar ahora»): se vuelve a preguntar aunque antes
  /// haya cancelado ese mismo borrado.
  Future<String> _unaVuelta(ParSincro par, String ip, {Future<bool> Function(ResultadoFusion r)? confirmar, bool insistir = false}) async {
    final resp = await _pedir(ip, 'GET', '/estado', par: par, cuerpo: {'protocolo': protocoloSincro, 'version': versionApp, 'nombre': miNombre});
    if (resp['error'] != null) throw _Falla('${resp['error']}');
    final remoto = Map<String, dynamic>.from(resp['estado'] as Map);
    await reg.guardarAhora();
    final antes = reg.numeroCambios;
    final ahora = DateTime.now().millisecondsSinceEpoch;
    final local = reg.estadoSincro();
    final r = fusionar(local, remoto, ultimaSincro: par.ultimaSincro, ahora: ahora);
    final conflictos = r.conflictos.isNotEmpty;
    final cambiaAca = r.enA.hayAlgo || conflictos || cambiaLoDemas(local, r.estado);
    final cambiaAlla = r.enB.hayAlgo || conflictos || cambiaLoDemas(remoto, r.estado);

    if (!cambiaAca && !cambiaAlla) {
      par.ultimaSincro = ahora;
      par.ip = ip;
      _huellaPc = '${resp['huella']}';
      _cambiosEnviados = antes;
      return 'Todo al día.';
    }
    final borraAca = r.enA.movBorrados + r.enA.otrosBorrados, borraAlla = r.enB.movBorrados + r.enB.otrosBorrados;
    if (borraAca > borradosSinPreguntar || borraAlla > borradosSinPreguntar) {
      final caso = '${huellaEstado(local)}|${resp['huella']}';
      const cancelada = 'Cancelaste una sincronización que borraba mucho: no se cambió nada. Se vuelve a preguntar cuando cambie algo.';
      if (caso == _rechazado && !insistir) throw _Falla(cancelada);
      if (confirmar == null) throw _Falla('Hay ${max(borraAca, borraAlla)} cosas para borrar de golpe: abrí la app para confirmarlo.');
      if (!await confirmar(r)) {
        _rechazado = caso;
        throw _Falla(cancelada);
      }
    }
    if (reg.numeroCambios != antes) return '¡reintentar!';
    final ok = await _pedir(ip, 'POST', '/aplicar', par: par, cuerpo: {
      'protocolo': protocoloSincro, 'version': versionApp, 'nombre': miNombre,
      'estado': r.estado, 'huella': resp['huella'], 'ahora': ahora,
      'cambiosAca': r.enB.aMapa(), 'aplicar': cambiaAlla,
    });
    if (ok['reintentar'] == true) return '¡reintentar!';
    if (ok['ok'] != true) throw _Falla('${ok['error'] ?? 'La PC no aceptó los cambios. No se cambió nada.'}');
    _huellaPc = '${ok['huella']}';
    if (cambiaAca) {
      // Se editó algo en el celular justo ahora: no se pisa; la próxima vuelta lo junta.
      if (reg.numeroCambios != antes) return '¡reintentar!';
      _almacen?.copiaAntesDeSincronizar();
      reg.aplicarEstadoSincro(r.estado);
      await reg.guardarAhora();
    }
    _cambiosEnviados = reg.numeroCambios;
    par.ultimaSincro = ahora;
    par.ip = ip;
    final partes = [
      if (r.enA.hayAlgo) 'llegó de la PC: ${r.enA.texto()}',
      if (r.enB.hayAlgo) 'se mandó a la PC: ${r.enB.texto()}',
      if (conflictos) '${r.conflictos.length == 1 ? 'un presupuesto cambiado en los dos quedó' : '${r.conflictos.length} cosas cambiadas en los dos quedaron'} con la versión más nueva (la otra quedó en el historial)',
    ];
    if (partes.isEmpty) return 'Todo al día.';
    final texto = '${partes.join('; ')}.';
    _setResumen(par.nombre, true, texto[0].toUpperCase() + texto.substring(1));
    if (r.enA.hayAlgo) {
      aviso = ultimo!.texto;
      numeroAviso++;
    }
    return ultimo!.texto;
  }

  /// La dirección de la PC: primero la conocida; si no contesta, la busca en la red.
  Future<String?> _ubicar(ParSincro par) async {
    if (par.ip != null) {
      final h = await saludar(par.ip!);
      if (h != null && h.id == par.id) return par.ip;
    }
    for (final pc in await buscar()) {
      if (pc.id == par.id) return pc.ip;
    }
    return null;
  }

  Future<Map<String, dynamic>> _pedir(String ip, String metodo, String ruta, {ParSincro? par, Map<String, dynamic>? cuerpo, Duration espera = const Duration(seconds: 60)}) async {
    final cli = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final q = await cli.openUrl(metodo, Uri(scheme: 'http', host: ip, port: puertoSincro, path: ruta)).timeout(const Duration(seconds: 6));
      final bytes = cuerpo == null ? <int>[] : utf8.encode(jsonEncode(cuerpo));
      if (par != null) {
        final hora = DateTime.now().millisecondsSinceEpoch.toString();
        q.headers
          ..set('x-aparato', miId)
          ..set('x-hora', hora)
          ..set('x-firma', _firma(par.secreto, metodo, ruta, hora, bytes));
      }
      if (bytes.isNotEmpty) {
        q.headers.contentType = ContentType.json;
        q.contentLength = bytes.length;
        q.add(bytes);
      }
      final res = await q.close().timeout(espera);
      final txt = await res.transform(utf8.decoder).join().timeout(espera);
      if (res.statusCode == 401) throw _Falla('La PC no reconoce este celular. Volvé a conectarlos con el QR.');
      final m = txt.isEmpty ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(txt) as Map);
      if (res.statusCode == 409 && m['error'] != null) throw _Falla('${m['error']}');
      return m;
    } finally {
      cli.close(force: true);
    }
  }
}
