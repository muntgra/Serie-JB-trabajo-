// =====================================================================================
//  AVISOS DE SERIE JB — las tres secciones se miran entre sí
// =====================================================================================
//  La gracia de tener las tres juntas: lo que anotás en una lo «ven» las otras. Hay tres avisos
//  (solo se LEEN las secciones; nada se cambia sin que toques un botón). Juntos arman la cadena
//  de un trabajo propio, de punta a punta:
//
//     PRESUPUESTO aceptado ──(3)──► JORNADA en Trabajo ──(1)──► INGRESO en Gastos
//            ▲                                │
//            └─────────────(2)────────────────┘ (cobrado sin presupuesto: hacerlo)
//
//  Ejemplo: hacés «Trabajo de luces» por $300.000 y lo marcás «Aceptado» → (3) «¿Lo anoto en
//  Trabajo?» → se abre una jornada nueva con el cliente, la dirección, la fecha, el importe y el
//  título ya puestos (la revisás: horario, forma de pago) y la guardás → (1) «¿Lo anoto en
//  Gastos?» → se agrega el ingreso en la fuente de tus trabajos propios («MIS TRABAJOS»), con la
//  fecha y hora de fin, «Cobro por trabajo propio: Trabajo de luces», la dirección y la forma de
//  pago. Cada paso lo confirmás vos; si lo hacés más tarde, queda en «Para revisar» (pantalla
//  general) y el número ámbar del menú.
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
//  3. «PRESUPUESTO ACEPTADO SIN JORNADA»: un presupuesto en estado «Aceptado» o «Terminado», con
//     importe, de los últimos [diasAviso] días (o con fecha de trabajo más adelante), para el que
//     en Trabajo no hay una jornada que coincida (misma calle y altura, o mismo cliente; desde un
//     mes antes de la fecha del presupuesto hasta 6 meses después). Botones: «Anotar en Trabajo»
//     (va a Trabajo y abre «Nueva Jornada» llena con [jornadaDesdePresupuesto]: entorno propio,
//     fecha del presupuesto —si es más adelante, queda «Pendiente»—, importe = total, cliente,
//     dirección separada en calle y altura, link del mapa, y el título en las notas; no se guarda
//     sola) y «Ya está». Al cambiar un presupuesto a «Aceptado», el marco lo pregunta en el
//     momento (cartel de abajo).
//
//  4. «GASTO DE LA JORNADA SIN ANOTAR» (dic 2026): una jornada (no «Pendiente», hasta hoy) con
//     «Gastos de la jornada» (el almuerzo, materiales…) que en Registro de Gastos no tiene su gasto.
//     Avisa aunque la jornada no tenga cobro todavía (Javier: «trabajé con mi tío, cobro el fin de
//     semana, ese día gasté en el almuerzo y no me avisó nada»). El gasto anotado desde el aviso
//     lleva «jg» = id de la jornada; también cuenta como anotado un gasto del mismo monto entre un
//     día antes y dos después. Botones: «Anotar en Gastos» (en la categoría elegida para ese
//     entorno: la primera vez pregunta cuál) y «Ya está».
//
//  5. «EL COBRO / EL GASTO CAMBIÓ» (dic 2026): el ingreso («jr») o el gasto («jg») anotado desde una
//     jornada recuerda cómo estaban la jornada y el movimiento cuando coincidían («jv» y «jm»). Si
//     después cambia uno de los dos —corregís en Gastos $60.000 por $6.000, o en Trabajo el cobro—,
//     el aviso ofrece llevar el mismo cambio al otro lado («Actualizar la jornada» / «Actualizar en
//     Gastos») o «Dejar como está». Nada se cambia solo: siempre lo confirmás vos. Mientras está
//     este aviso, esa jornada no da además «cobro sin anotar» (sería el mismo problema dos veces).
//
//  ADEMÁS, al GUARDAR una jornada con cobro (o al llegar desde el celular), si le falta su
//  ingreso en Gastos, el marco lo pregunta en el momento (lib/serie/marco.dart, «Aviso al
//  guardar»): así no se olvida.
//
//  QUÉ SE GUARDA Y CÓMO VIAJA (dic 2026). Lo que contestás («Ya está», «Todavía no me pagaron»,
//  la fuente de cada entorno) va en los datos de Registro de Gastos (Gastos.serie), como
//  elementos «s:…» de SU sincronización: lo que contestás en el celular desaparece también en la
//  PC (antes se guardaba en las preferencias de cada aparato y la PC seguía avisando):
//    «d:<clave>» {t} descartado · «w:<clave>» {t} esperando cobro · «f:<entorno>» {v: idFuente}
//  Clave del aviso: «g:<id de la jornada>» (Gastos), «p:<id de la jornada>» (Presupuestos) o
//  «t:<id del presupuesto>» (Trabajo). Lo que había en las preferencias viejas se pasa solo una
//  vez ([_migrar]). Además, el ingreso que anota «Anotar en Gastos» lleva «jr» = id de la jornada:
//  así ese cobro cuenta como anotado en cualquier aparato, aunque la fuente se llame distinto.
//
//  LO IMPORTADO NO AVISA. Al importar un respaldo (.json) de Trabajo, de Presupuestos o de Serie
//  JB, las jornadas y los presupuestos que entraron se dan por revisados: los avisos son para lo
//  que anotás a mano de ahí en adelante ([_alImportar], mira Registro.importaciones y
//  Editor.importaciones).
// =====================================================================================

