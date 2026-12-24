// =====================================================================================
//  SINCRONIZACIÓN DE SERIE JB — UNA SOLA, PARA TODAS LAS SECCIONES (Trabajo, Gastos,
//  Presupuestos y, desde dic 2026, el Calendario)
// =====================================================================================
//  Serie JB es UNA app: la PC y el celular se conectan UNA vez y se sincronizan las tres
//  secciones juntas. Por eso la sincronización está en la pantalla general y ya no en el menú ☰
//  de cada sección (cada panel la esconde cuando corre dentro de Serie JB: `serie != null`).
//
//  Por dentro siguen funcionando los TRES sincronizadores de siempre (lib/<sección>/datos/red.dart,
//  cada uno con sus puertos, su clave y su manera probada de juntar los datos). Esto los maneja
//  juntos:
//    · ACTIVAR / APAGAR: los tres a la vez.
//    · CONECTAR (PC): un SOLO código de 6 números para los tres (se les pone el mismo código a los
//      tres sincronizadores) y un SOLO QR: «seriejbtrabajo://serie?c=…&ip=…&t=…&g=…&p=…»
//      (t, g, p: el id de la PC en cada sección; el esquema es el que ya abre la app en Android).
//    · CONECTAR (celular): escaneando ese QR (con la cámara de la app o la del celular: el link
//      llega a lib/serie/marco.dart → [SincroSerie.conectarConLink]) o buscando la PC en el Wi-Fi
//      y escribiendo el código una vez: se empareja sección por sección con ese mismo código.
//    · SINCRONIZAR AHORA (celular): las tres, una después de otra. Si alguna borraría mucho de
//      golpe, pregunta con la ventana de siempre de ESA sección.
//    · DESCONECTAR: olvida las claves de las tres (no borra ningún dato).
//  Lo de cada sección (versiones reemplazadas, detalle) sigue en su ventana de siempre, que se
//  abre desde «Más opciones» de esta.
// =====================================================================================

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart' show openFile, XTypeGroup;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../calendario/datos/agenda.dart' show Agenda;
import '../calendario/datos/sistema.dart' as cs;
import '../gastos/datos/red.dart' as rg;
import '../gastos/ui/sincro_ui.dart' as ug;
import '../presupuestos/datos/red.dart' as rp;
import '../presupuestos/ui/sincro_ui.dart' as up;
import '../calendario/datos/red.dart' as rc;
import '../calendario/ui/sincro_ui.dart' as uc;
import '../trabajo/datos/red.dart' as rt;
import '../trabajo/ui/sincro_ui.dart' as ut;
import 'inicio_serie.dart' show PalSerie;

/// Estado de las tres juntas (el «peor» de los tres manda).
enum EstadoSerie { apagada, sinConectar, esperando, alDia }

/// Esquema del QR único («seriejb://conectar?…»; AndroidManifest abre la app con él).
const esquemaSerie = 'seriejb';

/// ¿Es el link del QR único de Serie JB?
bool esLinkSerie(Uri? u) => u != null && u.scheme == esquemaSerie && u.host == 'conectar';

class SincroSerie extends ChangeNotifier {
  SincroSerie({this.trabajo, this.gastos, this.presupuestos, this.calendario}) {
    for (final s in _todos) {
      s.addListener(notifyListeners);
    }
  }
  final rt.Sincronizador? trabajo;
  final rg.Sincronizador? gastos;
  final rp.Sincronizador? presupuestos;
  /// Calendario JB (entró en dic 2026). Puede faltar (pruebas viejas): entonces no cuenta.
  final rc.Sincronizador? calendario;

  /// Las tres están (en las pruebas y si algo falló al arrancar, puede faltar alguna).
  bool get disponible => trabajo != null && gastos != null && presupuestos != null;
  List<ChangeNotifier> get _todos => [?trabajo, ?gastos, ?presupuestos, ?calendario];

  bool get esServidor => trabajo?.esServidor ?? true;
  /// PC: las tres atienden (sus servidores están abiertos).
  bool get serviciosListos => (trabajo?.servidorAndando ?? false) && (gastos?.servidorAndando ?? false) && (presupuestos?.servidorAndando ?? false) && (calendario?.servidorAndando ?? true);
  // (el Calendario no cuenta: si las otras están prendidas, main.dart lo prende también)
  bool get activa => trabajo?.activa == true && gastos?.activa == true && presupuestos?.activa == true;
  bool get ocupado => trabajo?.ocupado == true || gastos?.ocupado == true || presupuestos?.ocupado == true || calendario?.ocupado == true;
  // (el Calendario entró después, dic 2026: si el celular se había emparejado antes, las otras tres
  //  siguen conectadas y sincronizando; el Calendario se suma al volver a escanear el QR, y la
  //  ventana de sincronización avisa «Calendario: sin conectar» con su botón)
  bool get conectada => (trabajo?.pares.isNotEmpty ?? false) && (gastos?.pares.isNotEmpty ?? false) && (presupuestos?.pares.isNotEmpty ?? false);
  /// El Calendario está emparejado (o no hay Calendario).
  bool get calendarioConectado => calendario?.pares.isNotEmpty ?? true;
  String get nombreOtro => trabajo?.otro?.nombre ?? gastos?.otro?.nombre ?? presupuestos?.otro?.nombre ?? '';
  int get ultimoContacto => [trabajo?.ultimoContacto ?? 0, gastos?.ultimoContacto ?? 0, presupuestos?.ultimoContacto ?? 0, if (calendario != null) calendario!.ultimoContacto].reduce(min);
  String? get problema => trabajo?.problema ?? gastos?.problema ?? presupuestos?.problema ?? calendario?.problema ?? trabajo?.errorServidor ?? gastos?.errorServidor ?? presupuestos?.errorServidor ?? calendario?.errorServidor;

  /// Para «Más opciones»: (nombre, estado, qué pasa si algo anda mal).
  List<(String, EstadoSerie, String?)> get detallePorSeccion => [
        ('Registro de Trabajo', _de(trabajo?.estado.name), trabajo?.errorServidor ?? trabajo?.problema),
        ('Registro de Gastos', _de(gastos?.estado.name), gastos?.errorServidor ?? gastos?.problema),
        ('Presupuestos', _de(presupuestos?.estado.name), presupuestos?.errorServidor ?? presupuestos?.problema),
        if (calendario != null) ('Calendario JB', _de(calendario?.estado.name), calendario?.errorServidor ?? calendario?.problema),
      ];

