// =====================================================================================
//  AVISOS DE SERIE JB — las tres secciones se miran entre sí
// =====================================================================================
//  La gracia de tener las tres juntas: lo que anotás en una lo «ven» las otras. Por ahora hay dos
//  avisos, los dos a partir de las jornadas de Registro de Trabajo (solo se LEEN las secciones;
//  nada se cambia sin que toques un botón):
//
//  1. «COBRO SIN ANOTAR EN GASTOS»: una jornada FINALIZADA con cobro (no «sin cargo») de los
//     últimos [diasAviso] días que en Registro de Gastos no tiene su ingreso.
//     Cómo se busca el ingreso (los jefes a veces pagan varias jornadas juntas):
//       · cada entorno de Trabajo va con una FUENTE de ingreso de Gastos («Tío José» → «JOSE»,
//         «Papá (Luis)» → «LUIS (PAPA)», «Trabajos Propios» → «MIS TRABAJOS»): se reconocen
//         solas por el nombre y se pueden cambiar (ver [AvisosSerie.fuenteDe]);
//       · primero, un ingreso de ESE MISMO monto entre 3 días antes y 10 después cubre la jornada;
//       · después, cada ingreso que queda paga las jornadas del mes anterior (y hasta 3 días
//         después), de la más cercana al pago para atrás: un pago de $100.000 cubre las dos
//         jornadas de $50.000 de esa semana (una deuda vieja no se «come» el pago nuevo).
//       Lo que queda sin cubrir es el aviso (si se cubrió una parte, dice cuánto falta).
//     Botones: «Anotar en Gastos» (agrega el ingreso, con la fecha, la hora de fin, la fuente y
//     el lugar), «Todavía no me pagaron» (queda en «Esperando cobro» hasta que aparezca el
//     ingreso) y «Ya está» (no vuelve a avisar por esa jornada).
//
//  2. «TRABAJO COBRADO SIN PRESUPUESTO»: una jornada propia (entorno con «propio» en el nombre)
//     cobrada en los últimos [diasAviso] días, sin un presupuesto que coincida (por dirección o
//     por nombre del cliente, hecho hasta 6 meses antes). Botones: «Hacer el presupuesto» (crea
//     uno en Presupuestos con el cliente, la dirección, la fecha y el título ya puestos, y lo
//     abre) y «No hacía falta».
//
//  ADEMÁS, al GUARDAR una jornada con cobro (o al llegar desde el celular), si le falta su
//  ingreso en Gastos, el marco lo pregunta en el momento (lib/serie/marco.dart, «Aviso al
//  guardar»): así no se olvida.
//
//  Qué se guarda (en las preferencias de Serie JB, nunca en los datos de las secciones):
//  {descartados: [clave], esperando: [clave], fuentes: {entorno: idFuente}}. Clave: «g:<id de la
//  jornada>» (Gastos) o «p:<id>» (Presupuestos).
// =====================================================================================

import 'package:flutter/foundation.dart';

import '../gastos/datos/gastos.dart';
import '../presupuestos/datos/editor.dart';
import '../presupuestos/datos/presupuesto.dart';
import '../trabajo/datos/registro.dart';
import '../trabajo/datos/util.dart' show normalizar;
import 'marco.dart' show PrefsSerie;

/// Hasta cuántos días atrás se avisa.
const diasAviso = 45;

enum TipoAviso { gastos, presupuesto }

class Aviso {
  Aviso({required this.tipo, required this.jornada, required this.falta});
  final TipoAviso tipo;
  final Map<String, dynamic> jornada;
  /// Gastos: lo que falta anotar (puede ser una parte del cobro). Presupuesto: el cobro.
  final int falta;

  String get id => '${jornada['id']}';
  String get clave => '${tipo == TipoAviso.gastos ? 'g' : 'p'}:$id';
  int get cobro => _num(jornada['income']);
  String get perfil => '${jornada['profile'] ?? ''}';
  String get fecha => '${jornada['date'] ?? ''}';
  /// «Calle 1234» (dirección de trabajo: solo calle y número)
  String get lugar => [jornada['location'], jornada['altura']].where((x) => x != null && '$x'.trim().isNotEmpty).join(' ').trim();
  String get contacto => '${jornada['contact'] ?? ''}'.trim();
}

