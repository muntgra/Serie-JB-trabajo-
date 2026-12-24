// =====================================================================================
//  GASTOS — los datos, las consultas y el guardado automático (el «S» y el «V» del HTML)
// =====================================================================================
//  DATOS (igual que el HTML original, mismo .json):
//    cats     [{id, name, color}]  categorías de GASTO
//    srcs     [{id, name, color}]  fuentes de INGRESO
//    entries  [{id, k:'g'|'i', d:'AAAA-MM-DD', a:número, t:texto, h?:HTML con formato,
//               hr?:'HH:MM' (hora opcional), c:id de la categoría/fuente}]
//    customYears (años agregados a mano), themeMode, savedAt (ms)
//  TEMA: es de ESTE aparato (preferencias.json, clave «tema»), NO de los datos. Arranca en
//  «auto» (por la hora). El themeMode del archivo se escribe solo por compatibilidad con el HTML
//  y se IGNORA al abrir y al importar (un respaldo del HTML traía «dark» y dejaba la app fija en
//  oscuro).
//  VISTA (lo que se está mirando; no viaja en el respaldo): año, mes (0 = todo el año),
//    búsqueda, filtro de la dona (categoría/fuente), pestaña del celular, tarjeta ampliada, orden.
//
//  REGLAS QUE NO SE DEBEN ROMPER
//    · TODO cambio de datos termina en marcarCambio(): avisa a la pantalla y guarda solo
//      (600 ms después del último cambio; al cerrar o minimizar se guarda en el momento).
//    · Los movimientos guardan el ID de la categoría/fuente, no el nombre: renombrar no rompe nada.
//    · Una categoría/fuente con movimientos se borra pasando antes esos movimientos a otra, y
//      siempre tiene que quedar al menos una.
//    · Nunca se pierde un movimiento que vino en el archivo: si alguno no se entiende (dato
//      raro), queda guardado tal cual en el archivo aunque no se muestre.
//
//  SINCRONIZACIÓN PC ↔ CELULAR (lib/datos/red.dart y sincro.dart; la misma del Registro de
//  Trabajo): cada movimiento, categoría, fuente y año agregado es un «elemento» con su clave
//  (m:id, g:id, i:id, a:año). [marcas] anota cuándo cambió cada uno y [borrados] lo que se borró
//  (con su hora, y los MOVIMIENTOS con cómo eran: es la PAPELERA, y es lo que evita que algo borrado
//  «resucite» al sincronizar). Viajan en gastos.json en la clave «sync», que el
//  respaldo exportado NO lleva. El tema y lo que se está mirando son de cada aparato.
// =====================================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'almacen.dart';
import 'respaldo.dart';
import 'util.dart';

/// Categorías y fuentes de un registro nuevo (vacío). Genéricas: cada uno crea las suyas.
const categoriasIniciales = [('COMIDA', '#f97316'), ('TRANSPORTE', '#0ea5e9'), ('SERVICIOS', '#8b5cf6'), ('SALIDAS', '#ec4899'), ('CASA', '#84cc16'), ('SALUD', '#14b8a6'), ('REGALOS', '#ef4444'), ('VARIOS', '#94a3b8')];
const fuentesIniciales = [('SUELDO', '#10b981'), ('TRABAJOS', '#3b82f6'), ('OTROS', '#eab308')];

typedef Mov = Map<String, dynamic>;

class Totales {
  const Totales(this.g, this.i);
  final double g, i;
  double get saldo => i - g;
}

class Grupo {
  Grupo(this.id, this.name, this.color);
  final String id, name, color;
  double total = 0;
  int n = 0;
}

class Gastos extends ChangeNotifier {
  Gastos({this.almacen});

  final Almacen? almacen;

  // ── Datos ──
  List<Map<String, dynamic>> cats = [], srcs = [];
  List<Mov> entries = [];
  List<int> customYears = [];
  String modoTema = 'auto';
  int savedAt = 0;
  /// Qué lleva el prompt de la IA (como en Registro de Trabajo): 'listas' = categorías y fuentes;
  /// 'recientes' = lo cargado en los últimos días (para seguir en un chat nuevo sin repetir). Es
  /// de ESTE aparato (preferencias.json, clave «iaPrompt»), como el tema: no va en los datos.
  Map<String, bool> iaOpciones = {'listas': true, 'recientes': false};
  /// Movimientos del archivo que no se entienden: no se muestran, pero se vuelven a guardar tal cual.
  List<dynamic> _raros = [];
  /// SERIE JB — lo que contestaste en «Para revisar» (lib/serie/avisos_serie.dart): «Ya está»,
  /// «Todavía no me pagaron» y la fuente de cada entorno. Va ACÁ (en los datos de Gastos, como
  /// elementos «s:…» de la sincronización) y no en las preferencias del aparato para que viaje
  /// con la sincronización: lo que contestás en el celular deja de aparecer en la PC y al revés.
  /// clave → valor chico (ver AvisosSerie: «d:…» descartado, «w:…» esperando, «f:…» fuente).
  Map<String, Map<String, dynamic>> serie = {};
  /// Aviso al abrir (archivo dañado y se abrió una copia).
  String? avisoInicio;