  /// Una línea por sección: (nombre, estado).
  List<(String, EstadoSerie)> get porSeccion => [
        ('Registro de Trabajo', _de(trabajo?.estado.name)),
        ('Registro de Gastos', _de(gastos?.estado.name)),
        ('Presupuestos', _de(presupuestos?.estado.name)),
        if (calendario != null) ('Calendario JB', _de(calendario?.estado.name)),
      ];

  static EstadoSerie _de(String? n) => switch (n) {
        'alDia' => EstadoSerie.alDia,
        'esperando' => EstadoSerie.esperando,
        'sinConectar' => EstadoSerie.sinConectar,
        _ => EstadoSerie.apagada,
      };

  EstadoSerie get estado {
    final es = porSeccion.map((e) => e.$2).toList();
    if (es.any((e) => e == EstadoSerie.apagada)) return EstadoSerie.apagada;
    if (es.any((e) => e == EstadoSerie.sinConectar)) return EstadoSerie.sinConectar;
    if (es.any((e) => e == EstadoSerie.esperando)) return EstadoSerie.esperando;
    return EstadoSerie.alDia;
  }

  /// CELULAR: seguir conectado con la PC con la app en el fondo (las cuatro secciones). Lo prende el
  /// marco cuando «Siempre activa» mantiene viva la app (lib/serie/segundo_plano.dart).
  void seguirEnFondo(bool v) {
    trabajo?.ponerSeguirEnFondo(v);
    gastos?.ponerSeguirEnFondo(v);
    presupuestos?.ponerSeguirEnFondo(v);
    calendario?.ponerSeguirEnFondo(v);
  }

  /// PC: el celular está conectado pero en el fondo y hace más de 3 minutos que no llama (Android lo
  /// hace dormir de a ratos): se muestra «celular en reposo», no «esperando».
  bool get celularEnReposo =>
      esServidor && estado == EstadoSerie.alDia && (trabajo?.celularEnFondo ?? false) && DateTime.now().millisecondsSinceEpoch - ultimoContacto > 3 * 60000;

  /// CELULAR: lo que hace falta para que siga conectado en el fondo (siempre activa, batería sin
  /// restricciones, inicio automático). Lo completa el marco en Android; null en la PC.
  FondoCelular? fondo;

  Future<void> activar(bool v) async {
    await Future.wait([
      if (trabajo != null) trabajo!.activar(v),
      if (gastos != null) gastos!.activar(v),
      if (presupuestos != null) presupuestos!.activar(v),
      if (calendario != null) calendario!.activar(v),
    ]);
  }

  // ── PC ──

  // EL CÓDIGO ÚNICO (PC). Cada sección, al emparejarse, «gasta» su código (sirve una vez) y avisa
  // a la pantalla; antes eso hacía que la ventana armara un código NUEVO para las tres mientras el
  // celular todavía estaba emparejando las otras dos → se conectaba una sola sección. Ahora el
  // código lo guarda esto: dura 10 minutos y se le vuelve a poner a la sección que lo gastó, para
  // que las tres se conecten con el mismo. (Tope de [_maxReposiciones] por código: así nadie de la
  // red puede probar códigos sin fin; después sale uno nuevo.)
  String? _codigo;
  DateTime? _vence;
  int _reposiciones = 0;
  static const _maxReposiciones = 9;

  /// Un código para las tres (dura 10 minutos).
  String codigoComun({bool nuevo = false}) {
    final ahora = DateTime.now();
    final v = _vence;
    // (5 intentos equivocados en cualquier sección: código nuevo para las tres; ver
    // demasiadosIntentos en red.dart)
    final bloqueado = (trabajo?.demasiadosIntentos ?? false) || (gastos?.demasiadosIntentos ?? false) || (presupuestos?.demasiadosIntentos ?? false) || (calendario?.demasiadosIntentos ?? false);
    if (nuevo || bloqueado || _codigo == null || v == null || ahora.isAfter(v.subtract(const Duration(seconds: 30))) || _reposiciones > _maxReposiciones) {
      _codigo = (Random.secure().nextInt(900000) + 100000).toString();
      _vence = ahora.add(const Duration(minutes: 10));
      _reposiciones = 0;
    }
    final c = _codigo!, vence = _vence!;
    void poner(String? actual, void Function() f) {
      if (actual == c && !bloqueado) return;
      if (actual == null) _reposiciones++;
      f();
    }

    final t = trabajo, g = gastos, p = presupuestos;
    if (t != null) poner(t.codigo, () => t.ponerCodigo(c, vence));
    if (g != null) poner(g.codigo, () => g.ponerCodigo(c, vence));
    if (p != null) poner(p.codigo, () => p.ponerCodigo(c, vence));
    final k = calendario;
    if (k != null) poner(k.codigo, () => k.ponerCodigo(c, vence));
    return c;
  }

  /// El link del QR único.
  String linkComun(List<String> ips) => Uri(scheme: esquemaSerie, host: 'conectar', queryParameters: {
        'c': codigoComun(),
        'n': trabajo?.miNombre ?? 'PC',
        'ip': ips.join(','),
        't': trabajo?.miId ?? '',
        'g': gastos?.miId ?? '',
        'p': presupuestos?.miId ?? '',
        'k': calendario?.miId ?? '',
        'v': '${rt.protocoloSincro}.${rg.protocoloSincro}.${rp.protocoloSincro}.${rc.protocoloSincro}',
      }).toString();

  // ── Celular ──

  /// Busca la PC en el Wi-Fi (con la sección Trabajo: las tres atienden en la misma PC).
  Future<List<rt.PcEncontrada>> buscar() async => await trabajo?.buscar() ?? const [];