import 'package:flutter/foundation.dart';

import '../gastos/datos/gastos.dart';
import '../presupuestos/datos/editor.dart';
import '../presupuestos/datos/presupuesto.dart';
import '../trabajo/datos/registro.dart';
import '../trabajo/datos/util.dart' show normalizar, pesos;
import 'marco.dart' show PrefsSerie;

/// Hasta cuántos días atrás se avisa.
const diasAviso = 45;

/// gastos: cobro de Trabajo sin anotar en Gastos · presupuesto: trabajo propio cobrado sin
/// presupuesto · trabajo: presupuesto aceptado sin jornada en Trabajo · gasto: gasto de la jornada
/// sin anotar en Gastos · cambio: el ingreso o el gasto vinculado cambió de un lado y no del otro.
enum TipoAviso { gastos, presupuesto, trabajo, gasto, cambio }

/// Aviso «cambio»: qué cambió y qué se propone.
class CambioVinculo {
  CambioVinculo({required this.mov, required this.ingreso, required this.enGastos, required this.enTrabajoAhora, required this.enGastosAhora, required this.propuesto});
  /// Id del movimiento de Gastos vinculado.
  final String mov;
  /// true: el cobro (ingreso «jr») · false: el gasto de la jornada («jg»).
  final bool ingreso;
  /// true: el cambio se hizo en Gastos (se propone actualizar la jornada) · false: en Trabajo (se
  /// propone actualizar el movimiento de Gastos).
  final bool enGastos;
  /// Lo que dice hoy la jornada (cobro o gastos) y lo que dice hoy el movimiento.
  final int enTrabajoAhora, enGastosAhora;
  /// El nuevo valor para el lado que se actualizaría (la jornada si [enGastos], si no el movimiento).
  final int propuesto;
  /// El valor de ese lado antes de actualizar.
  int get antes => enGastos ? enTrabajoAhora : enGastosAhora;
}

class Aviso {
  Aviso({required this.tipo, required this.jornada, required this.falta, this.presupuesto, this.cambio});
  final TipoAviso tipo;
  /// La jornada de Trabajo (avisos gastos / presupuesto). En el aviso «trabajo» es la jornada que
  /// se ARMARÍA con el presupuesto ([AvisosSerie.jornadaDesdePresupuesto]), sin guardar.
  final Map<String, dynamic> jornada;
  /// Gastos: lo que falta anotar (puede ser una parte del cobro). Presupuesto / trabajo: el cobro.
  final int falta;
  /// Aviso «trabajo»: el presupuesto aceptado.
  final Presupuesto? presupuesto;
  /// Aviso «cambio»: qué cambió.
  final CambioVinculo? cambio;

  String get id => tipo == TipoAviso.trabajo ? presupuesto!.id : '${jornada['id']}';
  String get clave => switch (tipo) {
        TipoAviso.gastos => 'g:$id',
        TipoAviso.presupuesto => 'p:$id',
        TipoAviso.trabajo => 't:$id',
        TipoAviso.gasto => 'e:$id',
        TipoAviso.cambio => 'x:${cambio!.mov}',
      };
  /// Gastos de la jornada (aviso «gasto»).
  int get gastoJornada => _num(jornada['expense']);
  /// Título del trabajo del presupuesto («Trabajo de luces»), si hay.
  String get titulo => '${presupuesto?.job['title'] ?? ''}'.trim();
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
  AvisosSerie({required this.registro, required this.gastos, required this.editor, required this.prefs}) {
    _modelos.addListener(_olvidar);
    _migrar();
    _vincularViejos();
    _huellasJ = _firmasJornadas();
    _huellasP = _firmasPresupuestos();
    _impR = registro.importaciones;
    _impE = editor.importaciones;
    registro.addListener(_alImportar);
    editor.addListener(_alImportar);
  }
  final Registro registro;
  final Gastos gastos;
  final Editor editor;
  final PrefsSerie prefs;