  // ── Vista (V) ──
  int year = DateTime.now().year;
  int month = DateTime.now().month; // 0 = todo el año
  String q = '';
  String? catFilter, srcFilter;
  String tab = 'g';
  String? exp; // tarjeta ampliada: 'sum-g' | 'sum-i' | 'list-g' | 'list-i'
  final sort = {'g': 'd', 'i': 'd'}; // 'd' fecha, 'a' monto
  final last = <String, String?>{'g': null, 'i': null}; // última categoría/fuente elegida

  // ── Marcas de la sincronización (ver el comentario de arriba) ──
  Map<String, int> marcas = {};
  Map<String, Map<String, dynamic>> borrados = {};
  List<Map<String, dynamic>> historial = [];
  Map<String, String> _huellas = {}; // cómo era cada elemento la última vez que se miró
  static const diasBorrados = 180, maxHistorial = 60;
  /// Reloj de las marcas (las pruebas lo reemplazan para controlar el orden de los cambios).
  static int Function() reloj = () => DateTime.now().millisecondsSinceEpoch;

  // ── Guardado ──
  bool sucio = false;
  String? errorGuardado;
  Timer? _timer;
  Future<void>? _enCurso;
  int _cambios = 0;

  // ===================================================================================
  //  ABRIR
  // ===================================================================================

  /// Abre lo que haya en el aparato (o un registro nuevo, vacío).
  void abrir() {
    final a = almacen;
    if (a == null) {
      cargar(null);
      return;
    }
    final (d, aviso) = a.leer();
    avisoInicio = aviso;
    final tm = a.leerPrefs()['tema'];
    modoTema = (tm == 'light' || tm == 'dark') ? tm as String : 'auto';
    final ia = a.leerPrefs()['iaPrompt'];
    iaOpciones = {'listas': !(ia is Map && ia['listas'] == false), 'recientes': ia is Map && ia['recientes'] == true};
    cargar(d);
    // período inicial: si no hay nada del año actual, el último mes con datos
    if (entries.isNotEmpty && !entries.any((e) => (e['d'] as String).startsWith('$year-'))) {
      final ultimo = entries.map((e) => e['d'] as String).reduce((x, y) => x.compareTo(y) >= 0 ? x : y);
      year = int.parse(ultimo.substring(0, 4));
      month = int.parse(ultimo.substring(5, 7));
    }
  }

  /// Carga datos (del archivo). null → registro virgen con las categorías iniciales.
  void cargar(Map<String, dynamic>? d) {
    if (d == null) {
      cats = [for (var i = 0; i < categoriasIniciales.length; i++) {'id': 'c$i', 'name': categoriasIniciales[i].$1, 'color': categoriasIniciales[i].$2}];
      srcs = [for (var i = 0; i < fuentesIniciales.length; i++) {'id': 's$i', 'name': fuentesIniciales[i].$1, 'color': fuentesIniciales[i].$2}];
      entries = [];
      customYears = [];
      _raros = [];
      serie = {};
      savedAt = 0;
      marcas = {};
      borrados = {};
      historial = [];
      _huellas = {for (final e in elementos().entries) e.key: jsonEncode(e.value)};
      return;
    }
    cats = _lista(d['cats']);
    srcs = _lista(d['srcs']);
    customYears = [
      if (d['customYears'] is List)
        for (final y in d['customYears'] as List)
          if (y is num && y >= 2000 && y <= 2100 && y == y.truncate()) y.toInt()
    ];
    savedAt = (d['savedAt'] is num) ? (d['savedAt'] as num).toInt() : 0;
    serie = _serieValida(d['serie']);
    entries = [];
    _raros = [];
    final vistos = <String>{};
    for (final e in (d['entries'] is List ? d['entries'] as List : const [])) {
      final o = movimientoValido(e);
      if (o == null || vistos.contains(o['id'])) {
        _raros.add(e); // no se entiende: se conserva tal cual (nunca se pierde un dato)
        continue;
      }
      // se respeta lo que traía (por ejemplo la descripción con formato) si ya era válido
      vistos.add(o['id'] as String);
      entries.add(o);
    }
    // marcas de la sincronización. Un archivo sin ellas (de antes, o del HTML): todo lo que trae
    // cuenta como cambiado cuando se guardó por última vez (así le gana a las categorías de
    // fábrica de un aparato recién instalado, que tienen marca 0).
    final sy = d['sync'] is Map ? d['sync'] as Map : null;
    marcas = {
      if (sy != null && sy['marcas'] is Map)
        for (final e in (sy['marcas'] as Map).entries)
          if (e.value is num) e.key.toString(): (e.value as num).toInt(),
    };
    borrados = {
      if (sy != null && sy['borrados'] is Map)
        for (final e in (sy['borrados'] as Map).entries)
          if (e.value is Map && (e.value as Map)['t'] is num) e.key.toString(): Map<String, dynamic>.from(e.value as Map),
    };
    historial = [
      if (sy != null && sy['historial'] is List)
        for (final h in sy['historial'] as List)
          if (h is Map) Map<String, dynamic>.from(h),
    ];
    final els = elementos();
    if (sy == null && savedAt > 0) {
      for (final k in els.keys) {
        marcas[k] = savedAt;
      }
    }
    _huellas = {for (final e in els.entries) e.key: jsonEncode(e.value)};
  }