  /// Empareja las tres con la PC de [ip] usando el código único. null si salió bien.
  Future<String?> emparejar(String ip, String codigo) async {
    final t = trabajo, g = gastos, p = presupuestos;
    if (t == null || g == null || p == null) return 'La sincronización no está disponible.';
    final pt = await t.saludar(ip), pg = await g.saludar(ip), pp = await p.saludar(ip);
    if (pt == null && pg == null && pp == null) return 'No encuentro Serie JB en esa PC. Tiene que estar abierta (aunque sea junto al reloj), con la sincronización activada, y en el mismo Wi-Fi.';
    final faltan = [if (pt == null) 'Trabajo', if (pg == null) 'Gastos', if (pp == null) 'Presupuestos'];
    if (faltan.isNotEmpty) return 'La PC no contesta en: ${faltan.join(', ')}. En la PC abrí Sincronización (pantalla general) y fijate que diga «Activada»; después probá de nuevo con el mismo código.';
    if (pt!.protocolo != rt.protocoloSincro || pg!.protocolo != rg.protocoloSincro || pp!.protocolo != rp.protocoloSincro) {
      return 'La PC y el celular tienen versiones distintas de Serie JB. Actualizá las dos.';
    }
    // las tres, aunque falle alguna (el mismo código sirve para las tres durante 10 minutos)
    final errores = <String>[];
    final e1 = await t.emparejar(pt, codigo);
    if (e1 != null) errores.add('Trabajo: $e1');
    final e2 = await g.emparejar(pg, codigo);
    if (e2 != null) errores.add('Gastos: $e2');
    final e3 = await p.emparejar(pp, codigo);
    if (e3 != null) errores.add('Presupuestos: $e3');
    // el Calendario (si la PC lo tiene: una PC con una Serie JB anterior no lo atiende)
    String? e4;
    final k = calendario;
    if (k != null) {
      final pk = await k.saludar(ip);
      if (pk == null) {
        e4 = 'La PC no tiene el Calendario: actualizá Serie JB en la PC y conectá de nuevo.';
      } else if (pk.protocolo != rc.protocoloSincro) {
        e4 = 'La PC y el celular tienen versiones distintas de Serie JB. Actualizá las dos.';
      } else {
        e4 = await k.emparejar(pk, codigo);
      }
      if (e4 != null) errores.add('Calendario: $e4');
    }
    if (errores.isEmpty) return null;
    // si fallaron todas con lo mismo, un solo mensaje
    final unico = {e1, e2, e3, e4}.whereType<String>().toSet();
    return unico.length == 1 && errores.length >= 3 ? unico.single : errores.join('\n');
  }

  /// Conecta con la PC del QR único. null si salió bien; si no, el mensaje.
  /// ¿[ip] es de una red local (192.168.x.x, 10.x.x.x, 172.16–31.x.x)? Solo esas se aceptan de un
  /// link (ver conectarConLink).
  static bool ipDeRedLocal(String ip) {
    final p = ip.split('.');
    if (p.length != 4) return false;
    final n = p.map(int.tryParse).toList();
    if (n.any((x) => x == null || x < 0 || x > 255)) return false;
    final a = n[0]!, b = n[1]!;
    return a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
  }

  /// La PC a la que llevaría el link (nombre y dirección), para preguntar antes de conectar.
  static String nombreDeLink(Uri u) => (u.queryParameters['n'] ?? 'PC').trim().isEmpty ? 'PC' : u.queryParameters['n']!.trim();

  Future<String?> conectarConLink(Uri u) async {
    if (!esLinkSerie(u)) return 'Ese QR no es de Serie JB.';
    final q = u.queryParameters;
    final c = q['c'] ?? '';
    if (!RegExp(r'^\d{6}$').hasMatch(c)) return 'Ese QR no es de Serie JB.';
    // SEGURIDAD (dic 2026): solo direcciones de una red de casa (el Wi-Fi). Un link armado con la
    // dirección de una máquina en internet podía emparejar el celular con ella y mandarle los datos.
    final ips = (q['ip'] ?? '').split(',').map((x) => x.trim()).where(ipDeRedLocal).toList();
    final idT = q['t'] ?? '';
    String? ip;
    for (final x in ips) {
      final h = await trabajo?.saludar(x);
      if (h != null && h.id == idT) {
        ip = x;
        break;
      }
    }
    ip ??= (await buscar()).where((x) => x.id == idT).firstOrNull?.ip;
    if (ip == null) {
      for (final x in await _conSerieAbierta()) {
        final h = await trabajo?.saludar(x);
        if (h != null && h.id == idT) {
          ip = x;
          break;
        }
      }
    }
    if (ip == null) return 'No encuentro la PC «${q['n'] ?? 'PC'}». ¿El celular está en el mismo Wi-Fi que la PC?';
    return emparejar(ip, c);
  }

  /// Sincroniza las tres ahora (celular). Devuelve el resumen.
  Future<String> sincronizarTodo(BuildContext context) async {
    final partes = <String>[];
    Future<void> una(String n, Future<String?> f) async {
      final m = await f;
      if (m != null && m.trim().isNotEmpty) partes.add('$n: $m');
    }

    final t = trabajo, g = gastos, p = presupuestos;
    if (t != null) await una('Trabajo', t.sincronizar(confirmar: (r) => ut.confirmarBorradosGrandes(context, r)));
    if (g != null && context.mounted) await una('Gastos', g.sincronizar(confirmar: (r) => ug.confirmarBorradosGrandes(context, r)));
    if (p != null && context.mounted) await una('Presupuestos', p.sincronizar(confirmar: (r) => up.confirmarBorradosGrandes(context, r)));
    final k = calendario;
    if (k != null && context.mounted) await una('Calendario', k.sincronizar(confirmar: (r) => uc.confirmarBorradosGrandes(context, r)));
    return partes.isEmpty ? 'Todo al día.' : partes.join('\n');
  }

  // ── Buscar la PC recorriendo la red (celular) ──
  //  Cada sección encuentra la PC por la dirección que ya conocía o «gritando» en la red (UDP).
  //  Si el router le dio otra dirección a la PC y además no deja pasar el grito, no la encontraría
  //  nunca. Acá se recorre la red de la casa (las 254 direcciones de cada red del celular, de a 64,
  //  probando si el puerto de Serie JB está abierto) y se confirma con «hola» que sea LA PC
  //  emparejada (por su id). Al encontrarla, se anota la dirección en las tres secciones.

  /// Alguna sección no encuentra la PC (celular conectado).
  bool get noEncuentraLaPc => !esServidor && activa && conectada && [trabajo?.problema, gastos?.problema, presupuestos?.problema, calendario?.problema].any((p) => p != null);

  bool _rescatando = false;
  DateTime? _ultimoRescate;

  /// Las direcciones de la red de la casa (las 254 de cada red del celular) que tienen abierto el
  /// puerto de Serie JB (el de la sección Trabajo).
  static Future<List<String>> _conSerieAbierta() async {
    final mias = await rt.Sincronizador.misDirecciones();
    final candidatos = <String>[];
    for (final ip in mias.take(2)) {
      final p = ip.split('.');
      if (p.length != 4) continue;
      for (var i = 1; i < 255; i++) {
        final x = '${p[0]}.${p[1]}.${p[2]}.$i';
        if (x != ip && !candidatos.contains(x)) candidatos.add(x);
      }
    }
    final abiertos = <String>[];
    for (var k = 0; k < candidatos.length; k += 64) {
      await Future.wait(candidatos.skip(k).take(64).map((ip) async {
        try {
          final s = await Socket.connect(ip, rt.puertoSincro, timeout: const Duration(milliseconds: 450));
          s.destroy();
          abiertos.add(ip);
        } catch (_) {}
      }));
    }
    return abiertos;
  }