  // RENDIMIENTO: [lista] la piden a la vez la pantalla general, el número del menú ☰ y el cartel;
  // se calcula UNA vez y se guarda hasta que cambie algo en una sección o en lo guardado acá
  // (o cambie el día). Sin esto se recalculaba varias veces por cada letra escrita.
  late final Listenable _modelos = Listenable.merge([registro, gastos, editor]);
  final _cache = <String, List<Aviso>>{};
  // (y AVISA: si lo que llega del otro aparato contesta un aviso —el ingreso anotado en Gastos,
  //  un «Ya está»—, el cartel de abajo y «Para revisar» lo sacan en el momento. Antes solo se
  //  borraba la cuenta guardada y el cartel quedaba en pantalla en el otro aparato)
  void _olvidar() {
    _cache.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _modelos.removeListener(_olvidar);
    registro.removeListener(_alImportar);
    editor.removeListener(_alImportar);
    super.dispose();
  }

  // ── lo guardado (en Gastos.serie: viaja con la sincronización) ──
  static int get _ahora => DateTime.now().millisecondsSinceEpoch;
  Set<String> _con(String pre) => {for (final k in gastos.serie.keys) if (k.startsWith(pre)) k.substring(pre.length)};
  Set<String> get descartados => _con('d:');
  Set<String> get esperando => _con('w:');
  Map<String, String> get fuentesElegidas => {
        for (final e in gastos.serie.entries)
          if (e.key.startsWith('f:') && e.value['v'] is String) e.key.substring(2): e.value['v'] as String,
      };

  void _poner(Map<String, Map<String, dynamic>?> cambios) {
    gastos.ponerSerieVarias(cambios);
    _olvidar();
  }

  void descartar(Aviso a) => descartarVarios([a.clave]);

  /// «Ya está» para varios avisos juntos (lo importado: un solo guardado).
  void descartarVarios(Iterable<String> claves) {
    final t = _ahora;
    _poner({
      for (final c in claves) ...{'d:$c': {'t': t}, 'w:$c': null},
    });
  }

  /// «Marcar todo como revisado» (pantalla general): todos los avisos de ahora pasan a «Ya está»
  /// de una sola vez. Devuelve sus claves, para «Deshacer» ([volverAAvisar]). No toca los de
  /// «Esperando cobro» (esos los marcaste a propósito).
  List<String> descartarTodo({DateTime? hoy}) {
    final claves = [for (final a in lista(hoy: hoy)) a.clave];
    if (claves.isNotEmpty) descartarVarios(claves);
    return claves;
  }

  /// Deshace un «Ya está» (vuelven a avisar).
  void volverAAvisar(Iterable<String> claves) => _poner({for (final c in claves) 'd:$c': null});

  void esperarCobro(Aviso a) => _poner({'w:${a.clave}': {'t': _ahora}});

  void elegirFuente(String perfil, String idFuente) => _poner({'f:$perfil': {'v': idFuente}});

  /// Pasa lo que estaba en las preferencias de este aparato (versiones anteriores) a Gastos, una
  /// sola vez, y olvida las respuestas de hace más de un año (ya no pueden volver a avisar).
  void _migrar() {
    final viejo = prefs.avisos;
    final cambios = <String, Map<String, dynamic>?>{};
    if (viejo.isNotEmpty) {
      final t = _ahora;
      for (final c in (viejo['descartados'] as List?) ?? const []) {
        if (!gastos.serie.containsKey('d:$c')) cambios['d:$c'] = {'t': t};
      }
      for (final c in (viejo['esperando'] as List?) ?? const []) {
        if (!gastos.serie.containsKey('w:$c') && !gastos.serie.containsKey('d:$c')) cambios['w:$c'] = {'t': t};
      }
      ((viejo['fuentes'] as Map?) ?? const {}).forEach((k, v) {
        if (!gastos.serie.containsKey('f:$k')) cambios['f:$k'] = {'v': '$v'};
      });
    }
    final limite = _ahora - 400 * 86400000;
    for (final e in gastos.serie.entries) {
      final t = e.value['t'];
      if ((e.key.startsWith('d:') || e.key.startsWith('w:')) && t is num && t < limite) cambios[e.key] = null;
    }
    if (cambios.isNotEmpty) gastos.ponerSerieVarias(cambios);
    if (viejo.isNotEmpty) prefs.avisos = {};
  }