  // ===================================================================================
  //  ELEMENTOS Y MARCAS (base de la sincronización)
  // ===================================================================================

  /// Todo lo que se sincroniza, elemento por elemento, con su clave (el orden de las listas lo
  /// conserva cada aparato).
  ///
  /// Cada elemento va en su forma NORMAL (la misma que queda al volver a abrir el archivo: monto
  /// como lo guarda movimientoValido, claves siempre en el mismo orden). Si no, un movimiento
  /// recién cargado (12500.0) y el mismo leído del archivo en el otro aparato (12500) parecerían
  /// distintos y la sincronización los «corregiría» una y otra vez.
  Map<String, Object?> elementos() {
    final m = <String, Object?>{};
    for (final e in entries) {
      m['m:${e['id']}'] = _normal(e);
    }
    for (final c in cats) {
      m['g:${c['id']}'] = {'id': c['id'], 'name': c['name'], 'color': c['color']};
    }
    for (final c in srcs) {
      m['i:${c['id']}'] = {'id': c['id'], 'name': c['name'], 'color': c['color']};
    }
    for (final y in customYears) {
      m['a:$y'] = true;
    }
    for (final e in serie.entries) {
      m['s:${e.key}'] = e.value;
    }
    return m;
  }

  /// Lo de Serie JB que viene de un archivo o de otro aparato: solo claves cortas con valores
  /// chicos (un archivo raro no puede meter cualquier cosa). Tope de 5000 elementos.
  static Map<String, Map<String, dynamic>> _serieValida(Object? v) {
    final out = <String, Map<String, dynamic>>{};
    if (v is! Map) return out;
    for (final e in v.entries) {
      if (out.length >= 5000) break;
      final k = '${e.key}';
      final x = e.value;
      if (k.isEmpty || k.length > 300 || x is! Map) continue;
      final limpio = <String, dynamic>{
        for (final c in x.entries)
          if ('${c.key}'.length <= 20 && (c.value is num || (c.value is String && (c.value as String).length <= 200) || c.value is bool)) '${c.key}': c.value,
      };
      out[k] = limpio;
    }
    return out;
  }

  /// SERIE JB: pone (o saca, con null) una respuesta de «Para revisar». Cuenta como cambio: se
  /// guarda y viaja al otro aparato con la sincronización.
  void ponerSerie(String clave, Map<String, dynamic>? valor) {
    if (valor == null) {
      if (serie.remove(clave) == null) return;
    } else {
      serie[clave] = valor;
    }
    marcarCambio();
  }

  /// Varias respuestas juntas (un solo guardado).
  void ponerSerieVarias(Map<String, Map<String, dynamic>?> cambios) {
    var hubo = false;
    cambios.forEach((k, v) {
      if (v == null) {
        hubo = serie.remove(k) != null || hubo;
      } else {
        serie[k] = v;
        hubo = true;
      }
    });
    if (hubo) marcarCambio();
  }

  // (movimientoValido limpia el HTML de la descripción: se recuerda el resultado de cada movimiento
  // para no repetir ese trabajo en cada cambio)
  static final _normales = <String, Map<String, dynamic>>{};
  static Map<String, dynamic> _normal(Mov e) {
    final k = jsonEncode(e);
    final c = _normales[k];
    if (c != null) return c;
    if (_normales.length > 20000) _normales.clear();
    return _normales[k] = movimientoValido(e) ?? e;
  }

  /// Compara cada elemento con cómo estaba la última vez: lo que cambió o es nuevo recibe la hora
  /// [ahora]; lo que ya no está pasa a [borrados].
  void refrescarMarcas([int? ahora]) {
    final t = ahora ?? reloj();
    final nuevas = <String, String>{};
    elementos().forEach((k, v) {
      final h = jsonEncode(v);
      nuevas[k] = h;
      if (_huellas[k] != h) {
        marcas[k] = t;
        borrados.remove(k);
      }
    });
    for (final k in _huellas.keys) {
      if (nuevas.containsKey(k)) continue;
      // los movimientos quedan en la PAPELERA con todo lo que tenían; lo demás, solo la hora
      borrados[k] = {'t': t, if (k.startsWith('m:')) 'v': jsonDecode(_huellas[k]!)};
      marcas.remove(k);
    }
    _huellas = nuevas;
  }

  // ===================================================================================
  //  PAPELERA (los movimientos borrados de los últimos 180 días; viaja con la sincronización)
  // ===================================================================================