  /// Busca PCs con Serie JB: primero «gritando» en la red; si nadie contesta (hay routers que no
  /// lo dejan pasar), recorriendo la red. (ip, nombre).
  Future<List<(String, String)>> buscarPcs() async {
    final t = trabajo;
    if (t == null) return const [];
    final porGrito = await t.buscar();
    if (porGrito.isNotEmpty) return [for (final x in porGrito) (x.ip, x.nombre)];
    final out = <(String, String)>[];
    for (final ip in await _conSerieAbierta()) {
      final h = await t.saludar(ip);
      if (h != null) out.add((h.ip, h.nombre));
    }
    return out;
  }

  /// Busca la PC recorriendo la red. true si la encontró (y quedó anotada en las tres).
  Future<bool> rescatar({bool forzar = false}) async {
    final t = trabajo;
    if (t == null || esServidor || !conectada || _rescatando) return false;
    final u = _ultimoRescate;
    if (!forzar && u != null && DateTime.now().difference(u) < const Duration(minutes: 2)) return false;
    _rescatando = true;
    _ultimoRescate = DateTime.now();
    try {
      final id = t.pares.first.id;
      final abiertos = await _conSerieAbierta();
      for (final ip in abiertos) {
        final h = await t.saludar(ip);
        if (h != null && h.id == id) {
          for (final par in t.pares) {
            par.ip = ip;
          }
          for (final par in [...?gastos?.pares]) {
            par.ip = ip;
          }
          for (final par in [...?presupuestos?.pares]) {
            par.ip = ip;
          }
          for (final par in [...?calendario?.pares]) {
            par.ip = ip;
          }
          return true;
        }
      }
      return false;
    } catch (_) {
      return false;
    } finally {
      _rescatando = false;
    }
  }

  /// Desconecta las tres (no borra ningún dato).
  void desconectar() {
    for (final p in [...?trabajo?.pares]) {
      trabajo!.olvidar(p);
    }
    for (final p in [...?gastos?.pares]) {
      gastos!.olvidar(p);
    }
    for (final p in [...?presupuestos?.pares]) {
      presupuestos!.olvidar(p);
    }
    for (final p in [...?calendario?.pares]) {
      calendario!.olvidar(p);
    }
  }

  @override
  void dispose() {
    for (final s in _todos) {
      s.removeListener(notifyListeners);
    }
    super.dispose();
  }
}

/// CELULAR: lo que hace que Serie JB siga conectada con la PC con la app cerrada. Android (y más
/// todavía Xiaomi, Huawei, Oppo, Vivo…) duerme y mata las apps del fondo; para que no lo haga:
///   1. «Siempre activa»: la notificación fija (ServicioCalendario.kt) mantiene viva la app, y con
///      ella la «llamada en espera» con la PC (lib/<sección>/datos/red.dart → seguirEnFondo);
///   2. «Batería sin restricciones»: sin eso, en reposo Android corta la red de la app;
///   3. «Inicio automático» (solo algunas marcas): deja que la app vuelva a arrancar sola.
class FondoCelular {
  FondoCelular({required this.agenda, required this.sistema});
  final Agenda agenda;
  final cs.Sistema sistema;

  bool get siempreActiva => agenda.siempreActiva;
  Future<void> ponerSiempreActiva(bool v) async {
    agenda.cambiarSiempreActiva(v);
    v ? await sistema.iniciarServicio() : await sistema.detenerServicio();
  }

  Future<bool> bateriaLibre() => sistema.bateriaLibre();
  Future<void> pedirBateria() => sistema.pedirBateria();
  Future<String> fabricante() => sistema.fabricante();
  Future<bool> abrirAutoinicio() => sistema.abrirAutoinicio();

  /// Marcas que tienen su propio «Inicio automático» (Samsung, Motorola, Pixel no lo tienen).
  static bool marcaConAutoinicio(String f) => RegExp('xiaomi|redmi|poco|huawei|honor|oppo|realme|vivo|iqoo|oneplus|asus').hasMatch(f.toLowerCase());
}

/// «hace 3 minutos»
String haceCuantoSerie(int ms) => ms <= 0 ? 'nunca' : ut.haceCuanto(ms);

Color colorEstadoSerie(EstadoSerie e) => switch (e) {
      EstadoSerie.alDia => const Color(0xFF10B981),
      EstadoSerie.esperando => const Color(0xFFF59E0B),
      _ => const Color(0xFF9CA3AF),
    };

/// Texto corto del estado (tarjeta de la pantalla general).
String textoEstadoSerie(SincroSerie s) {
  if (s.ocupado) return 'Sincronizando…';
  return switch (s.estado) {
    EstadoSerie.apagada => 'Apagada',
    EstadoSerie.sinConectar => s.esServidor ? 'Falta conectar el celular' : 'Falta conectar con la PC',
    EstadoSerie.esperando => s.esServidor ? 'Esperando al celular' : 'Esperando a la PC',
    EstadoSerie.alDia => s.celularEnReposo ? 'Al día · celular en reposo' : 'Al día con ${s.nombreOtro}',
  };
}

// =====================================================================================
//  LA VENTANA
// =====================================================================================

Future<void> abrirSincroSerie(BuildContext context, SincroSerie s) => showDialog<void>(context: context, builder: (_) => _VentanaSincroSerie(s: s));

class _VentanaSincroSerie extends StatefulWidget {
  const _VentanaSincroSerie({required this.s});
  final SincroSerie s;
  @override
  State<_VentanaSincroSerie> createState() => _VentanaSincroSerieState();
}

class _VentanaSincroSerieState extends State<_VentanaSincroSerie> {
  SincroSerie get s => widget.s;
  List<String> _ips = [];
  bool _mas = false, _otroCelular = false, _buscando = false, _conectando = false;
  Timer? _reloj;
  final _ctrlIp = TextEditingController();

  @override
  void initState() {
    super.initState();
    s.addListener(_cambio);
    if (s.esServidor) {
      rt.Sincronizador.misDirecciones().then((v) {
        if (mounted) setState(() => _ips = v);
      });
    }
    _reloj = Timer.periodic(const Duration(seconds: 20), (_) => _cambio());
  }