  /// Los ingresos anotados desde un aviso ANTES de dic 2026 no tienen «jv» / «jm» (cómo estaban la
  /// jornada y el movimiento cuando coincidían): se les pone lo de ahora, una sola vez, para que
  /// desde acá en adelante se note si uno de los dos cambia.
  void _vincularViejos() {
    final cambios = <String, Map<String, dynamic>>{};
    for (final m in gastos.entries) {
      final jid = m['k'] == 'i' ? m['jr'] : (m['k'] == 'g' ? m['jg'] : null);
      if (jid is! String || (m['jv'] is num && m['jm'] is num)) continue;
      final j = registro.jornadas[jid];
      if (j == null) continue;
      cambios['${m['id']}'] = {'jv': m['k'] == 'i' ? _num(j['income']) : _num(j['expense']), 'jm': _num(m['a'])};
    }
    if (cambios.isNotEmpty) gastos.ajustarMovimientos(cambios);
  }

  // ── lo importado no avisa ──

  late Map<String, String> _huellasJ, _huellasP;
  late int _impR, _impE;
  Map<String, String> _firmasJornadas() => {for (final j in registro.jornadas.values) '${j['id']}': '${j['income']}|${j['expense']}|${j['date']}|${j['status']}|${j['noCharge']}|${j['profile']}|${j['location']}|${j['contact']}'};
  Map<String, String> _firmasPresupuestos() => {for (final x in editor.lista) x.id: '${x.estado}|${x.total}|${x.modificado}'};

  /// Cada cambio en Trabajo o Presupuestos: si fue una IMPORTACIÓN, lo que entró (nuevo o
  /// cambiado) se da por revisado. Si fue un cambio a mano, solo se actualiza la foto.
  void _alImportar() {
    final nuevasJ = _firmasJornadas(), nuevasP = _firmasPresupuestos();
    final importoR = registro.importaciones != _impR, importoE = editor.importaciones != _impE;
    _impR = registro.importaciones;
    _impE = editor.importaciones;
    if (importoR || importoE) {
      final ids = <String>{
        if (importoR)
          for (final e in nuevasJ.entries)
            if (_huellasJ[e.key] != e.value) e.key,
        if (importoE)
          for (final e in nuevasP.entries)
            if (_huellasP[e.key] != e.value) e.key,
      };
      if (ids.isNotEmpty) {
        _olvidar();
        final claves = [for (final a in _calcular(_dia(isoDiaSerie(DateTime.now()))!, true)) if (ids.contains(a.id)) a.clave];
        if (claves.isNotEmpty) {
          _huellasJ = nuevasJ;
          _huellasP = nuevasP;
          descartarVarios(claves);
          return;
        }
      }
    }
    _huellasJ = nuevasJ;
    _huellasP = nuevasP;
  }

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

  /// La CATEGORÍA de gasto de Gastos para los «gastos de la jornada» de un entorno: la elegida
  /// (guardada como «fg:<entorno>», viaja con la sincronización). null si todavía no se eligió.
  String? categoriaGastoDe(String perfil) {
    final v = gastos.serie['fg:$perfil']?['v'];
    return v is String && gastos.cats.any((c) => c['id'] == v) ? v : null;
  }

  String nombreCategoria(String? id) => '${gastos.cats.where((c) => c['id'] == id).firstOrNull?['name'] ?? ''}';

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
    // 0) lo anotado desde un aviso lleva el id de su jornada («jr»): cubre esa jornada directo,
    //    en cualquier aparato y con cualquier fuente; ese ingreso no se reparte a otras.
    final usados = <String>{};
    for (final m in gastos.entries) {
      final jr = m['jr'];
      if (m['k'] != 'i' || jr is! String) continue;
      usados.add('${m['id']}');
      if (falta.containsKey(jr)) falta[jr] = (falta[jr]! - _num(m['a'])).clamp(0, 1 << 40);
    }
    ingresos.removeWhere((m) => usados.contains('${m['id']}'));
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

