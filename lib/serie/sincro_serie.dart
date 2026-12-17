// =====================================================================================
//  SINCRONIZACIÓN DE SERIE JB — UNA SOLA, PARA LAS TRES SECCIONES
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../gastos/datos/red.dart' as rg;
import '../gastos/ui/sincro_ui.dart' as ug;
import '../presupuestos/datos/red.dart' as rp;
import '../presupuestos/ui/sincro_ui.dart' as up;
import '../trabajo/datos/red.dart' as rt;
import '../trabajo/ui/sincro_ui.dart' as ut;
import 'inicio_serie.dart' show PalSerie;

/// Estado de las tres juntas (el «peor» de los tres manda).
enum EstadoSerie { apagada, sinConectar, esperando, alDia }

/// El link del QR único (host «serie» del esquema de Trabajo, que ya abre la app en Android).
bool esLinkSerie(Uri? u) => u != null && u.scheme == rt.esquemaLink && u.host == 'serie';

class SincroSerie extends ChangeNotifier {
  SincroSerie({this.trabajo, this.gastos, this.presupuestos}) {
    for (final s in _todos) {
      s.addListener(notifyListeners);
    }
  }
  final rt.Sincronizador? trabajo;
  final rg.Sincronizador? gastos;
  final rp.Sincronizador? presupuestos;

  /// Las tres están (en las pruebas y si algo falló al arrancar, puede faltar alguna).
  bool get disponible => trabajo != null && gastos != null && presupuestos != null;
  List<ChangeNotifier> get _todos => [?trabajo, ?gastos, ?presupuestos];

  bool get esServidor => trabajo?.esServidor ?? true;
  bool get activa => trabajo?.activa == true && gastos?.activa == true && presupuestos?.activa == true;
  bool get ocupado => trabajo?.ocupado == true || gastos?.ocupado == true || presupuestos?.ocupado == true;
  bool get conectada => (trabajo?.pares.isNotEmpty ?? false) && (gastos?.pares.isNotEmpty ?? false) && (presupuestos?.pares.isNotEmpty ?? false);
  String get nombreOtro => trabajo?.otro?.nombre ?? gastos?.otro?.nombre ?? presupuestos?.otro?.nombre ?? '';
  int get ultimoContacto => [trabajo?.ultimoContacto ?? 0, gastos?.ultimoContacto ?? 0, presupuestos?.ultimoContacto ?? 0].reduce(min);
  String? get problema => trabajo?.problema ?? gastos?.problema ?? presupuestos?.problema ?? trabajo?.errorServidor ?? gastos?.errorServidor ?? presupuestos?.errorServidor;

  /// Una línea por sección, para «Más opciones»: (nombre, estado).
  List<(String, EstadoSerie)> get porSeccion => [
        ('Registro de Trabajo', _de(trabajo?.estado.name)),
        ('Registro de Gastos', _de(gastos?.estado.name)),
        ('Presupuestos', _de(presupuestos?.estado.name)),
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

  Future<void> activar(bool v) async {
    await Future.wait([
      if (trabajo != null) trabajo!.activar(v),
      if (gastos != null) gastos!.activar(v),
      if (presupuestos != null) presupuestos!.activar(v),
    ]);
  }

  // ── PC ──

  /// Un código para las tres (dura 10 minutos y sirve una vez en cada sección).
  String codigoComun() {
    final t = trabajo, v = t?.codigoVence;
    if (t?.codigo != null && v != null && DateTime.now().isBefore(v.subtract(const Duration(seconds: 30))) && gastos?.codigo == t!.codigo && presupuestos?.codigo == t.codigo) return t.codigo!;
    final c = (Random.secure().nextInt(900000) + 100000).toString();
    final vence = DateTime.now().add(const Duration(minutes: 10));
    trabajo
      ?..codigo = c
      ..codigoVence = vence;
    gastos
      ?..codigo = c
      ..codigoVence = vence;
    presupuestos
      ?..codigo = c
      ..codigoVence = vence;
    return c;
  }

  /// El link del QR único.
  String linkComun(List<String> ips) => Uri(scheme: rt.esquemaLink, host: 'serie', queryParameters: {
        'c': codigoComun(),
        'n': trabajo?.miNombre ?? 'PC',
        'ip': ips.join(','),
        't': trabajo?.miId ?? '',
        'g': gastos?.miId ?? '',
        'p': presupuestos?.miId ?? '',
        'v': '${rt.protocoloSincro}.${rg.protocoloSincro}.${rp.protocoloSincro}',
      }).toString();

  // ── Celular ──

  /// Busca la PC en el Wi-Fi (con la sección Trabajo: las tres atienden en la misma PC).
  Future<List<rt.PcEncontrada>> buscar() async => await trabajo?.buscar() ?? const [];

  /// Empareja las tres con la PC de [ip] usando el código único. null si salió bien.
  Future<String?> emparejar(String ip, String codigo) async {
    final t = trabajo, g = gastos, p = presupuestos;
    if (t == null || g == null || p == null) return 'La sincronización no está disponible.';
    final pt = await t.saludar(ip), pg = await g.saludar(ip), pp = await p.saludar(ip);
    if (pt == null || pg == null || pp == null) return 'No encuentro Serie JB en esa PC. Tiene que estar abierta (aunque sea junto al reloj) y en el mismo Wi-Fi.';
    if (pt.protocolo != rt.protocoloSincro || pg.protocolo != rg.protocoloSincro || pp.protocolo != rp.protocoloSincro) {
      return 'La PC y el celular tienen versiones distintas de Serie JB. Actualizá las dos.';
    }
    final e1 = await t.emparejar(pt, codigo);
    if (e1 != null) return e1;
    final e2 = await g.emparejar(pg, codigo);
    if (e2 != null) return 'Registro de Gastos: $e2';
    final e3 = await p.emparejar(pp, codigo);
    if (e3 != null) return 'Presupuestos: $e3';
    return null;
  }

  /// Conecta con la PC del QR único. null si salió bien; si no, el mensaje.
  Future<String?> conectarConLink(Uri u) async {
    if (!esLinkSerie(u)) return 'Ese QR no es de Serie JB.';
    final q = u.queryParameters;
    final c = q['c'] ?? '';
    if (!RegExp(r'^\d{6}$').hasMatch(c)) return 'Ese QR no es de Serie JB.';
    final ips = (q['ip'] ?? '').split(',').where((x) => x.trim().isNotEmpty).toList();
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
    return partes.isEmpty ? 'Todo al día.' : partes.join('\n');
  }

  // ── Buscar la PC recorriendo la red (celular) ──
  //  Cada sección encuentra la PC por la dirección que ya conocía o «gritando» en la red (UDP).
  //  Si el router le dio otra dirección a la PC y además no deja pasar el grito, no la encontraría
  //  nunca. Acá se recorre la red de la casa (las 254 direcciones de cada red del celular, de a 64,
  //  probando si el puerto de Serie JB está abierto) y se confirma con «hola» que sea LA PC
  //  emparejada (por su id). Al encontrarla, se anota la dirección en las tres secciones.

  /// Alguna sección no encuentra la PC (celular conectado).
  bool get noEncuentraLaPc => !esServidor && activa && conectada && [trabajo?.problema, gastos?.problema, presupuestos?.problema].any((p) => p != null);

  bool _rescatando = false;
  DateTime? _ultimoRescate;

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
  }