  @override
  void dispose() {
    s.removeListener(_cambio);
    _reloj?.cancel();
    _ctrlIp.dispose();
    super.dispose();
  }

  void _cambio() {
    if (mounted) setState(() {});
  }


  void _aviso(String t) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t)));

  Future<void> _dialogo(String titulo, String texto) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(title: Text(titulo), content: Text(texto), actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendido'))]),
      );

  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final e = s.estado;
    // (también si solo falta el Calendario: un celular emparejado antes de que existiera)
    final sinConectar = !s.conectada || !s.calendarioConectado;
    final mostrarQr = s.esServidor && s.activa && (sinConectar || _otroCelular);
    return Dialog(
      backgroundColor: p.tarjeta,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: p.azulFondo, borderRadius: BorderRadius.circular(11)), child: Icon(Icons.wifi_rounded, size: 20, color: p.azul)),
              const SizedBox(width: 12),
              Expanded(child: Text(s.esServidor ? 'Sincronizar con el celular' : 'Sincronizar con la PC', style: _ts(17, w: FontWeight.w800, c: p.fuerte))),
              IconButton(onPressed: () => Navigator.pop(context), icon: Icon(Icons.close_rounded, color: p.tenue)),
            ]),
            const SizedBox(height: 6),
            Text('Las tres secciones juntas: Trabajo, Gastos y Presupuestos.', style: _ts(13, c: p.tenue)),
            const SizedBox(height: 18),
            if (!s.activa)
              _apagada(p)
            else if (mostrarQr)
              _qr(p)
            else if (sinConectar)
              _celularSinConectar(p)
            else
              _conectado(p, e),
            if (s.activa) ...[const SizedBox(height: 14), _masOpciones(p)],
          ]),
        ),
      ),
    );
  }

  Widget _boton(String t, VoidCallback? f, {bool principal = true, IconData? icono}) => principal
      ? FilledButton.icon(
          onPressed: f,
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          icon: icono == null ? const SizedBox.shrink() : Icon(icono, size: 18),
          label: Text(t, style: _ts(14, w: FontWeight.w700)),
        )
      : OutlinedButton.icon(
          onPressed: f,
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          icon: icono == null ? const SizedBox.shrink() : Icon(icono, size: 18),
          label: Text(t, style: _ts(14, w: FontWeight.w700)),
        );

  Widget _apagada(PalSerie p) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Todo igual en la PC y el celular', textAlign: TextAlign.center, style: _ts(18, w: FontWeight.w800, c: p.fuerte)),
        const SizedBox(height: 8),
        Text('Por el Wi-Fi de tu casa, sin internet ni cuentas. Se conectan una sola vez y después las tres secciones se sincronizan solas.', textAlign: TextAlign.center, style: _ts(14, c: p.suave, h: 1.45)),
        const SizedBox(height: 18),
        _boton('Activar', () => s.activar(true), icono: Icons.power_settings_new_rounded),
      ]);

  Widget _qr(PalSerie p) {
    final errores = [
      if (s.trabajo?.errorServidor != null) 'Trabajo: ${s.trabajo!.errorServidor}',
      if (s.gastos?.errorServidor != null) 'Gastos: ${s.gastos!.errorServidor}',
      if (s.presupuestos?.errorServidor != null) 'Presupuestos: ${s.presupuestos!.errorServidor}',
      if (s.calendario?.errorServidor != null) 'Calendario: ${s.calendario!.errorServidor}',
    ];
    if (errores.isNotEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.ambarFondo, borderRadius: BorderRadius.circular(16)),
        child: Text('No se pudo activar en esta PC:\n${errores.join('\n')}\n\nCerrá Serie JB del todo (clic derecho en el ícono junto al reloj → Salir), abrila de nuevo y volvé a tocar Sincronización.', style: _ts(13.5, c: p.fuerte, h: 1.4)),
      );
    }
    if (_ips.isEmpty || !s.serviciosListos) return Padding(padding: const EdgeInsets.all(28), child: Center(child: Text('Preparando…', style: _ts(14, c: p.suave))));
    final link = s.linkComun(_ips);
    final cod = s.codigoComun();
    return Column(children: [
      Text(_otroCelular ? 'Conectar otro celular' : 'Conectá tu celular', style: _ts(18, w: FontWeight.w800, c: p.fuerte)),
      const SizedBox(height: 6),
      Text('En el celular: Serie JB → pantalla general → Sincronización → «Escanear QR» (o apuntá la cámara del celular).', textAlign: TextAlign.center, style: _ts(13.5, c: p.suave, h: 1.4)),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 16)]),
        // (más grande y con nivel de corrección bajo = puntitos más grandes: el celular lo lee mejor
        // con poca luz o de lejos. Dic 2026)
        child: QrImageView(data: link, size: 280, padding: EdgeInsets.zero, backgroundColor: Colors.white, errorCorrectionLevel: QrErrorCorrectLevel.L),
      ),
      const SizedBox(height: 14),
      Text('O en el celular, «Ingresar código»:', textAlign: TextAlign.center, style: _ts(12, c: p.tenue)),
      const SizedBox(height: 4),
      SelectableText('${cod.substring(0, 3)} ${cod.substring(3)}', style: _ts(30, w: FontWeight.w800, c: p.fuerte, ls: 4)),
      if (_otroCelular) ...[
        const SizedBox(height: 10),
        TextButton(onPressed: () => setState(() => _otroCelular = false), child: const Text('Listo')),
      ],
    ]);
  }

  Widget _celularSinConectar(PalSerie p) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Conectá con tu PC', textAlign: TextAlign.center, style: _ts(18, w: FontWeight.w800, c: p.fuerte)),
        const SizedBox(height: 8),
        Text('En la PC, en la pantalla general de Serie JB, tocá «Sincronización»: aparece un QR. Acá tocá «Escanear QR» y apuntá la cámara.', textAlign: TextAlign.center, style: _ts(14, c: p.suave, h: 1.45)),
        const SizedBox(height: 18),
        _boton(_conectando ? 'Conectando…' : 'Escanear QR', _conectando || _buscando ? null : _conQR, icono: Icons.qr_code_scanner_rounded),
        const SizedBox(height: 10),
        _boton(_buscando ? 'Buscando la PC…' : 'Ingresar código', _conectando || _buscando ? null : _conCodigo, principal: false),
      ]);

  Future<void> _conQR() async {
    final u = await Navigator.of(context).push<Uri>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _EscanerSerie()));
    if (u == null || !mounted) return;
    setState(() => _conectando = true);
    final error = await s.conectarConLink(u);
    if (!mounted) return;
    setState(() => _conectando = false);
    if (error == null) {
      _aviso('Conectado. Desde ahora las tres secciones se sincronizan solas.');
    } else {
      await _dialogo('No se pudo conectar', error);
    }
  }

  Future<void> _conCodigo({String? ipManual}) async {
    setState(() => _buscando = true);
    var ips = <(String, String)>[];
    if (ipManual != null) {
      final h = await s.trabajo?.saludar(ipManual);
      if (h != null) ips = [(h.ip, h.nombre)];
    } else {
      ips = await s.buscarPcs();
    }
    if (!mounted) return;
    setState(() => _buscando = false);
    if (ips.isEmpty) {
      await _dialogo('No encuentro la PC', 'Fijate que:\n· Serie JB esté abierta en la PC (aunque sea junto al reloj), con Sincronización activada;\n· el celular esté en el mismo Wi-Fi que la PC;\n· el Firewall de Windows deje entrar a Serie JB (en la PC: Sincronización → Más opciones → Firewall de Windows).\n\nTambién podés escribir la dirección de la PC en «Más opciones».');
      return;
    }
    var pc = ips.first;
    if (ips.length > 1) {
      final i = await showDialog<int>(
        context: context,
        builder: (c) => SimpleDialog(title: const Text('¿Cuál es tu PC?'), children: [
          for (var k = 0; k < ips.length && k < 4; k++) SimpleDialogOption(onPressed: () => Navigator.pop(c, k), child: Text('${ips[k].$2} (${ips[k].$1})')),
        ]),
      );
      if (i == null || !mounted) return;
      pc = ips[i];
    }
    final ctrl = TextEditingController();
    final codigo = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Código de ${pc.$2}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(hintText: 'Los 6 números que muestra la PC'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Conectar')),
        ],
      ),
    );
    ctrl.dispose();
    if (codigo == null || codigo.trim().length != 6 || !mounted) return;
    setState(() => _conectando = true);
    final error = await s.emparejar(pc.$1, codigo.trim());
    if (!mounted) return;
    setState(() => _conectando = false);
    if (error == null) {
      _aviso('Conectado con ${pc.$2}. Desde ahora las tres secciones se sincronizan solas.');
    } else {
      await _dialogo('No se pudo conectar', error);
    }
  }

  Widget _conectado(PalSerie p, EstadoSerie e) {
    final ok = e == EstadoSerie.alDia;
    final color = s.ocupado ? p.azul : colorEstadoSerie(e);
    final titulo = s.ocupado ? 'Sincronizando…' : (ok ? 'Conectado con ${s.nombreOtro}' : (s.esServidor ? 'Esperando al celular' : 'Esperando a la PC'));
    final texto = ok
        ? (s.celularEnReposo
            ? 'El celular está conectado en el fondo y en reposo (Android lo despierta de a ratos). Lo que cambies acá le llega apenas se despierte · último contacto ${haceCuantoSerie(s.ultimoContacto)}'
            : 'Las tres secciones al día · ${haceCuantoSerie(s.ultimoContacto)}')
        : (s.problema ?? (s.esServidor ? 'Cuando abras Serie JB en el celular (en el mismo Wi-Fi) se sincronizan solas.' : 'La PC tiene que estar prendida, con Serie JB abierta (aunque sea junto al reloj), en el mismo Wi-Fi.'));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withValues(alpha: 0.35))),
        child: Row(children: [
          s.ocupado ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: color)) : Icon(ok ? Icons.check_circle_rounded : Icons.schedule_rounded, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: _ts(15, w: FontWeight.w700, c: p.fuerte)),
              const SizedBox(height: 2),
              Text(texto, style: _ts(13, c: p.suave, h: 1.35)),
            ]),
          ),
        ]),
      ),
      if (!s.esServidor) ...[
        const SizedBox(height: 14),
        _boton('Sincronizar ahora', s.ocupado
            ? null
            : () async {
                final m = await s.sincronizarTodo(context);
                if (mounted) _aviso(m.length > 120 ? '${m.substring(0, 120)}…' : m);
              }, principal: false, icono: Icons.sync_rounded),
        const SizedBox(height: 6),
        Text('No hace falta tocarlo: se sincroniza solo.', textAlign: TextAlign.center, style: _ts(12, c: p.tenue)),
        if (s.fondo != null) ...[const SizedBox(height: 16), _FondoCelularUI(fondo: s.fondo!)],
      ],
    ]);
  }

  Widget _masOpciones(PalSerie p) {
    Widget fila(String t, String sub, String boton, VoidCallback f) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: _ts(14, w: FontWeight.w600, c: p.fuerte)),
                Text(sub, style: _ts(12, c: p.tenue, h: 1.35)),
              ]),
            ),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: f, child: Text(boton)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _mas = !_mas),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('Más opciones', style: _ts(13, w: FontWeight.w700, c: p.suave)),
            Icon(_mas ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18, color: p.suave),
          ]),
        ),
      ),
      if (_mas) ...[
        // estado de cada parte (para entender si alguna no está conectada); la conexión es una sola
        for (final (n, e, detalle) in s.detallePorSeccion)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 5), child: Container(width: 9, height: 9, decoration: BoxDecoration(color: colorEstadoSerie(e), shape: BoxShape.circle))),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(n, style: _ts(13.5, w: FontWeight.w600, c: p.suave)),
                  if (detalle != null) Text(detalle, style: _ts(12, c: p.tenue, h: 1.35)),
                ]),
              ),
            ]),
          ),
        const Divider(height: 20),
        if (s.esServidor && s.conectada) fila('Conectar otro celular', 'Muestra el QR de nuevo.', 'Mostrar QR', () => setState(() => _otroCelular = true)),
        if (!s.esServidor && (!s.conectada || !s.calendarioConectado))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Expanded(child: TextField(controller: _ctrlIp, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Dirección de la PC (ej. 192.168.0.10)', isDense: true))),
              const SizedBox(width: 10),
              OutlinedButton(onPressed: () => _conCodigo(ipManual: _ctrlIp.text.trim()), child: const Text('Probar')),
            ]),
          ),
        if (s.conectada)
          fila('Desconectar', 'Dejan de sincronizarse hasta que los vuelvas a conectar. No se borra ningún dato.', 'Desconectar', () async {
            final si = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Desconectar'),
                content: const Text('La PC y el celular dejan de sincronizarse (todas las secciones) hasta que los vuelvas a conectar con el QR. No se borra ningún dato: cada uno se queda con todo lo suyo.'),
                actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Desconectar'))],
              ),
            );
            if (si == true) s.desconectar();
          }),
        fila('Apagar la sincronización', 'No borra nada. Al volver a activarla no hace falta conectarlos de nuevo.', 'Apagar', () => s.activar(false)),
        if (s.esServidor) ...[
          // (si el celular no encuentra la PC, casi siempre es el Firewall de Windows: la red de la
          // casa figura como «Pública» y Windows no deja entrar. Solo se abre la pantalla de
          // Windows para tildarlo; Serie JB no cambia nada del Firewall por su cuenta.)
          fila('Firewall de Windows', 'Si el celular no encuentra la PC: en la lista, tildá «Serie JB» en Privada y Pública.', 'Abrir', () {
            if (Platform.isWindows) Process.run('control.exe', ['/name', 'Microsoft.WindowsFirewall', '/page', 'pageConfigureApps']);
          }),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Si Windows pregunta si Serie JB puede usar la red, elegí «Permitir» (también en redes públicas).', style: _ts(12, c: p.tenue, h: 1.4)),
          ),
        ],
      ],
    ]);
  }
}