  /// Gastos de jornada sin anotar en Gastos (id de la jornada → lo que falta). Cuentan las jornadas
  /// que no están «Pendiente», de los últimos [diasAviso] días hasta hoy, con gastos > 0, desde que
  /// se empezó a usar Gastos. Cubre: el gasto anotado desde el aviso («jg») y, si no hay, un gasto
  /// del mismo monto entre un día antes y dos después (anotado a mano; cada gasto cubre una sola).
  Map<String, int> gastosSinAnotar({DateTime? hoy}) {
    final h = _dia(isoDiaSerie(hoy ?? DateTime.now()))!;
    final desde = h.subtract(const Duration(days: diasAviso));
    final primero = gastos.entries.map((e) => _dia(e['d'])).whereType<DateTime>().fold<DateTime?>(null, (m, d) => m == null || d.isBefore(m) ? d : m);
    if (primero == null) return {};
    final inicio = primero.isAfter(desde) ? primero : desde;
    final vinculado = <String, int>{};
    for (final m in gastos.entries) {
      final jg = m['jg'];
      if (m['k'] == 'g' && jg is String) vinculado[jg] = (vinculado[jg] ?? 0) + _num(m['a']);
    }
    final sueltos = gastos.entries.where((m) => m['k'] == 'g' && m['jg'] is! String).toList();
    final usados = <String>{};
    final out = <String, int>{};
    final js = registro.jornadas.values.where((j) {
      if (_num(j['expense']) <= 0 || '${j['status'] ?? 'Finalizado'}' == 'Pendiente') return false;
      final d = _dia(j['date']);
      return d != null && !d.isBefore(inicio) && !d.isAfter(h);
    }).toList()
      ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    for (final j in js) {
      final id = '${j['id']}';
      final g = _num(j['expense']);
      if (vinculado.containsKey(id)) {
        // (anotado desde el aviso: si después cambió de un lado, lo dice el aviso «cambio»)
        continue;
      }
      final d = _dia(j['date'])!;
      final igual = sueltos.where((m) {
        if (usados.contains('${m['id']}') || _num(m['a']) != g) return false;
        final dm = _dia(m['d']);
        if (dm == null) return false;
        final dif = dm.difference(d).inDays;
        return dif >= -1 && dif <= 2;
      }).firstOrNull;
      if (igual != null) {
        usados.add('${igual['id']}');
        continue;
      }
      out[id] = g;
    }
    return out;
  }

  /// Ingresos y gastos vinculados con una jornada que cambiaron de un solo lado (aviso «cambio»).
  List<Aviso> cambios() {
    final out = <Aviso>[];
    for (final m in gastos.entries) {
      final ingreso = m['k'] == 'i';
      final jid = ingreso ? m['jr'] : (m['k'] == 'g' ? m['jg'] : null);
      if (jid is! String) continue;
      final jv = m['jv'], jm = m['jm'];
      if (jv is! num || jm is! num) continue;
      final j = registro.jornadas[jid];
      if (j == null) continue; // (jornada borrada: no hay a qué llevar el cambio)
      final valor = ingreso ? _num(j['income']) : _num(j['expense']);
      final a = _num(m['a']);
      CambioVinculo? c;
      if (a != jm.round()) {
        // se cambió en Gastos → la jornada sube o baja lo mismo
        c = CambioVinculo(mov: '${m['id']}', ingreso: ingreso, enGastos: true, enTrabajoAhora: valor, enGastosAhora: a, propuesto: (valor + a - jm.round()).clamp(0, 1 << 40));
      } else if (valor != jv.round()) {
        // se cambió en Trabajo → el movimiento sube o baja lo mismo (si queda en 0, no se propone)
        final p = a + valor - jv.round();
        if (p > 0) c = CambioVinculo(mov: '${m['id']}', ingreso: ingreso, enGastos: false, enTrabajoAhora: valor, enGastosAhora: a, propuesto: p);
      }
      if (c != null && c.propuesto != c.antes) out.add(Aviso(tipo: TipoAviso.cambio, jornada: j, falta: c.propuesto, cambio: c));
    }
    return out;
  }

  /// ¿Hay un presupuesto para esta jornada? (misma dirección o mismo cliente, hecho hasta 6 meses
  /// antes o una semana después)
  bool tienePresupuesto(Map<String, dynamic> j) => _dia(j['date']) == null || presupuestoDe(j) != null;