  /// Movimientos en la papelera, el borrado más recientemente primero: (clave, hora, movimiento).
  List<(String, int, Mov)> papelera() {
    final out = <(String, int, Mov)>[];
    borrados.forEach((k, b) {
      if (k.startsWith('m:') && b['v'] is Map) out.add((k, (b['t'] as num).toInt(), Map<String, dynamic>.from(b['v'] as Map)));
    });
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return out;
  }

  /// Saca un movimiento de la papelera: vuelve tal cual estaba (si su categoría ya no existe, va
  /// a la primera). Cuenta como cambio nuevo: si están sincronizados, vuelve también en el otro.
  bool restaurarBorrado(String clave) {
    final b = borrados[clave];
    if (!clave.startsWith('m:') || b == null || b['v'] is! Map) return false;
    final o = movimientoValido(b['v']);
    if (o == null) return false;
    if (entries.any((e) => e['id'] == o['id'])) return false;
    final l = listaDe(o['k'] as String);
    if (l.isNotEmpty && !l.any((c) => c['id'] == o['c'])) o['c'] = l.first['id'];
    entries.add(o);
    marcarCambio();
    return true;
  }

  /// Borra para siempre un movimiento de la papelera. Queda solo una marquita SIN datos
  /// («purgado»): así el otro aparato, al sincronizar, sabe que se borró y no lo «resucita».
  void borrarDefinitivo(String clave) {
    final b = borrados[clave];
    if (b == null) return;
    borrados[clave] = {'t': b['t'], 'purgado': true};
    marcarCambio();
  }

  /// Vacía la papelera (todo pasa a «purgado»).
  void vaciarPapelera() {
    var n = 0;
    borrados.updateAll((k, b) {
      if (b['v'] == null) return b;
      n++;
      return {'t': b['t'], 'purgado': true};
    });
    if (n > 0) marcarCambio();
  }

  /// Un aparato recién instalado (sin movimientos y sin ningún cambio hecho): al sincronizar no
  /// aporta nada y toma todo lo del otro (si no, sus categorías de fábrica se mezclarían con las
  /// de verdad).
  bool get virgen => entries.isEmpty && borrados.isEmpty && serie.isEmpty && marcas.values.every((m) => m == 0);

  /// La parte «sync» de gastos.json (lo borrado hace más de 180 días se olvida).
  Map<String, dynamic> _syncParaGuardar() {
    final limite = DateTime.now().millisecondsSinceEpoch - diasBorrados * 86400000;
    borrados.removeWhere((_, b) => (b['t'] as num) < limite);
    if (historial.length > maxHistorial) historial = historial.sublist(historial.length - maxHistorial);
    return {'version': 1, 'marcas': marcas, 'borrados': borrados, 'historial': historial};
  }

  /// Para la sincronización: cada elemento con su marca, más los borrados y el historial.
  Map<String, dynamic> estadoSincro() {
    refrescarMarcas();
    return {
      'items': {for (final e in elementos().entries) e.key: {'m': marcas[e.key] ?? 0, 'v': e.value}},
      'borrados': borrados,
      'historial': historial,
      if (virgen) 'virgen': true,
    };
  }

  /// Aplica el resultado de una sincronización (mismo formato que estadoSincro). Conserva el
  /// orden de lo que ya estaba, los movimientos raros, la vista y el tema de este aparato.
  /// true mientras se aplica lo que llegó del otro aparato (Serie JB: los carteles de los avisos se
  /// muestran solo en el aparato donde se hizo el cambio, no en el que lo recibe).
  bool desdeSincro = false;

  void aplicarEstadoSincro(Map<String, dynamic> est) {
    desdeSincro = true;
    try {
      _aplicarEstadoSincro(est);
    } finally {
      desdeSincro = false;
    }
  }

  void _aplicarEstadoSincro(Map<String, dynamic> est) {
    // SEGURIDAD: lo que llega del otro aparato se revisa como un respaldo importado. Un elemento
    // con forma rara se descarta (no rompe la sincronización); los movimientos pasan además por
    // movimientoValido al cargar (cargar → descripción limpia, montos y fechas válidos).
    final items = <String, dynamic>{
      if (est['items'] is Map)
        for (final e in (est['items'] as Map).entries)
          if (e.value is Map && ((e.value as Map)['m'] is num) && (e.key.toString().startsWith('a:') || (e.value as Map)['v'] is Map)) e.key.toString(): e.value,
    };
    // (SERIE JB: las respuestas de «Para revisar», elementos «s:…»)
    final deSerie = {
      for (final e in items.entries)
        if (e.key.startsWith('s:')) e.key.substring(2): (e.value as Map)['v'],
    };
    List<Map<String, dynamic>> ordenar(String pre, Iterable<String> locales) {
      final loc = locales.toSet();
      final ks = [...loc.where(items.containsKey), ...items.keys.where((k) => k.startsWith(pre) && !loc.contains(k))];
      return [for (final k in ks) Map<String, dynamic>.from((items[k] as Map)['v'] as Map)];
    }

    final d = <String, dynamic>{
      'type': tipoRespaldo,
      'savedAt': savedAt,
      'cats': ordenar('g:', cats.map((c) => 'g:${c['id']}')),
      'srcs': ordenar('i:', srcs.map((c) => 'i:${c['id']}')),
      'entries': [...ordenar('m:', entries.map((e) => 'm:${e['id']}')), ..._raros],
      'customYears': [for (final k in items.keys.where((k) => k.startsWith('a:'))) int.tryParse(k.substring(2))].whereType<int>().toList()..sort(),
      'serie': deSerie,
      'sync': {
        'marcas': {for (final e in items.entries) e.key: ((e.value as Map)['m'] as num).toInt()},
        'borrados': est['borrados'] is Map ? est['borrados'] : {},
        'historial': est['historial'] is List ? est['historial'] : [],
      },
    };
    final cf = catFilter, sf = srcFilter;
    cargar(d);
    // (los filtros siguen si la categoría sigue existiendo)
    catFilter = cats.any((c) => c['id'] == cf) ? cf : null;
    srcFilter = srcs.any((c) => c['id'] == sf) ? sf : null;
    _cambios++;
    sucio = true;
    notifyListeners();
    guardarAhora();
  }