/// CELULAR — «Conectada aunque no la abras»: los tres pasos de [FondoCelular], con su estado.
class _FondoCelularUI extends StatefulWidget {
  const _FondoCelularUI({required this.fondo});
  final FondoCelular fondo;
  @override
  State<_FondoCelularUI> createState() => _FondoCelularUIState();
}

class _FondoCelularUIState extends State<_FondoCelularUI> with WidgetsBindingObserver {
  bool? _bateria;
  String _marca = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _revisar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // (al volver de los ajustes de Android, se vuelve a mirar si quedó permitido)
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _revisar();
  }

  Future<void> _revisar() async {
    final b = await widget.fondo.bateriaLibre();
    final m = await widget.fondo.fabricante();
    if (!mounted) return;
    setState(() {
      _bateria = b;
      _marca = m;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final f = widget.fondo;
    final listo = f.siempreActiva && _bateria == true;
    Widget paso(int n, String t, String sub, Widget derecha) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.azul.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Text('$n', style: _ts(12, w: FontWeight.w800, c: p.azul)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: _ts(14, w: FontWeight.w700, c: p.fuerte)),
                Text(sub, style: _ts(12, c: p.tenue, h: 1.35)),
              ]),
            ),
            const SizedBox(width: 10),
            derecha,
          ]),
        );
    final ok = Icon(Icons.check_circle_rounded, color: p.verde);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(color: p.tarjeta, borderRadius: BorderRadius.circular(16), border: Border.all(color: listo ? p.verde.withValues(alpha: 0.4) : p.borde)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(listo ? Icons.wifi_tethering_rounded : Icons.wifi_tethering_off_rounded, size: 20, color: listo ? p.verde : p.ambar),
          const SizedBox(width: 8),
          Expanded(child: Text('Conectada aunque no la abras', style: _ts(14.5, w: FontWeight.w800, c: p.fuerte))),
        ]),
        const SizedBox(height: 4),
        Text(
          listo
              ? 'Listo: Serie JB sigue conectada con la PC en el fondo, con el celular bloqueado. Si Android la duerme un rato, en la PC dice «celular en reposo» y se pone al día apenas se despierta.'
              : 'Para que la PC vea al celular siempre conectado (sin abrir la app), hacé estos pasos una sola vez:',
          style: _ts(12.5, c: p.suave, h: 1.4),
        ),
        const SizedBox(height: 4),
        paso(1, 'Siempre activa', 'Una notificación fija y discreta: es lo que mantiene viva la app.', Switch(value: f.siempreActiva, onChanged: (v) async {
          await f.ponerSiempreActiva(v);
          if (mounted) setState(() {});
        })),
        paso(
          2,
          'Batería sin restricciones',
          _bateria == true ? 'Listo: Android no le corta la red para ahorrar batería.' : 'Tocá «Permitir» y elegí «Permitir» o «Sin restricciones».',
          _bateria == true ? ok : OutlinedButton(onPressed: () => f.pedirBateria(), child: const Text('Permitir')),
        ),
        if (FondoCelular.marcaConAutoinicio(_marca))
          paso(
            3,
            'Inicio automático',
            'En este celular hay que permitirlo aparte: en la lista, activá «Serie JB». (Xiaomi: también Ajustes → Batería → Serie JB → «Sin restricciones».)',
            OutlinedButton(onPressed: () => f.abrirAutoinicio(), child: const Text('Abrir')),
          ),
      ]),
    );
  }
}