  @override
  void dispose() {
    for (final s in _todos) {
      s.removeListener(notifyListeners);
    }
    super.dispose();
  }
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
    EstadoSerie.alDia => 'Al día con ${s.nombreOtro}',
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

  TextStyle _ts(double t, {FontWeight w = FontWeight.w400, Color? c, double? h, double? ls}) => TextStyle(fontFamily: 'Inter', fontSize: t, fontWeight: w, color: c, height: h, letterSpacing: ls);

  void _aviso(String t) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t)));

  Future<void> _dialogo(String titulo, String texto) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(title: Text(titulo), content: Text(texto), actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendido'))]),
      );

  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final e = s.estado;
    final sinConectar = !s.conectada;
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
    if (_ips.isEmpty) return Padding(padding: const EdgeInsets.all(28), child: Center(child: Text('Preparando…', style: _ts(14, c: p.suave))));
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
        child: QrImageView(data: link, size: 220, padding: EdgeInsets.zero, backgroundColor: Colors.white),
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
    final u = await ut.escanearQR(context);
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
      ips = [for (final x in await s.buscar()) (x.ip, x.nombre)];
    }
    if (!mounted) return;
    setState(() => _buscando = false);
    if (ips.isEmpty) {
      await _dialogo('No encuentro la PC', 'Fijate que Serie JB esté abierta en la PC (aunque sea junto al reloj) y que el celular esté en el mismo Wi-Fi. También podés escribir la dirección de la PC en «Más opciones».');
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
        ? 'Las tres secciones al día · ${haceCuantoSerie(s.ultimoContacto)}'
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
        for (final (n, e) in s.porSeccion)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Container(width: 9, height: 9, decoration: BoxDecoration(color: colorEstadoSerie(e), shape: BoxShape.circle)),
              const SizedBox(width: 10),
              Expanded(child: Text(n, style: _ts(13.5, c: p.suave))),
              TextButton(
                onPressed: () {
                  final c = context;
                  if (n.contains('Trabajo') && s.trabajo != null) ut.abrirSincronizacion(c, s.trabajo!);
                  if (n.contains('Gastos') && s.gastos != null) ug.abrirSincronizacion(c, s.gastos!);
                  if (n.contains('Presupuestos') && s.presupuestos != null) up.abrirSincronizacion(c, s.presupuestos!);
                },
                child: const Text('Detalle'),
              ),
            ]),
          ),
        const Divider(height: 20),
        if (s.esServidor && s.conectada) fila('Conectar otro celular', 'Muestra el QR de nuevo.', 'Mostrar QR', () => setState(() => _otroCelular = true)),
        if (!s.esServidor && !s.conectada)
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
                content: const Text('La PC y el celular dejan de sincronizarse (las tres secciones) hasta que los vuelvas a conectar con el QR. No se borra ningún dato: cada uno se queda con todo lo suyo.'),
                actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Desconectar'))],
              ),
            );
            if (si == true) s.desconectar();
          }),
        fila('Apagar la sincronización', 'No borra nada. Al volver a activarla no hace falta conectarlos de nuevo.', 'Apagar', () => s.activar(false)),
        if (s.esServidor)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Si Windows pregunta si Serie JB puede usar la red, elegí «Permitir» (redes privadas).', style: _ts(12, c: p.tenue, h: 1.4)),
          ),
      ],
    ]);
  }
}