  /// Cuántos cambios hubo desde que se abrió (la sincronización lo mira para no pisar algo que
  /// se editó mientras hablaba con el otro aparato).
  int get numeroCambios => _cambios;

  /// Vuelve a leer el archivo si lo cambió otro (la sincronización del celular con la app en el
  /// fondo). Conserva lo que se está mirando.
  bool recargarSiCambioAfuera() {
    final a = almacen;
    if (a == null || !a.cambioAfuera()) return false;
    final (d, _) = a.leer();
    if (d == null) return false;
    final cf = catFilter, sf = srcFilter;
    cargar(d);
    catFilter = cats.any((c) => c['id'] == cf) ? cf : null;
    srcFilter = srcs.any((c) => c['id'] == sf) ? sf : null;
    _cambios++;
    notifyListeners();
    return true;
  }

  List<Map<String, dynamic>> _lista(dynamic a) => [
        if (a is List)
          for (final c in a)
            if (c is Map && c['id'] != null && (c['name'] ?? '').toString().trim().isNotEmpty) {'id': '${c['id']}', 'name': '${c['name']}', 'color': esColorHex(c['color']) ? c['color'] : '#94a3b8'}
      ];

  /// Lo que se guarda y se exporta (type «boccanera_gastos_v1»: el mismo del HTML original).
  Map<String, dynamic> snapshot({int? ahora}) => {
        'type': tipoRespaldo,
        'app': 'Registro de Gastos JB - Javier Boccanera',
        'savedAt': ahora ?? savedAt,
        'themeMode': 'auto', // (solo para el HTML: el tema real es de cada aparato)
        'customYears': customYears,
        'cats': cats,
        'srcs': srcs,
        'entries': [...entries, ..._raros],
        if (serie.isNotEmpty) 'serie': serie,
        'sync': _syncParaGuardar(),
      };

  /// Texto del respaldo .json (como el «Exportar respaldo» del HTML: sangría de 1 espacio). Sin la
  /// parte «sync» (marcas de la sincronización): el respaldo lleva solo los datos.
  String respaldoTexto() => const JsonEncoder.withIndent(' ').convert(snapshot(ahora: DateTime.now().millisecondsSinceEpoch)..remove('sync'));

  // ===================================================================================
  //  CONSULTAS (no cambian nada)
  // ===================================================================================

  List<Map<String, dynamic>> listaDe(String k) => k == 'g' ? cats : srcs;

  /// Categoría (k='g') o fuente (k='i') por id; si no existe, un gris «—» para no romper el dibujo.
  Map<String, dynamic> catOf(String k, Object? id) => listaDe(k).where((c) => c['id'] == id).firstOrNull ?? {'id': '$id', 'name': '—', 'color': '#71717a'};

  /// Años: el actual + los que tienen movimientos + los agregados a mano. Del más nuevo al más viejo.
  List<int> years() {
    final s = <int>{DateTime.now().year, ...customYears, for (final e in entries) int.parse((e['d'] as String).substring(0, 4))};
    return s.toList()..sort((a, b) => b - a);
  }

  /// Movimientos de un año (y mes; 0 = todo el año).
  List<Mov> inPeriod(int y, int m) {
    final p = '$y-${m > 0 ? m.toString().padLeft(2, '0') : ''}';
    return entries.where((e) => (e['d'] as String).startsWith(p)).toList();
  }

  static double monto(Mov e) => (e['a'] as num).toDouble();
  static double sum(Iterable<Mov> l) => l.fold(0.0, (s, e) => s + monto(e));
  static Totales totals(Iterable<Mov> l) => Totales(sum(l.where((e) => e['k'] == 'g')), sum(l.where((e) => e['k'] == 'i')));