int _num(Object? v) => v is num ? v.round() : (int.tryParse('${v ?? ''}'.replaceAll(RegExp(r'[^0-9-]'), '')) ?? 0);

DateTime? _dia(Object? s) {
  try {
    final d = DateTime.parse('$s');
    return DateTime(d.year, d.month, d.day);
  } catch (_) {
    return null;
  }
}

String isoDiaSerie(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Palabras «importantes» de un nombre (sin tildes, sin palabras de relleno).
Set<String> _palabras(String s) {
  const relleno = {'tio', 'tia', 'mis', 'mi', 'de', 'del', 'la', 'el', 'los', 'las', 'y', 'trabajo', 'trabajos', 'propio', 'propios', 'calle', 'avenida', 'pasaje', 'diagonal', 'senor', 'senora', 'don', 'dona'};
  return normalizar(s).replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').split(' ').where((w) => w.length >= 3 && !relleno.contains(w)).toSet();
}

class AvisosSerie extends ChangeNotifier {
  AvisosSerie({required this.registro, required this.gastos, required this.editor, required this.prefs});
  final Registro registro;
  final Gastos gastos;
  final Editor editor;
  final PrefsSerie prefs;

  // ── lo guardado ──
  Map<String, dynamic> get _datos => prefs.avisos;
  Set<String> get descartados => {...((_datos['descartados'] as List?) ?? const []).map((e) => '$e')};
  Set<String> get esperando => {...((_datos['esperando'] as List?) ?? const []).map((e) => '$e')};
  Map<String, String> get fuentesElegidas => {...((_datos['fuentes'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v'))};

  void _guardar(Map<String, dynamic> cambios) {
    prefs.avisos = {..._datos, ...cambios};
    notifyListeners();
  }

  void descartar(Aviso a) => _guardar({
        'descartados': [...descartados, a.clave].take(2000).toList(),
        'esperando': esperando.where((c) => c != a.clave).toList(),
      });

  void esperarCobro(Aviso a) => _guardar({'esperando': [...esperando, a.clave].take(2000).toList()});

  void elegirFuente(String perfil, String idFuente) => _guardar({
        'fuentes': {...fuentesElegidas, perfil: idFuente},
      });

  /// Entornos «propios» (para el aviso de presupuesto): los que dicen «propio».
  bool esPropio(String perfil) => normalizar(perfil).contains('propio');

  /// La fuente de ingreso de Gastos de un entorno de Trabajo: la elegida, o la que se parece por
  /// el nombre («Tío José» ↔ «JOSE»). null si no hay ninguna.
  String? fuenteDe(String perfil) {
    final elegida = fuentesElegidas[perfil];
    if (elegida != null && gastos.srcs.any((s) => s['id'] == elegida)) return elegida;
    final pp = _palabras(perfil);
    String? mejor;
    var puntos = 0;
    for (final s in gastos.srcs) {
      final n = _palabras('${s['name']}').intersection(pp).length;
      if (n > puntos) {
        puntos = n;
        mejor = '${s['id']}';
      }
    }
    // «Trabajos Propios» ↔ «MIS TRABAJOS»: las dos hablan de trabajos propios
    if (mejor == null && esPropio(perfil)) {
      for (final s in gastos.srcs) {
        if (normalizar('${s['name']}').contains('trabajo')) return '${s['id']}';
      }
    }
    return mejor;
  }

  String nombreFuente(String? id) => '${gastos.srcs.where((s) => s['id'] == id).firstOrNull?['name'] ?? ''}';

  // ── el cálculo ──

  /// Las jornadas que cuentan: finalizadas, con cobro, hasta hoy.
  List<Map<String, dynamic>> _cobradas(DateTime desde, DateTime hoy) {
    final l = <Map<String, dynamic>>[];
    for (final j in registro.jornadas.values) {
      if (j['noCharge'] == true || '${j['status'] ?? 'Finalizado'}' != 'Finalizado' || _num(j['income']) <= 0) continue;
      final d = _dia(j['date']);
      if (d == null || d.isBefore(desde) || d.isAfter(hoy)) continue;
      l.add(j);
    }
    l.sort((a, b) => '${a['date']}${a['endTime'] ?? ''}'.compareTo('${b['date']}${b['endTime'] ?? ''}'));
    return l;
  }

  /// Lo que falta anotar en Gastos de cada jornada (id → falta), mirando hasta 4 meses atrás.
  Map<String, int> faltantesEnGastos({DateTime? hoy}) {
    final h = _dia(isoDiaSerie(hoy ?? DateTime.now()))!;
    final desde = h.subtract(const Duration(days: 120));
    // (antes de empezar a usar Gastos no hay nada que comparar)
    final primero = gastos.entries.map((e) => _dia(e['d'])).whereType<DateTime>().fold<DateTime?>(null, (m, d) => m == null || d.isBefore(m) ? d : m);
    if (primero == null) return {};
    final inicio = primero.isAfter(desde) ? primero : desde;
    final jornadas = _cobradas(inicio, h);
    final ingresos = gastos.entries.where((e) => e['k'] == 'i' && (_dia(e['d'])?.isBefore(desde) == false)).toList()..sort((a, b) => '${a['d']}'.compareTo('${b['d']}'));
    final falta = {for (final j in jornadas) '${j['id']}': _num(j['income'])};
    // por entorno, con su fuente (sin fuente: cualquier ingreso)
    final porPerfil = <String, List<Map<String, dynamic>>>{};
    for (final j in jornadas) {
      porPerfil.putIfAbsent('${j['profile']}', () => []).add(j);
    }
    for (final e in porPerfil.entries) {
      final f = fuenteDe(e.key);
      final suyos = ingresos.where((m) => f == null || m['c'] == f).map((m) => {'d': _dia(m['d'])!, 'a': _num(m['a'])}).toList();
      // 1) el mismo monto, cerca: primero las parejas jornada-ingreso más cercanas en fecha
      final parejas = <(Map<String, dynamic>, Map<String, Object>, int)>[];
      for (final j in e.value) {
        final d = _dia(j['date'])!;
        final a = _num(j['income']);
        for (final m in suyos) {
          final dif = (m['d'] as DateTime).difference(d).inDays;
          if (m['a'] == a && dif >= -3 && dif <= 10) parejas.add((j, m, dif.abs()));
        }
      }
      parejas.sort((x, y) => x.$3.compareTo(y.$3));
      for (final (j, m, _) in parejas) {
        final id = '${j['id']}';
        if ((falta[id] ?? 0) <= 0 || m['a'] == 0) continue;
        falta[id] = 0;
        m['a'] = 0;
      }
      if (f == null) continue; // sin fuente no se reparten pagos juntos (podrían ser de otro)
      // 2) lo que queda paga las jornadas del mes anterior al pago, de la más cercana para atrás
      for (final m in suyos) {
        var resto = m['a'] as int;
        final pago = m['d'] as DateTime;
        for (final j in e.value.reversed) {
          if (resto <= 0) break;
          final id = '${j['id']}';
          final quedan = falta[id] ?? 0;
          final dj = _dia(j['date'])!;
          if (quedan <= 0 || dj.isAfter(pago.add(const Duration(days: 3))) || dj.isBefore(pago.subtract(const Duration(days: 30)))) continue;
          final paga = quedan < resto ? quedan : resto;
          falta[id] = quedan - paga;
          resto -= paga;
        }
      }
    }
    falta.removeWhere((_, v) => v <= 0);
    return falta;
  }

  /// ¿Hay un presupuesto para esta jornada? (misma dirección o mismo cliente, hecho hasta 6 meses
  /// antes o una semana después)
  bool tienePresupuesto(Map<String, dynamic> j) {
    final d = _dia(j['date']);
    if (d == null) return true;
    final calle = _palabras('${j['location'] ?? ''}');
    var altura = '${j['altura'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');
    if (altura.isEmpty) altura = RegExp(r'\d{2,5}').firstMatch('${j['location'] ?? ''}')?.group(0) ?? '';
    final nombre = _palabras('${j['contact'] ?? ''}');
    for (final x in editor.lista) {
      final f = _dia(x.job['date']) ?? DateTime.fromMillisecondsSinceEpoch(x.creado);
      final dias = d.difference(f).inDays;
      if (dias > 183 || dias < -7) continue;
      final dir = x.client['address'] ?? '';
      // por dirección: la misma calle Y la misma altura (sin altura, solo cuenta el nombre)
      final porCalle = calle.isNotEmpty && altura.isNotEmpty && _palabras(dir).intersection(calle).isNotEmpty && RegExp('(^|[^0-9])$altura([^0-9]|\$)').hasMatch(dir);
      final porNombre = nombre.isNotEmpty && _palabras('${x.client['name'] ?? ''} ${x.client['contact'] ?? ''}').intersection(nombre).isNotEmpty;
      if (porCalle || porNombre) return true;
    }
    return false;
  }

  /// Los avisos de ahora (sin los descartados), los más nuevos primero. [conEsperando]: también
  /// los cobros que dijiste que todavía no te pagaron.
  List<Aviso> lista({DateTime? hoy, bool conEsperando = false}) {
    final h = _dia(isoDiaSerie(hoy ?? DateTime.now()))!;
    final desde = h.subtract(const Duration(days: diasAviso));
    final fuera = descartados, espera = esperando;
    final out = <Aviso>[];
    final faltan = faltantesEnGastos(hoy: h);
    final cobradas = _cobradas(desde, h);
    for (final j in cobradas.reversed) {
      final f = faltan['${j['id']}'];
      if (f != null) {
        final a = Aviso(tipo: TipoAviso.gastos, jornada: j, falta: f);
        if (!fuera.contains(a.clave) && (conEsperando || !espera.contains(a.clave))) out.add(a);
      }
    }
    for (final j in cobradas.reversed) {
      if (!esPropio('${j['profile']}') || tienePresupuesto(j)) continue;
      final a = Aviso(tipo: TipoAviso.presupuesto, jornada: j, falta: _num(j['income']));
      if (!fuera.contains(a.clave)) out.add(a);
    }
    return out;
  }

  /// Los cobros que esperás (los que marcaste «Todavía no me pagaron» y siguen sin aparecer).
  List<Aviso> esperandoCobro({DateTime? hoy}) {
    final espera = esperando;
    return lista(hoy: hoy, conEsperando: true).where((a) => espera.contains(a.clave)).toList();
  }

  // ── las acciones ──

  /// Agrega el ingreso a Gastos. Devuelve el id del movimiento.
  String anotarEnGastos(Aviso a, {required String fuente}) {
    final propio = esPropio(a.perfil);
    final pago = '${a.jornada['paymentMethod'] ?? ''}'.trim();
    final detalle = [
      if (a.lugar.isNotEmpty) a.lugar,
      if (pago.isNotEmpty) 'Pago recibido mediante ${pago.toLowerCase()}.',
    ].join('. ').replaceAll('..', '.');
    final hr = '${a.jornada['endTime'] ?? ''}';
    final id = gastos.guardarMovimiento({
      'k': 'i',
      'd': a.fecha,
      if (RegExp(r'^\d{1,2}:\d{2}$').hasMatch(hr)) 'hr': hr,
      'a': a.falta,
      't': '${propio ? 'Cobro por trabajo propio' : 'Cobro por trabajo (${a.perfil})'}${detalle.isEmpty ? '' : '\n$detalle'}',
      'c': fuente,
    });
    if (fuentesElegidas[a.perfil] != fuente) elegirFuente(a.perfil, fuente);
    _guardar({'esperando': esperando.where((c) => c != a.clave).toList()});
    return id;
  }

  /// Crea en Presupuestos uno nuevo para esa jornada (queda abierto en Presupuestos).
  Presupuesto hacerPresupuesto(Aviso a) {
    final x = editor.nuevo();
    if (a.contacto.isNotEmpty) x.client['name'] = a.contacto;
    if (a.lugar.isNotEmpty) x.client['address'] = a.lugar;
    final link = '${a.jornada['mapLink'] ?? ''}'.trim();
    if (link.isNotEmpty) x.client['mapLink'] = link;
    x.job['date'] = a.fecha;
    final tit = '${a.jornada['type'] ?? ''}'.trim();
    if (tit.isNotEmpty) x.job['title'] = tit;
    editor.cambio();
    descartar(a);
    return x;
  }
}