  /// El presupuesto de esta jornada (el más cercano en fecha; los aceptados / terminados primero).
  Presupuesto? presupuestoDe(Map<String, dynamic> j) {
    // (la jornada que se anotó desde un presupuesto lo recuerda: ese, sin adivinar)
    final pid = j['presupuesto'];
    if (pid is String && pid.isNotEmpty) {
      for (final x in editor.lista) {
        if (x.id == pid) return x;
      }
    }
    final d = _dia(j['date']);
    if (d == null) return null;
    Presupuesto? mejor;
    var puntos = -1 << 30;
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
      if (!porCalle && !porNombre) continue;
      final p = (x.estado == 'aceptado' || x.estado == 'terminado' ? 1000 : 0) + (porCalle ? 500 : 0) - dias.abs();
      if (p > puntos) {
        puntos = p;
        mejor = x;
      }
    }
    return mejor;
  }

  /// ¿Coinciden la dirección («Calle 1234») o el cliente de un presupuesto con una jornada?
  bool _coincide(Presupuesto x, Map<String, dynamic> j) {
    final dir = '${x.client['address'] ?? ''}';
    final calleP = _palabras(dir.replaceAll(RegExp(r'\d'), ' '));
    final alturaP = RegExp(r'\d{2,5}').firstMatch(dir)?.group(0) ?? '';
    final dests = [j, ...((j['destinations'] as List?) ?? const []).whereType<Map>()];
    for (final dj in dests) {
      final calle = _palabras('${dj['location'] ?? ''}'.replaceAll(RegExp(r'\d'), ' '));
      var altura = '${dj['altura'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');
      if (altura.isEmpty) altura = RegExp(r'\d{2,5}').firstMatch('${dj['location'] ?? ''}')?.group(0) ?? '';
      if (calle.isNotEmpty && alturaP.isNotEmpty && altura == alturaP && calle.intersection(calleP).isNotEmpty) return true;
    }
    // por cliente: dos palabras en común («Juan Pérez» ≠ «Juan Gómez»), o la única que tenga
    final cliente = _palabras('${x.client['name'] ?? ''}');
    if (cliente.isEmpty) return false;
    final hacen = cliente.length < 2 ? 1 : 2;
    for (final dj in dests) {
      final c = _palabras('${dj['contact'] ?? ''}');
      if (c.intersection(cliente).length >= (c.length < 2 ? 1 : hacen)) return true;
    }
    return false;
  }

  /// ¿Ya hay en Trabajo una jornada para este presupuesto? (desde un mes antes de su fecha hasta
  /// 6 meses después; cualquier entorno)
  bool tieneJornada(Presupuesto x) {
    if (registro.jornadas.values.any((j) => j['presupuesto'] == x.id)) return true;
    final f = fechaDe(x);
    for (final j in registro.jornadas.values) {
      final d = _dia(j['date']);
      if (d == null) continue;
      final dias = d.difference(f).inDays;
      if (dias < -31 || dias > 183) continue;
      if (_coincide(x, j)) return true;
    }
    return false;
  }

  /// Fecha de un presupuesto: la del trabajo, o el día en que se hizo.
  DateTime fechaDe(Presupuesto x) {
    final c = DateTime.fromMillisecondsSinceEpoch(x.creado);
    return _dia(x.job['date']) ?? DateTime(c.year, c.month, c.day);
  }

  /// ¿Cuenta como aceptado? (Aceptado o Terminado, con importe)
  static bool aceptado(Presupuesto x) => (x.estado == 'aceptado' || x.estado == 'terminado') && x.total.round() > 0;

  /// El entorno de Trabajo para lo propio: el primero con «propio» en el nombre (o el primero).
  String get entornoPropio => registro.entornos.keys.firstWhere(esPropio, orElse: () => registro.entornos.keys.isEmpty ? 'Trabajos Propios' : registro.entornos.keys.first);

  /// La jornada que se arma con un presupuesto aceptado (para abrir «Nueva Jornada» ya llena; el
  /// formato es el mismo que el de la IA de Trabajo, así lo llena el mismo código). La dirección
  /// «Calle 1234» se separa en calle y altura; el título va en las notas (la jornada no tiene
  /// título). La hora y la forma de pago quedan para completar.
  Map<String, dynamic> jornadaDesdePresupuesto(Presupuesto x, {DateTime? hoy}) {
    final h = _dia(isoDiaSerie(hoy ?? DateTime.now()))!;
    final f = fechaDe(x);
    final dir = '${x.client['address'] ?? ''}'.trim();
    final m = RegExp(r'^(.*?)[\s,]+(\d{1,5})\b(.*)$').firstMatch(dir);
    final calle = m == null ? dir : '${m.group(1)}${m.group(3)!.trim().isEmpty ? '' : ' ${m.group(3)!.trim()}'}'.trim();
    final altura = m?.group(2) ?? '';
    final cliente = '${x.client['name'] ?? ''}'.trim();
    final titulo = '${x.job['title'] ?? ''}'.trim();
    String esc(String t) => t.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
    final nota = [
      if (titulo.isNotEmpty) '<p><b>${esc(titulo)}</b></p>',
      '<p>Presupuesto aceptado por ${esc(_plata(x.total.round()))}.</p>',
    ].join();
    return {
      'profile': entornoPropio,
      'date': isoDiaSerie(f),
      'status': f.isAfter(h) ? 'Pendiente' : 'Finalizado',
      'startTime': '',
      'endTime': '',
      'income': x.total.round(),
      'expense': 0,
      'noCharge': false,
      'description': nota,
      'location': calle,
      'altura': altura,
      'contact': cliente,
      'destinations': [
        {
          'location': calle,
          'altura': altura,
          'mapLink': '${x.client['mapLink'] ?? ''}'.trim(),
          'contact': cliente,
          'type': '',
          'startTime': '',
          'endTime': '',
          'description': '',
        },
      ],
      'warns': const <String>[],
      // (vínculo con su presupuesto: el bloque «Relacionado» de los dos —lib/serie/vinculos.dart—)
      'presupuesto': x.id,
      // (el cartel de arriba del formulario: de dónde salió)
      'origen': 'Completada con el presupuesto${titulo.isEmpty ? '' : ' «$titulo»'}. Revisá el horario y la forma de pago, y apretá «Guardar Jornada».',
    };
  }

  /// Avisos «presupuesto aceptado sin jornada» (los más nuevos primero).
  List<Aviso> aceptadosSinJornada({DateTime? hoy}) {
    final h = _dia(isoDiaSerie(hoy ?? DateTime.now()))!;
    final desde = h.subtract(const Duration(days: diasAviso));
    final out = <(DateTime, Aviso)>[];
    for (final x in editor.lista) {
      if (!aceptado(x)) continue;
      final f = fechaDe(x);
      final mod = DateTime.fromMillisecondsSinceEpoch(x.modificado);
      if (f.isBefore(desde) && mod.isBefore(desde)) continue;
      if (tieneJornada(x)) continue;
      out.add((f, Aviso(tipo: TipoAviso.trabajo, jornada: jornadaDesdePresupuesto(x, hoy: h), falta: x.total.round(), presupuesto: x)));
    }
    out.sort((a, b) => b.$1.compareTo(a.$1));
    return [for (final e in out) e.$2];
  }

  /// Los avisos de ahora (sin los descartados), los más nuevos primero. [conEsperando]: también
  /// los cobros que dijiste que todavía no te pagaron.
  List<Aviso> lista({DateTime? hoy, bool conEsperando = false}) {
    final h = _dia(isoDiaSerie(hoy ?? DateTime.now()))!;
    final k = '${isoDiaSerie(h)}|$conEsperando';
    return _cache[k] ??= List.unmodifiable(_calcular(h, conEsperando));
  }

  List<Aviso> _calcular(DateTime h, bool conEsperando) {
    final desde = h.subtract(const Duration(days: diasAviso));
    final fuera = descartados, espera = esperando;
    final out = <Aviso>[];
    final cambiados = cambios();
    final conCambioCobro = {for (final a in cambiados) if (a.cambio!.ingreso) a.id};
    for (final a in cambiados) {
      if (!fuera.contains(a.clave)) out.add(a);
    }
    final faltan = faltantesEnGastos(hoy: h);
    final cobradas = _cobradas(desde, h);
    for (final j in cobradas.reversed) {
      final f = faltan['${j['id']}'];
      if (f != null && !conCambioCobro.contains('${j['id']}')) {
        final a = Aviso(tipo: TipoAviso.gastos, jornada: j, falta: f);
        if (!fuera.contains(a.clave) && (conEsperando || !espera.contains(a.clave))) out.add(a);
      }
    }
    final sinGasto = gastosSinAnotar(hoy: h);
    final jornadasGasto = [for (final id in sinGasto.keys) if (registro.jornadas[id] != null) registro.jornadas[id]!]
      ..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
    for (final j in jornadasGasto) {
      final a = Aviso(tipo: TipoAviso.gasto, jornada: j, falta: sinGasto['${j['id']}']!);
      if (!fuera.contains(a.clave)) out.add(a);
    }
    for (final j in cobradas.reversed) {
      if (!esPropio('${j['profile']}') || tienePresupuesto(j)) continue;
      final a = Aviso(tipo: TipoAviso.presupuesto, jornada: j, falta: _num(j['income']));
      if (!fuera.contains(a.clave)) out.add(a);
    }
    for (final a in aceptadosSinJornada(hoy: h)) {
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
  /// [fecha] y [hora]: CUÁNDO llegó el cobro (dic 2026: se pregunta al anotarlo —«Ahora», «Cuando
  /// terminó el trabajo» u otra—, porque a veces pagan horas o días después y el ingreso quedaba
  /// en el día y la hora de la jornada, difícil de encontrar). Sin ellas: el día y la hora en que
  /// terminó la jornada. El vínculo con la jornada va por su id («jr»): cambiar después la fecha o
  /// la hora del ingreso en Gastos no lo rompe.
  String anotarEnGastos(Aviso a, {required String fuente, String? fecha, String? hora}) {
    final propio = esPropio(a.perfil);
    final pago = textoPagoGastos(a.jornada);
    final detalle = [
      if (a.lugar.isNotEmpty) a.lugar,
      if (pago.isNotEmpty) pago,
    ].join('. ').replaceAll('..', '.');
    final hr = hora ?? '${a.jornada['endTime'] ?? ''}';
    // trabajo propio con su presupuesto: el título del presupuesto en la descripción
    // («Cobro por trabajo propio: Trabajo de luces»)
    final titulo = propio ? '${presupuestoDe(a.jornada)?.job['title'] ?? ''}'.trim() : '';
    final id = gastos.guardarMovimiento({
      'k': 'i',
      'd': fecha != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(fecha) ? fecha : a.fecha,
      if (RegExp(r'^\d{1,2}:\d{2}$').hasMatch(hr)) 'hr': hr,
      'a': a.falta,
      't': '${propio ? 'Cobro por trabajo propio${titulo.isEmpty ? '' : ': $titulo'}' : 'Cobro por trabajo (${a.perfil})'}${detalle.isEmpty ? '' : '\n$detalle'}',
      'c': fuente,
      'jr': '${a.jornada['id']}',
      // (cómo estaban la jornada y el movimiento al anotarlo: si después cambia uno, aviso «cambio»)
      'jv': a.cobro,
      'jm': a.falta,
    });
    _poner({
      if (fuentesElegidas[a.perfil] != fuente) 'f:${a.perfil}': {'v': fuente},
      'w:${a.clave}': null,
    });
    return id;
  }

  /// Aviso «gasto»: agrega el gasto de la jornada a Gastos, en [categoria]. Devuelve su id.
  String anotarGasto(Aviso a, {required String categoria}) {
    final hr = '${a.jornada['endTime'] ?? ''}';
    final detalle = [if (a.lugar.isNotEmpty) a.lugar, if (a.contacto.isNotEmpty) a.contacto].join(' · ');
    final id = gastos.guardarMovimiento({
      'k': 'g',
      'd': a.fecha,
      if (RegExp(r'^\d{1,2}:\d{2}$').hasMatch(hr)) 'hr': hr,
      'a': a.falta,
      't': 'Gastos de la jornada (${a.perfil})${detalle.isEmpty ? '' : '\n$detalle'}',
      'c': categoria,
      'jg': '${a.jornada['id']}',
      'jv': a.gastoJornada,
      'jm': a.falta,
    });
    if (categoriaGastoDe(a.perfil) != categoria) _poner({'fg:${a.perfil}': {'v': categoria}});
    return id;
  }

  /// Aviso «cambio» → «Actualizar…»: lleva el cambio al otro lado (la jornada si se cambió en
  /// Gastos; el movimiento si se cambió en Trabajo) y deja anotado que ahora coinciden. Devuelve
  /// cómo deshacerlo.
  VoidCallback? aplicarCambio(Aviso a) {
    final c = a.cambio!;
    final m = gastos.entries.where((e) => e['id'] == c.mov).firstOrNull;
    final j = registro.jornadas[a.id];
    if (m == null || j == null) return null;
    final antesMov = {'a': m['a'], 'jv': m['jv'], 'jm': m['jm']};
    final antesJornada = Map<String, dynamic>.from(j);
    final campo = c.ingreso ? 'income' : 'expense';
    if (c.enGastos) {
      registro.guardarJornada({...j, campo: c.propuesto, 'updatedAt': DateTime.now().millisecondsSinceEpoch});
      gastos.ajustarMovimientos({c.mov: {'jv': c.propuesto, 'jm': c.enGastosAhora}});
    } else {
      gastos.ajustarMovimientos({c.mov: {'a': c.propuesto, 'jv': c.enTrabajoAhora, 'jm': c.propuesto}});
    }
    _olvidar();
    return () {
      if (c.enGastos) registro.guardarJornada(antesJornada);
      gastos.ajustarMovimientos({c.mov: antesMov});
      _olvidar();
    };
  }

  /// Aviso «cambio» → «Dejar como está»: los dos quedan distintos a propósito (por ejemplo, la
  /// jornada se cobró una parte); no vuelve a avisar hasta que cambie algo de nuevo.
  void dejarComoEsta(Aviso a) {
    final c = a.cambio!;
    gastos.ajustarMovimientos({c.mov: {'jv': c.enTrabajoAhora, 'jm': c.enGastosAhora}});
    _olvidar();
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

/// «$300.000»
String _plata(int n) => '\$${n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';

/// La forma de pago de una jornada para la descripción del ingreso en Gastos: «Pago recibido
/// mediante transferencia.» o, si fue mixto, «Pago mixto: $50.000 en efectivo y $50.000 por
/// transferencia.». Vacío si no se anotó.
String textoPagoGastos(Map j) {
  final pago = '${j['paymentMethod'] ?? ''}'.trim();
  if (pago.isEmpty) return '';
  if (pago == 'Mixto') {
    final ef = _num(j['pagoEfectivo']), tr = _num(j['pagoTransferencia']);
    if (ef > 0 || tr > 0) return 'Pago mixto: ${pesos(ef)} en efectivo y ${pesos(tr)} por transferencia.';
    return 'Pago mixto (efectivo y transferencia).';
  }
  return 'Pago recibido mediante ${pago.toLowerCase()}.';
}