  /// ¿Coincide con TODAS las palabras del buscador (descripción, categoría, monto, hora)?
  bool matchesText(Mov e) {
    if (q.trim().isEmpty) return true;
    final h = norm('${e['t']} ${catOf(e['k'] as String, e['c'])['name']} ${_jsNum(monto(e))} ${money(monto(e))} ${e['hr'] ?? ''}');
    return norm(q).split(RegExp(r'\s+')).every(h.contains);
  }

  static String _jsNum(double n) => n == n.truncateToDouble() && n.abs() < 1e21 ? n.toInt().toString() : n.toString();

  /// Agrupa por categoría/fuente, de mayor a menor.
  List<Grupo> groupBy(Iterable<Mov> l, String k) {
    final m = <String, Grupo>{};
    for (final e in l.where((e) => e['k'] == k)) {
      final id = '${e['c']}';
      final c = catOf(k, id);
      final g = m.putIfAbsent(id, () => Grupo(id, c['name'] as String, c['color'] as String));
      g.total += monto(e);
      g.n++;
    }
    return m.values.toList()..sort((a, b) => b.total.compareTo(a.total));
  }

  /// Cuántos movimientos usan una categoría/fuente.
  int usos(String k, String id) => entries.where((e) => e['k'] == k && e['c'] == id).length;

  /// Categoría por defecto de un alta (la última usada, o la primera).
  String? defCat(String k) => (listaDe(k).where((c) => c['id'] == last[k]).firstOrNull ?? listaDe(k).firstOrNull)?['id'] as String?;

  /// Fecha inicial de un alta: hoy si se mira el período actual; si no, el día 1 del período mostrado.
  String defaultDate() {
    final h = hoy();
    final cy = DateTime.now().year;
    final p = (month == 0 ? 1 : month).toString().padLeft(2, '0');
    return (year == cy && (month == 0 || h.startsWith('$cy-$p'))) ? h : '$year-$p-01';
  }

  /// Período anterior al que se mira (mes anterior; en «Todo el año», el año anterior). Si es el
  /// mes en curso, solo los mismos días del mes anterior.
  (List<Mov>, String) prevPeriod() {
    if (month == 0) return (inPeriod(year - 1, 0), 'vs ${year - 1}');
    final py = month == 1 ? year - 1 : year, pm = month == 1 ? 12 : month - 1;
    final now = DateTime.now();
    var l = inPeriod(py, pm);
    var parcial = false;
    if (now.year == year && now.month == month) {
      l = l.where((e) => int.parse((e['d'] as String).substring(8, 10)) <= now.day).toList();
      parcial = true;
    }
    return (l, 'vs ${meses[pm - 1].substring(0, 3).toLowerCase()}${parcial ? ' (mismos días)' : ''}');
  }

  // ===================================================================================
  //  VISTA
  // ===================================================================================

  void verMes(int m) {
    month = m;
    catFilter = srcFilter = null;
    notifyListeners();
  }

  void verAnio(int y) {
    year = y;
    catFilter = srcFilter = null;
    notifyListeners();
  }

  /// Año y mes de una vez (la hoja de período del celular).
  void verPeriodo(int y, int m) {
    year = y;
    month = m;
    catFilter = srcFilter = null;
    notifyListeners();
  }

  /// Flechas ‹ › del celular: un mes antes / después (pasando de año si ese año existe); con
  /// «Todo el año», un año antes / después.
  (int, int)? _periodoMovido(int paso) {
    final ys = years();
    if (month == 0) return ys.contains(year + paso) ? (year + paso, 0) : null;
    final m = month + paso;
    if (m >= 1 && m <= 12) return (year, m);
    final y = year + paso;
    return ys.contains(y) ? (y, m < 1 ? 12 : 1) : null;
  }

  bool puedeMover(int paso) => _periodoMovido(paso) != null;

  void moverPeriodo(int paso) {
    final r = _periodoMovido(paso);
    if (r != null) verPeriodo(r.$1, r.$2);
  }

  /// Celular: qué se ve debajo de las pestañas Gastos / Ingresos ('lista' = los movimientos,
  /// 'resumen' = por categoría / fuente con la dona, el ranking y la evolución del año).
  String vistaCel = 'lista';
  void verVistaCel(String v) {
    vistaCel = v;
    notifyListeners();
  }

  /// Celular: qué movimientos muestra la lista única ('todos' | 'g' gastos | 'i' ingresos) y
  /// cómo se ordena ('d' por fecha, agrupada por día | 'a' por monto).
  String filtroCel = 'todos', ordenCel = 'd';
  void verFiltroCel(String f) {
    filtroCel = f;
    notifyListeners();
  }

  void ordenarCel(String o) {
    ordenCel = o;
    notifyListeners();
  }

  /// «+ Agregar 2027»: crea el año siguiente al último y lo abre (todo el año).
  void agregarAnio() {
    final y = years().reduce((a, b) => a > b ? a : b) + 1;
    if (y > 2100) return;
    if (!customYears.contains(y)) customYears.add(y);
    year = y;
    month = 0;
    catFilter = srcFilter = null;
    marcarCambio();
  }

  void buscar(String v) {
    q = v;
    notifyListeners();
  }