/// El lector de QR de la sincronización única (con la cámara, adentro de la app). Acepta SOLO el
/// QR de Serie JB («seriejb://conectar?…»); antes se usaba el lector de la sección Trabajo, que
/// rechazaba este QR y por eso «no lo detectaba».
///
/// MEJORAS dic 2026 (Javier: «escaneo con poca luz y no lo detecta bien»):
///  · analiza TODOS los cuadros de la cámara (DetectionSpeed.unrestricted), en alta resolución
///    (1920×1080: el QR de la PC tiene muchos puntitos) y con acercamiento automático cuando el QR
///    queda chico (autoZoom, Android);
///  · tocar la imagen ENFOCA en ese punto; el control de abajo ACERCA (o pellizcar con dos dedos);
///  · botón de LINTERNA (apagada de entrada: contra el monitor hace reflejo; sirve si el QR está
///    impreso o en otra pantalla opaca);
///  · si a los 6 segundos no leyó nada, sugiere qué probar;
///  · «Leer de una foto»: elegís una foto del QR (sacada antes con la cámara del celular, que con
///    poca luz saca mejor que el video, o una captura) y la app busca el QR en esa foto.
class _EscanerSerie extends StatefulWidget {
  const _EscanerSerie();
  @override
  State<_EscanerSerie> createState() => _EscanerSerieState();
}

class _EscanerSerieState extends State<_EscanerSerie> {
  final _camara = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.unrestricted,
    cameraResolution: const Size(1920, 1080),
    autoZoom: true,
  );
  bool _listo = false;
  String? _aviso;
  double _zoom = 0, _zoomInicio = 0;
  bool _ayuda = false;
  bool _leyendoFoto = false;
  Offset? _foco;
  Timer? _tAyuda, _tFoco;

  @override
  void initState() {
    super.initState();
    _tAyuda = Timer(const Duration(seconds: 6), () {
      if (mounted && !_listo) setState(() => _ayuda = true);
    });
  }

  /// true si [crudo] es el QR de Serie JB (y lo devuelve a la ventana de sincronización).
  bool _probar(String? crudo) {
    final u = Uri.tryParse((crudo ?? '').trim());
    if (!esLinkSerie(u)) return false;
    _listo = true;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(u);
    return true;
  }

  void _leer(BarcodeCapture cap) {
    if (_listo) return;
    for (final b in cap.barcodes) {
      if (_probar(b.rawValue)) return;
      if (_aviso == null && (b.rawValue ?? '').isNotEmpty) setState(() => _aviso = 'Ese QR no es el de Serie JB. Apuntá al que muestra la PC en Sincronización (pantalla general).');
    }
  }

  /// Toca la imagen: enfoca ahí (y marca el punto un momento).
  void _enfocar(TapUpDetails d, Size tam) {
    if (tam.width <= 0 || tam.height <= 0) return;
    final x = (d.localPosition.dx / tam.width).clamp(0.0, 1.0), y = (d.localPosition.dy / tam.height).clamp(0.0, 1.0);
    _camara.setFocusPoint(Offset(x, y)).catchError((_) {});
    setState(() => _foco = d.localPosition);
    _tFoco?.cancel();
    _tFoco = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _foco = null);
    });
  }

  void _ponerZoom(double z) {
    setState(() => _zoom = z.clamp(0.0, 1.0));
    _camara.setZoomScale(_zoom).catchError((_) {});
  }

  /// Busca el QR en una foto (la cámara del celular o una captura).
  Future<void> _deFoto() async {
    setState(() => _leyendoFoto = true);
    try {
      final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Foto', mimeTypes: ['image/*'], extensions: ['jpg', 'jpeg', 'png', 'webp', 'heic'])]);
      if (f == null || !mounted) return;
      final cap = await _camara.analyzeImage(f.path, formats: const [BarcodeFormat.qrCode]);
      if (!mounted) return;
      for (final b in cap?.barcodes ?? const <Barcode>[]) {
        if (_probar(b.rawValue)) return;
      }
      setState(() => _aviso = (cap?.barcodes.isNotEmpty ?? false) ? 'En esa foto hay un QR, pero no es el de Serie JB.' : 'No encontré el QR en esa foto. Sacala más de cerca, derecha y sin reflejos.');
    } catch (_) {
      if (mounted) setState(() => _aviso = 'No se pudo leer esa foto. Probá con otra.');
    } finally {
      if (mounted) setState(() => _leyendoFoto = false);
    }
  }

  @override
  void dispose() {
    _tAyuda?.cancel();
    _tFoco?.cancel();
    _camara.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lado = (MediaQuery.sizeOf(context).width * 0.72).clamp(200.0, 340.0);
    const blanco = TextStyle(fontFamily: 'Inter', fontSize: 15, color: Colors.white, height: 1.4);
    final texto = _aviso ??
        (_ayuda
            ? 'Probá: acercá o alejá el celular hasta que el QR llene el cuadro y tocá el QR para enfocar. También podés sacarle una foto con la cámara y usar «Leer de una foto», o cerrar esto y usar «Ingresar código».'
            : 'Apuntá al QR que muestra la PC (pantalla general → Sincronización). Tocá la imagen para enfocar.');
    Widget redondo(IconData ic, String t, VoidCallback? f, {bool activo = false}) => Column(mainAxisSize: MainAxisSize.min, children: [
          Material(
            color: activo ? Colors.white : Colors.white.withValues(alpha: 0.16),
            shape: const CircleBorder(),
            child: InkWell(customBorder: const CircleBorder(), onTap: f, child: Padding(padding: const EdgeInsets.all(14), child: Icon(ic, color: activo ? Colors.black : Colors.white, size: 26))),
          ),
          const SizedBox(height: 6),
          Text(t, style: const TextStyle(fontFamily: 'Inter', fontSize: 12.5, color: Colors.white, fontWeight: FontWeight.w600)),
        ]);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (c, cons) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _enfocar(d, cons.biggest),
              onScaleStart: (_) => _zoomInicio = _zoom,
              onScaleUpdate: (d) {
                if (d.pointerCount >= 2) _ponerZoom(_zoomInicio + (d.scale - 1) * 0.5);
              },
              child: MobileScanner(controller: _camara, onDetect: _leer),
            ),
          ),
        ),
        IgnorePointer(
          child: Center(
            child: Container(
              width: lado,
              height: lado,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), border: Border.all(color: Colors.white, width: 4)),
            ),
          ),
        ),
        if (_foco != null)
          Positioned(
            left: _foco!.dx - 32,
            top: _foco!.dy - 32,
            child: IgnorePointer(child: Container(width: 64, height: 64, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.amberAccent, width: 2.5)))),
          ),
        SafeArea(
          child: Align(
            alignment: Alignment.topLeft,
            child: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28)),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.black.withValues(alpha: 0.85), Colors.transparent])),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(texto, textAlign: TextAlign.center, style: blanco),
                const SizedBox(height: 14),
                // acercar
                Row(children: [
                  const Icon(Icons.zoom_out_rounded, color: Colors.white70, size: 20),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(activeTrackColor: Colors.white, inactiveTrackColor: Colors.white24, thumbColor: Colors.white, overlayColor: Colors.white24),
                      child: Slider(value: _zoom, onChanged: _ponerZoom),
                    ),
                  ),
                  const Icon(Icons.zoom_in_rounded, color: Colors.white70, size: 20),
                ]),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  ValueListenableBuilder<MobileScannerState>(
                    valueListenable: _camara,
                    builder: (c, st, _) {
                      final hay = st.torchState != TorchState.unavailable;
                      final prendida = st.torchState == TorchState.on;
                      return redondo(prendida ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded, hay ? (prendida ? 'Apagar luz' : 'Linterna') : 'Sin linterna', hay ? () => _camara.toggleTorch().catchError((_) {}) : null, activo: prendida);
                    },
                  ),
                  redondo(_leyendoFoto ? Icons.hourglass_top_rounded : Icons.photo_camera_rounded, 'Leer de una foto', _leyendoFoto ? null : _deFoto),
                ]),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// El texto de las ventanas de sincronización (Inter).
TextStyle _ts(double t, {FontWeight w = FontWeight.w400, Color? c, double? h, double? ls}) => TextStyle(fontFamily: 'Inter', fontSize: t, fontWeight: w, color: c, height: h, letterSpacing: ls);