  void filtrar(String k, String? id) {
    if (k == 'g') {
      catFilter = catFilter == id ? null : id;
    } else {
      srcFilter = srcFilter == id ? null : id;
    }
    tab = k;
    notifyListeners();
  }

  void verPestania(String k) {
    tab = k;
    notifyListeners();
  }

  void ampliar(String? key) {
    exp = exp == key ? null : key;
    notifyListeners();
  }

  void ordenar(String k, String v) {
    sort[k] = v;
    notifyListeners();
  }

  /// Si el movimiento cae en otro año/mes, se cambia la vista para que se vea (nunca «desaparece»).
  void irA(String d) {
    final y = int.parse(d.substring(0, 4)), m = int.parse(d.substring(5, 7));
    year = y;
    if (month != 0 && month != m) month = m;
    q = '';
  }

  // ===================================================================================
  //  CAMBIOS
  // ===================================================================================

  /// Guarda un movimiento nuevo ([id] null) o cambia uno existente. Devuelve su id.
  String guardarMovimiento(Mov data, {String? id}) {
    String eid;
    final ed = id == null ? null : entries.where((e) => e['id'] == id).firstOrNull;
    if (ed != null) {
      ed
        ..remove('h')
        ..remove('hr')
        ..addAll(data);
      eid = ed['id'] as String;
    } else {
      eid = uid();
      entries.add({'id': eid, ...data});
    }
    last[data['k'] as String] = data['c'] as String?;
    irA(data['d'] as String);
    marcarCambio();
    return eid;
  }

  /// SERIE JB: cambia algunos campos de varios movimientos de una vez, SIN mover la vista (a
  /// diferencia de [guardarMovimiento], que va al mes del movimiento). Para lo que hace la app sola
  /// —los vínculos con Trabajo—, no el usuario. Un valor null saca el campo.
  void ajustarMovimientos(Map<String, Map<String, dynamic>> cambios) {
    var hubo = false;
    for (final e in entries) {
      final c = cambios[e['id']];
      if (c == null) continue;
      c.forEach((k, v) => v == null ? e.remove(k) : e[k] = v);
      hubo = true;
    }
    if (hubo) marcarCambio();
  }

  /// Borra un movimiento; devuelve el borrado (para «Deshacer»).
  Mov? borrarMovimiento(String id) {
    final i = entries.indexWhere((e) => e['id'] == id);
    if (i < 0) return null;
    final e = entries.removeAt(i);
    marcarCambio();
    return e;
  }

  void deshacerBorrado(Mov e) {
    if (!entries.any((x) => x['id'] == e['id'])) entries.add(e);
    marcarCambio();
  }

  /// Crea una categoría/fuente (nombre en mayúsculas). Si ya existe una con ese nombre, devuelve esa.
  String crearCategoria(String k, String nombre, String color) {
    final nm = nombre.trim().toUpperCase();
    final dup = listaDe(k).where((c) => norm(c['name']) == norm(nm)).firstOrNull;
    if (dup != null) return dup['id'] as String;
    final id = '${k == 'g' ? 'c' : 's'}${uid()}'; // (uid: dos creadas en el mismo milisegundo no chocan)
    listaDe(k).add({'id': id, 'name': nm, 'color': color});
    marcarCambio();
    return id;
  }

  /// Renombra / recolorea. Devuelve un error para mostrar, o null si salió bien.
  String? editarCategoria(String k, String id, {String? nombre, String? color}) {
    final c = listaDe(k).where((x) => x['id'] == id).firstOrNull;
    if (c == null) return null;
    if (nombre != null) {
      final nm = nombre.trim().toUpperCase();
      if (nm.isEmpty || listaDe(k).any((x) => x != c && norm(x['name']) == norm(nm))) return 'Nombre vacío o repetido';
      c['name'] = nm;
    }
    if (color != null && esColorHex(color)) c['color'] = color;
    marcarCambio();
    return null;
  }

  /// Borra una categoría/fuente; sus movimientos pasan a [pasarA]. Devuelve un error o null.
  String? borrarCategoria(String k, String id, {String? pasarA}) {
    final l = listaDe(k);
    if (l.length <= 1) return 'Tiene que quedar al menos una';
    if (usos(k, id) > 0) {
      if (pasarA == null || !l.any((c) => c['id'] == pasarA) || pasarA == id) return 'Elegí a cuál pasar sus movimientos';
      for (final e in entries) {
        if (e['k'] == k && e['c'] == id) e['c'] = pasarA;
      }
    }
    l.removeWhere((c) => c['id'] == id);
    if (last[k] == id) last[k] = null;
    if (k == 'g' && catFilter == id) catFilter = null;
    if (k == 'i' && srcFilter == id) srcFilter = null;
    marcarCambio();
    return null;
  }

  /// Tema de este aparato (se guarda en preferencias, no en los datos).
  void elegirTema(String m) {
    if (m == modoTema || !(m == 'auto' || m == 'light' || m == 'dark')) return;
    modoTema = m;
    final a = almacen;
    if (a != null) a.escribirPrefs({...a.leerPrefs(), 'tema': m});
    notifyListeners();
  }

  /// Prende / apaga una parte del prompt de la IA (se recuerda en este aparato).
  void cambiarOpcionIA(String k, bool v) {
    if (!iaOpciones.containsKey(k) || iaOpciones[k] == v) return;
    iaOpciones = {...iaOpciones, k: v};
    final a = almacen;
    if (a != null) a.escribirPrefs({...a.leerPrefs(), 'iaPrompt': iaOpciones});
    notifyListeners();
  }

  /// ¿Se ve oscuro ahora? Automático = SEGÚN LA HORA (oscuro de 19:00 a 6:59), igual que el HTML.
  static bool temaOscuro(String modo, [DateTime? ahora]) {
    if (modo == 'dark') return true;
    if (modo == 'light') return false;
    final h = (ahora ?? DateTime.now()).hour;
    return h >= 19 || h < 7;
  }

  // ── Importar ──

  /// Foto de todo (para «Deshacer» la importación).
  Map<String, dynamic> foto() => jsonDecode(jsonEncode({'cats': cats, 'srcs': srcs, 'entries': entries, 'customYears': customYears})) as Map<String, dynamic>;

  void volverAFoto(Map<String, dynamic> f) {
    cats = _lista(f['cats']);
    srcs = _lista(f['srcs']);
    entries = [for (final e in f['entries'] as List) Map<String, dynamic>.from(e as Map)];
    customYears = [for (final y in f['customYears'] as List) y as int];
    if (!years().contains(year)) year = years().first;
    marcarCambio();
  }

  /// (importJSON) 'merge' suma lo que no estaba; 'replace' deja todo como el respaldo. Devuelve
  /// cuántos movimientos entraron.
  int importar(Respaldo b, String modo) {
    var entraron = 0;
    final tengo = {for (final e in entries) e['id']};
    if (modo == 'replace') {
      if (b.cats.isNotEmpty) cats = b.cats;
      if (b.srcs.isNotEmpty) srcs = b.srcs;
      entries = [...b.entries];
      _raros = [];
      customYears = [...b.customYears];
      entraron = b.entries.length;
    } else {
      final cm = unirLista(cats, b.cats), sm = unirLista(srcs, b.srcs);
      for (final y in b.customYears) {
        if (!customYears.contains(y)) customYears.add(y);
      }
      for (final e in b.entries) {
        if (tengo.contains(e['id'])) continue;
        final m = e['k'] == 'g' ? cm : sm;
        final o = Map<String, dynamic>.from(e);
        if (m[o['c']] != null) o['c'] = m[o['c']];
        entries.add(o);
        entraron++;
      }
    }
    // categoría desconocida → la primera
    for (final e in entries) {
      final l = listaDe(e['k'] as String);
      if (!l.any((c) => c['id'] == e['c']) && l.isNotEmpty) e['c'] = l.first['id'];
    }
    catFilter = srcFilter = null;
    if (!years().contains(year)) year = years().first;
    marcarCambio();
    return entraron;
  }

  // ===================================================================================
  //  GUARDADO AUTOMÁTICO
  // ===================================================================================

  /// Toda modificación de datos pasa por acá: avisa a la pantalla y guarda solo.
  void marcarCambio() {
    _cambios++;
    refrescarMarcas();
    sucio = true;
    notifyListeners();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 600), guardarAhora);
  }

  /// Guarda ya. Devuelve true si quedó guardado (o si no hay almacén, en las pruebas). Si ya hay
  /// un guardado en marcha, espera a que termine y vuelve a guardar (así lo último siempre queda).
  Future<bool> guardarAhora() async {
    _timer?.cancel();
    final a = almacen;
    if (a == null) {
      sucio = false;
      notifyListeners();
      return true;
    }
    while (_enCurso != null) {
      await _enCurso;
    }
    final c = Completer<void>();
    _enCurso = c.future;
    try {
      final version = _cambios;
      final ahora = DateTime.now().millisecondsSinceEpoch;
      final snap = snapshot(ahora: ahora);
      // el armado del texto (lo más pesado) va en otro hilo, para que la pantalla no se trabe
      final texto = await Isolate.run(() => const JsonEncoder.withIndent(' ').convert(snap));
      a.escribir(texto, snap);
      savedAt = ahora;
      if (_cambios == version) sucio = false;
      errorGuardado = null;
      notifyListeners();
      return true;
    } catch (e) {
      // no se pudo escribir (disco lleno, carpeta bloqueada...): se avisa y se reintenta solo
      errorGuardado = e.toString();
      _reintentarGuardado();
      notifyListeners();
      return false;
    } finally {
      _enCurso = null;
      c.complete();
    }
  }

  // (va en una función aparte A PROPÓSITO: si el Timer se creara dentro de guardarAhora, su
  // closure arrastraría `this` al contexto que Isolate.run manda al otro hilo y el guardado fallaría)
  void _reintentarGuardado() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 10), guardarAhora);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @visibleForTesting
  List<dynamic> get raros => _raros;
}
