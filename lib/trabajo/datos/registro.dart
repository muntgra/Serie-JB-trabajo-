// =====================================================================================
//  REGISTRO — todos los datos del registro de trabajo y lo que se hace con ellos
// =====================================================================================
//  Es el equivalente de STATE + fileStore + la base de jornadas del registro original, más
//  las funciones que los modifican (guardar jornada, cobros, entornos, lugares, contactos,
//  años, importar). La pantalla (lib/ui) solo lee de acá y llama a estos métodos.
//
//  DATOS (se guardan en registro.json con el formato del respaldo, ver snapshot()):
//    jornadas   id → jornada (Map, con las mismas claves de siempre: id, profile, date,
//               startTime, endTime, destinations[], description, income, expense, status,
//               noCharge, createdAt, updatedAt y los campos del primer destino).
//    lugares    Lugares Frecuentes: name, name2, altura, link, description, profiles[].
//    contactos  name, phone, description, addresses[{street, altura, label?}] (sus direcciones: el
//               encargado una, el administrador varias; calle y altura SEPARADAS) y place
//               (la primera, en texto: solo para que una versión vieja de la app la muestre).
//    RELACIÓN contactos ↔ lugares: es por la DIRECCIÓN (calle + altura, mismaDireccion de
//    util.dart). Un lugar muestra los contactos que están en él; en una parada, al elegir el
//    lugar aparecen primero (y como sugerencia) sus contactos; si se corrige la calle o la altura
//    de un lugar, las direcciones de sus contactos se corrigen con él.
//    entornos   nombre → color (#rrggbb) y entornosOriginales (para «Restaurar colores»).
//    aniosExtra años agregados a mano; modoTema 'auto'|'light'|'dark'; iaOpciones del prompt.
//  VISTA (no cuenta como cambio, pero viaja con los datos: al abrir se vuelve a donde estaba):
//    entornoActual ('Todos' = Visión General), anioActual, mesActual ('Todos' o '01'..'12').
//
//  GUARDADO AUTOMÁTICO: cada modificación llama a marcarCambio(): se guarda 0,6 s después del
//  último cambio (Almacen.escribir). Al cerrar la app se llama a guardarAhora() (incluye vista y tema).
// =====================================================================================

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'almacen.dart';
import 'notas.dart';
import 'respaldo.dart';
import 'util.dart';
import '../../presupuestos/datos/frecuentes.dart' show normalFrec;

const entornosPorDefecto = {'Trabajos Propios': '#3b82f6', 'Papá (Luis)': '#10b981', 'Tío José': '#f59e0b'};

class Registro extends ChangeNotifier {
  Registro({this.almacen});

  final Almacen? almacen;

  // ── Datos ──
  final LinkedHashMap<String, Map<String, dynamic>> jornadas = LinkedHashMap();
  List<Map<String, dynamic>> lugares = [];
  List<Map<String, dynamic>> contactos = [];
  LinkedHashMap<String, String> entornos = LinkedHashMap.of(entornosPorDefecto);
  LinkedHashMap<String, String> entornosOriginales = LinkedHashMap.of(entornosPorDefecto);
  List<String> aniosExtra = [];
  String modoTema = 'auto';
  Map<String, bool> iaOpciones = {'lugares': true, 'contactos': true};
  int savedAt = 0;
  bool _iaGuardado = false; // el archivo tenía la opción del prompt (si no, no se escribe hasta tocarla)

  // ── Vista ──
  String entornoActual = 'Todos';
  String anioActual = DateTime.now().year.toString();
  String mesActual = 'Todos';
  String busqueda = '';
  String? filtroContacto;
  bool filtroPendientes = false;

  // ── Guardado ──
  bool sucio = false;
  String? errorGuardado;
  Timer? _timer;
  Future<void>? _enCurso; // guardado en marcha (ver guardarAhora)
  int _cambios = 0; // cuenta los cambios, para saber si hubo alguno mientras se guardaba
  /// Aviso para mostrar al abrir (datos recuperados de una copia).
  String? avisoInicio;

  // ── Marcas para la sincronización y la papelera ──
  // Cada elemento (jornada, lugar, contacto, entorno, año, opciones de la IA) tiene una «clave»
  // (ver elementos()). [marcas] guarda cuándo cambió por última vez cada uno (0 = desde antes de
  // existir las marcas). [borrados] anota lo borrado, con su hora y (jornadas, lugares y
  // contactos) cómo era: es la PAPELERA, y es lo que evita que algo borrado «resucite» al
  // sincronizar. [historial] guarda las versiones que una sincronización reemplazó cuando la misma
  // cosa se había cambiado en los dos aparatos. Todo viaja en registro.json, en la clave «sync»
  // (el respaldo exportado no la lleva).
  Map<String, int> marcas = {};
  Map<String, Map<String, dynamic>> borrados = {};
  List<Map<String, dynamic>> historial = [];
  Map<String, String> _huellas = {}; // cómo era cada elemento la última vez que se miró
  static const diasPapelera = 180;
  static const maxHistorial = 60;

  // ===================================================================================
  //  CARGA
  // ===================================================================================

  /// Abre los datos del almacén (o virgen si no hay).
  void abrir() {
    final a = almacen;
    if (a == null) return;
    final (datos, aviso) = a.leer();
    avisoInicio = aviso;
    cargar(datos);
    // (contactos / lugares repetidos de antes —«Admin. Bratter» y «admin bratter»—: uno solo)
    unirRepetidos();
  }

  /// Carga un estado completo (lo que se lee de registro.json). null = registro virgen.
  void cargar(Map<String, dynamic>? d) {
    d ??= {};
    jornadas.clear();
    final js = d['jobs'] is List ? d['jobs'] as List : const [];
    for (final r in js) {
      if (r is! Map || r['id'] == null || r['id'] == '' || r['id'] == false || r['id'] == 0) continue;
      final j = Map<String, dynamic>.from(r);
      // SEGURIDAD (sanitizeStateIn + sanitizeNotesIn): ids seguros, montos numéricos, notas limpias.
      j['id'] = idSeguro(j['id'].toString());
      for (final k in ['income', 'expense']) {
        if (j.containsKey(k)) j[k] = numSeguro(j[k]);
      }
      if (j['description'] is String) j['description'] = limpiarNota(j['description'] as String);
      if (j['destinations'] is List) {
        j['destinations'] = [
          for (final x in j['destinations'] as List)
            if (x is Map) (Map<String, dynamic>.from(x)..updateAll((k, v) => k == 'description' && v is String ? limpiarNota(v) : v))
        ];
      }
      jornadas[j['id'] as String] = j;
    }
    lugares = [
      for (final l in (d['locations'] is List ? d['locations'] as List : const []))
        if (l is Map) (Map<String, dynamic>.from(l)..updateAll((k, v) => k == 'description' && v is String ? limpiarNota(v) : v))
    ];
    // (migrateLegacyContacts) contactos viejos guardados como texto
    contactos = [
      for (final c in (d['contacts'] is List ? d['contacts'] as List : const []))
        if (c is String)
          {'name': c, 'phone': '', 'description': ''}
        else if (c is Map)
          _conDirecciones(Map<String, dynamic>.from(c)..updateAll((k, v) => k == 'description' && v is String ? limpiarNota(v) : v))
    ];
    final p = coloresSeguros(d['profiles']);
    entornos = LinkedHashMap.of(p.isEmpty ? entornosPorDefecto : p);
    final o = d['originalProfiles'] is Map ? coloresSeguros(d['originalProfiles']) : null;
    entornosOriginales = LinkedHashMap.of(o ?? Map.of(entornos));
    aniosExtra = [
      for (final y in (d['customYears'] is List ? d['customYears'] as List : const [])) y.toString()
    ].where((y) => RegExp(r'^\d{4}$').hasMatch(y)).toList();
    modoTema = const ['auto', 'light', 'dark'].contains(d['themeMode']) ? d['themeMode'] as String : 'auto';
    final ia = d['iaPrompt'];
    _iaGuardado = ia is Map;
    iaOpciones = {'lugares': !(ia is Map && ia['lugares'] == false), 'contactos': !(ia is Map && ia['contactos'] == false)};
    savedAt = numSeguro(d['savedAt']).toInt();
    _indice.clear();
    // (initCustomYears + restoreView) la vista donde se estaba al guardar
    entornoActual = 'Todos';
    mesActual = 'Todos';
    anioActual = DateTime.now().year.toString();
    filtroContacto = null;
    filtroPendientes = false;
    busqueda = '';
    final v = d['view'];
    if (v is Map) {
      final y = v['year'];
      if (y is String && RegExp(r'^(\d{4}|Todos)$').hasMatch(y) && (y == 'Todos' || opcionesAnios().contains(y))) anioActual = y;
      final pr = v['profile'];
      if (pr is String && (pr == 'Todos' || entornos.containsKey(pr))) entornoActual = pr;
      final m = v['month'];
      if (m is String && RegExp(r'^(Todos|0[1-9]|1[0-2])$').hasMatch(m)) mesActual = m;
    }
    if (anioActual != 'Todos' && !opcionesAnios().contains(anioActual)) {
      final ops = opcionesAnios();
      if (ops.isNotEmpty) anioActual = ops.first;
    }
    // marcas de la sincronización / papelera
    final sy = d['sync'] is Map ? d['sync'] as Map : const {};
    marcas = {
      if (sy['marcas'] is Map)
        for (final e in (sy['marcas'] as Map).entries)
          if (e.value is num) e.key.toString(): (e.value as num).toInt(),
    };
    borrados = {
      if (sy['borrados'] is Map)
        for (final e in (sy['borrados'] as Map).entries)
          if (e.value is Map && (e.value as Map)['t'] is num) e.key.toString(): Map<String, dynamic>.from(e.value as Map),
    };
    historial = [
      if (sy['historial'] is List)
        for (final h in sy['historial'] as List)
          if (h is Map) Map<String, dynamic>.from(h),
    ];
    _huellas = {for (final e in elementos().entries) e.key: jsonEncode(e.value)};
    sucio = false;
    notifyListeners();
  }

  // ===================================================================================
  //  ELEMENTOS, MARCAS Y PAPELERA (base de la sincronización)
  // ===================================================================================

  static String _txt(Object? x) => (x ?? '').toString().trim().toLowerCase();
  static String claveLugar(Map l) => 'l:${_txt(l['name'])}|${_txt(l['name2'])}|${_txt(l['altura'])}';
  static String claveContacto(Map c) => 'c:${_txt(c['name'])}';

  /// Todo lo que se sincroniza, elemento por elemento, con su clave. (El tema y la vista NO:
  /// son de cada aparato.)
  Map<String, Object?> elementos() {
    final m = <String, Object?>{};
    for (final j in jornadas.values) {
      m['j:${j['id']}'] = Map<String, dynamic>.from(j)..removeWhere((k, _) => k.startsWith('_'));
    }
    for (final l in lugares) {
      m[claveLugar(l)] = l;
    }
    for (final c in contactos) {
      m[claveContacto(c)] = c;
    }
    entornos.forEach((k, v) => m['e:$k'] = v);
    entornosOriginales.forEach((k, v) => m['o:$k'] = v);
    for (final y in aniosExtra) {
      m['a:$y'] = true;
    }
    m['ia'] = iaOpciones;
    return m;
  }

  /// Compara cada elemento con cómo estaba la última vez: lo que cambió o es nuevo recibe la hora
  /// [ahora]; lo que ya no está pasa a [borrados] (con su contenido, para la papelera).
  /// Reloj de las marcas (las pruebas lo reemplazan para controlar el orden de los cambios).
  static int Function() reloj = () => DateTime.now().millisecondsSinceEpoch;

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
      final conContenido = k.startsWith('j:') || k.startsWith('l:') || k.startsWith('c:');
      borrados[k] = {'t': t, if (conContenido) 'v': jsonDecode(_huellas[k]!)};
      marcas.remove(k);
    }
    _huellas = nuevas;
  }

  /// La parte «sync» de registro.json (los borrados de más de 180 días se olvidan).
  Map<String, dynamic> _syncParaGuardar() {
    final limite = DateTime.now().millisecondsSinceEpoch - diasPapelera * 86400000;
    borrados.removeWhere((_, b) => (b['t'] as num) < limite);
    if (historial.length > maxHistorial) historial = historial.sublist(historial.length - maxHistorial);
    return {'version': 1, 'marcas': marcas, 'borrados': borrados, 'historial': historial};
  }

  /// Jornadas en la papelera, la borrada más recientemente primero.
  List<(String clave, int hora, Map<String, dynamic> jornada)> papelera() {
    final out = <(String, int, Map<String, dynamic>)>[];
    borrados.forEach((k, b) {
      if (k.startsWith('j:') && b['v'] is Map) out.add((k, (b['t'] as num).toInt(), Map<String, dynamic>.from(b['v'] as Map)));
    });
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return out;
  }

  /// Saca algo de la papelera (vuelve tal cual estaba; cuenta como cambio nuevo, así que si se
  /// sincroniza vuelve también en el otro aparato).
  bool restaurarBorrado(String clave) {
    final b = borrados[clave];
    if (b == null || b['v'] is! Map) return false;
    final v = Map<String, dynamic>.from(b['v'] as Map);
    _ponerElemento(clave, v);
    marcarCambio();
    return true;
  }

  /// Vuelve a poner una versión que reemplazó la sincronización (historial).
  void recuperarVersion(Map<String, dynamic> h) {
    final clave = h['clave']?.toString() ?? '';
    final v = h['v'];
    if (v is! Map) return;
    _ponerElemento(clave, Map<String, dynamic>.from(v));
    historial.remove(h);
    marcarCambio();
  }

  void _ponerElemento(String clave, Map<String, dynamic> v) {
    if (clave.startsWith('j:')) {
      jornadas[clave.substring(2)] = v;
    } else if (clave.startsWith('l:')) {
      lugares = [...lugares.where((l) => claveLugar(l) != clave), v];
    } else if (clave.startsWith('c:')) {
      contactos = [...contactos.where((c) => claveContacto(c) != clave), _conDirecciones(v)];
    }
  }

  /// Para la sincronización: cada elemento con su marca, más los borrados y el historial.
  Map<String, dynamic> estadoSincro() {
    refrescarMarcas();
    return {
      'items': {for (final e in elementos().entries) e.key: {'m': marcas[e.key] ?? 0, 'v': e.value}},
      'borrados': borrados,
      'historial': historial,
    };
  }

  /// Aplica el resultado de una sincronización (mismo formato que estadoSincro). Conserva el
  /// orden de lo que ya estaba, la vista y el tema de este aparato.
  /// true mientras se aplica lo que llegó del otro aparato (Serie JB: el cartel «¿Lo anoto en
  /// Gastos?» se pregunta solo en el aparato donde se anotó la jornada, no en el que la recibe).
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
    final items = Map<String, dynamic>.from(est['items'] as Map);
    List<T> ordenar<T>(String pre, Iterable<String> locales, T Function(Object? v) conv) {
      final loc = locales.toSet(); // (sin repetidos: dos lugares idénticos quedan como uno)
      final ks = [...loc.where(items.containsKey), ...items.keys.where((k) => k.startsWith(pre) && !loc.contains(k))];
      return [for (final k in ks) conv((items[k] as Map)['v'])];
    }

    Map<String, dynamic> mapa(Object? v) => Map<String, dynamic>.from(v as Map);
    final d = <String, dynamic>{
      'jobs': ordenar('j:', jornadas.keys.map((id) => 'j:$id').toList(), mapa),
      'locations': ordenar('l:', lugares.map(claveLugar).toList(), mapa),
      'contacts': ordenar('c:', contactos.map(claveContacto).toList(), mapa),
      'customYears': [for (final k in items.keys.where((k) => k.startsWith('a:'))) k.substring(2)]..sort(),
      'themeMode': modoTema,
      'savedAt': savedAt,
      'view': {'year': anioActual, 'month': mesActual, 'profile': entornoActual},
    };
    // entornos (nombre → color) conservando el orden
    Map<String, String> colores(String pre, Iterable<String> locales) {
      final ks = [...locales.map((e) => '$pre$e').where(items.containsKey), ...items.keys.where((k) => k.startsWith(pre) && !locales.map((e) => '$pre$e').contains(k))];
      return {for (final k in ks) k.substring(pre.length): ((items[k] as Map)['v']).toString()};
    }

    d['profiles'] = colores('e:', entornos.keys.toList());
    d['originalProfiles'] = colores('o:', entornosOriginales.keys.toList());
    if (items['ia'] is Map) d['iaPrompt'] = (items['ia'] as Map)['v'];
    d['sync'] = {
      'marcas': {for (final e in items.entries) e.key: ((e.value as Map)['m'] as num).toInt()},
      'borrados': est['borrados'] ?? {},
      'historial': est['historial'] ?? [],
    };
    final filtroC = filtroContacto, filtroP = filtroPendientes, q = busqueda;
    cargar(d);
    filtroContacto = filtroC;
    filtroPendientes = filtroP;
    busqueda = q;
    if (unirRepetidos(avisar: false)) refrescarMarcas();
    _cambios++;
    sucio = true;
    notifyListeners();
    guardarAhora();
  }

  /// Cuántos cambios hubo desde que se abrió (la sincronización lo mira para no pisar algo que
  /// se editó mientras hablaba con el otro aparato).
  int get numeroCambios => _cambios;

  /// Borra para siempre una jornada de la papelera. Queda solo una marquita SIN datos
  /// («purgado»): así el otro aparato, al sincronizar, sabe que se borró y no la «resucita».
  void borrarDefinitivo(String clave) {
    final b = borrados[clave];
    if (b == null) return;
    borrados[clave] = {'t': b['t'], 'purgado': true};
    marcarCambio();
  }

  /// Vacía la papelera (todo lo que tenía contenido pasa a «purgado»).
  void vaciarPapelera() {
    var n = 0;
    borrados.updateAll((k, b) {
      if (b['v'] == null) return b;
      n++;
      return {'t': b['t'], 'purgado': true};
    });
    if (n > 0) marcarCambio();
  }

  /// Vuelve a leer el archivo si lo cambió otro (la sincronización en segundo plano del
  /// celular mientras la app estaba en el fondo). Conserva la vista de este aparato.
  bool recargarSiCambioAfuera() {
    final a = almacen;
    if (a == null || !a.cambioAfuera()) return false;
    final (d, _) = a.leer();
    if (d == null) return false;
    final anio = anioActual, mes = mesActual, ent = entornoActual, tema = modoTema;
    final filtroC = filtroContacto, filtroP = filtroPendientes, q = busqueda;
    cargar(d);
    anioActual = anio;
    mesActual = mes;
    if (entornos.containsKey(ent) || ent == 'Todos') entornoActual = ent;
    modoTema = tema;
    filtroContacto = filtroC;
    filtroPendientes = filtroP;
    busqueda = q;
    _cambios++;
    notifyListeners();
    return true;
  }

  // ===================================================================================
  //  FOTO COMPLETA (buildSnapshot): lo que se guarda y lo que sale en el respaldo .json
  // ===================================================================================

  Map<String, dynamic> snapshot({int? ahora}) => {
        'type': 'boccanera_backup_v2',
        'app': 'Agenda de Trabajo - Javier Boccanera',
        'savedAt': ahora ?? DateTime.now().millisecondsSinceEpoch,
        'jobs': [for (final j in jornadas.values) Map<String, dynamic>.from(j)..removeWhere((k, _) => k.startsWith('_'))],
        'locations': lugares,
        'contacts': contactos,
        'profiles': Map<String, String>.of(entornos),
        'originalProfiles': Map<String, String>.of(entornosOriginales),
        'customYears': aniosExtra,
        'themeMode': modoTema,
        'iaPrompt': iaOpciones,
        'view': {'year': anioActual, 'month': mesActual, 'profile': entornoActual},
        'sync': _syncParaGuardar(),
      };

  /// Texto del respaldo .json (como «Exportar respaldo»: con sangría de 2 espacios). Sin la parte
  /// «sync» (papelera, marcas): el respaldo lleva solo los datos.
  String respaldoTexto() => const JsonEncoder.withIndent('  ').convert(snapshot()..remove('sync'));

  // ===================================================================================
  //  GUARDADO AUTOMÁTICO
  // ===================================================================================

  /// Toda modificación de datos pasa por acá (lsSet / rwTx del original).
  void marcarCambio() {
    _cambios++;
    refrescarMarcas();
    sucio = true;
    _indice.clear();
    notifyListeners();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 600), () => guardarAhora());
  }

  /// Guarda ya. Devuelve true si quedó guardado (o si no hay almacén, en las pruebas).
  ///
  /// Si ya hay un guardado en marcha, ESPERA a que termine y vuelve a guardar (así lo último
  /// siempre queda en el archivo: importa al cerrar la ventana o cuando Android manda la app al
  /// fondo). Solo marca «Guardado» si no hubo cambios nuevos mientras se escribía.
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
      // El armado del texto (lo más pesado) se hace en otro hilo, para que la pantalla no se
      // trabe al guardar (en el celular se notaba un saltito después de cada cambio).
      final texto = await Isolate.run(() => const JsonEncoder.withIndent(' ').convert(snap));
      a.escribir(texto, snap);
      savedAt = ahora;
      if (_cambios == version) sucio = false;
      errorGuardado = null;
      notifyListeners();
      return true;
    } catch (e) {
      // No se pudo escribir (disco lleno, carpeta bloqueada...): se avisa en pantalla y se
      // vuelve a intentar solo cada 10 segundos, así nada queda sin guardar cuando se arregle.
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
  // closure arrastraría `this` al contexto que Isolate.run manda al otro hilo, y el guardado
  // fallaría siempre)
  void _reintentarGuardado() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 10), guardarAhora);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ===================================================================================
  //  JORNADAS
  // ===================================================================================

  /// Destinos de una jornada (las muy viejas no tenían lista: se arma con los campos sueltos).
  static List<Map<String, dynamic>> destinosDe(Map j) {
    final d = j['destinations'];
    if (d is List && d.isNotEmpty) return [for (final x in d) if (x is Map) Map<String, dynamic>.from(x)];
    return [
      {'location': j['location'] ?? '', 'altura': j['altura'] ?? '', 'mapLink': j['mapLink'] ?? '', 'contact': j['contact'] ?? '', 'type': j['type'] ?? '', 'startTime': '', 'endTime': '', 'description': ''}
    ];
  }

  static num ingreso(Map j) => numSeguro(j['income']);
  static num gasto(Map j) => numSeguro(j['expense']);

  /// (isPending) a cobrar: sin monto y sin marcar «No se cobra».
  static bool aCobrar(Map j) => j['noCharge'] != true && !(ingreso(j) > 0);

  List<Map<String, dynamic>> get todas => jornadas.values.toList();

  /// (saveJob) guarda una jornada nueva o editada.
  /// Campos de una jornada que maneja ESTA versión de la app (el formulario los escribe todos).
  /// Cómo se cobró la jornada: «Efectivo», «Transferencia» o «Mixto» (null si no se anotó). Campo
  /// opcional 'paymentMethod' (lo agregó la app; el registro original no lo tenía). «Mixto» (dic
  /// 2026: «me pagaron 50 en efectivo y 50 por transferencia») guarda además cuánto fue en
  /// efectivo ('pagoEfectivo') y cuánto por transferencia ('pagoTransferencia' = cobro − efectivo).
  static const mediosDePago = ['Efectivo', 'Transferencia', 'Mixto'];
  static String? medioDePago(Map j) {
    final v = j['paymentMethod'];
    return v is String && mediosDePago.contains(v) ? v : null;
  }

  /// Pago mixto: (efectivo, transferencia). null si no es mixto.
  static (num, num)? desglosePago(Map j) {
    if (medioDePago(j) != 'Mixto') return null;
    final ef = numSeguro(j['pagoEfectivo']);
    final tr = j['pagoTransferencia'] != null ? numSeguro(j['pagoTransferencia']) : (ingreso(j) - ef).clamp(0, double.infinity);
    return (ef, tr);
  }

  /// La forma de pago en palabras: «Efectivo», «Transferencia» o «Mixto: $50.000 en efectivo +
  /// $50.000 por transferencia». null si no se anotó.
  static String? textoPago(Map j, {bool corto = false}) {
    final m = medioDePago(j);
    if (m != 'Mixto') return m;
    final d = desglosePago(j)!;
    if (d.$1 <= 0 && d.$2 <= 0) return 'Mixto';
    return corto ? 'Mixto (${pesos(d.$1)} + ${pesos(d.$2)})' : 'Mixto: ${pesos(d.$1)} en efectivo + ${pesos(d.$2)} por transferencia';
  }

  static const camposConocidos = {'id', 'date', 'profile', 'startTime', 'endTime', 'status', 'income', 'expense', 'noCharge', 'destinations', 'createdAt', 'updatedAt', 'location', 'altura', 'mapLink', 'contact', 'description', 'type', 'paymentMethod', 'pagoEfectivo', 'pagoTransferencia'};

  void guardarJornada(Map<String, dynamic> j) {
    // Si la jornada tenía datos que esta versión no conoce (los agregó una versión más nueva en el
    // otro aparato), se conservan: una versión vieja nunca borra lo que no entiende.
    final viejo = jornadas[j['id']];
    if (viejo != null) {
      for (final e in viejo.entries) {
        if (!camposConocidos.contains(e.key) && !e.key.startsWith('_') && !j.containsKey(e.key)) j[e.key] = e.value;
      }
    }
    jornadas[j['id'] as String] = j;
    marcarCambio();
  }

  void borrarJornada(String id) {
    jornadas.remove(id);
    marcarCambio();
  }

  /// (saveCharge) cargar el cobro o marcar «No se cobra».
  void cargarCobro(String id, {num monto = 0, bool noSeCobra = false, String? pago, num? efectivo}) {
    final j = jornadas[id];
    if (j == null) return;
    j.remove('pagoEfectivo');
    j.remove('pagoTransferencia');
    if (noSeCobra) {
      j['noCharge'] = true;
      j['income'] = 0;
      j.remove('paymentMethod');
    } else {
      j['income'] = limpiarNum(monto);
      j['noCharge'] = false;
      if (pago != null) j['paymentMethod'] = pago;
      if (pago == 'Mixto' && efectivo != null) {
        final ef = limpiarNum(efectivo.clamp(0, monto));
        j['pagoEfectivo'] = ef;
        j['pagoTransferencia'] = limpiarNum(monto - ef);
      }
    }
    j['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
    marcarCambio();
  }

  // ── Vista y filtros (loadJobs) ──

  /// Jornadas que se ven en pantalla, ordenadas por fecha.
  List<Map<String, dynamic>> visibles() {
    final all = todas;
    List<Map<String, dynamic>> f;
    if (filtroContacto != null) {
      final c = filtroContacto!.toLowerCase();
      f = all.where((j) => destinosDe(j).any((d) => listaContactos(d['contact']?.toString()).any((n) => n.toLowerCase() == c))).toList();
    } else {
      f = all;
      if (entornoActual != 'Todos') f = f.where((j) => j['profile'] == entornoActual).toList();
      if (mesActual != 'Todos') f = f.where((j) => _parteFecha(j, 1) == mesActual).toList();
      if (anioActual != 'Todos') f = f.where((j) => _parteFecha(j, 0) == anioActual).toList();
      final q = busqueda.toLowerCase().trim();
      if (q.isNotEmpty) f = f.where((j) => textoBusqueda(j).contains(q)).toList();
    }
    final pend = pendientes();
    if (filtroPendientes && pend.isEmpty) filtroPendientes = false; // updatePendingPill: sin pendientes se apaga el filtro
    if (filtroPendientes && filtroContacto == null) f = pend;
    final orden = [...f];
    // orden estable por fecha (como Array.sort de V8)
    final idx = {for (var i = 0; i < orden.length; i++) orden[i]: i};
    orden.sort((a, b) {
      final c = (a['date'] ?? '').toString().compareTo((b['date'] ?? '').toString());
      return c != 0 ? c : idx[a]!.compareTo(idx[b]!);
    });
    return orden;
  }

  String _parteFecha(Map j, int i) {
    final p = (j['date'] ?? '').toString().split('-');
    return p.length > i ? p[i] : '';
  }

  /// Jornadas a cobrar del entorno actual (de todos los meses y años).
  List<Map<String, dynamic>> pendientes() => todas.where((j) => (entornoActual == 'Todos' || j['profile'] == entornoActual) && aCobrar(j)).toList();

  int get cantidadPendientes => pendientes().length;

  /// (togglePendingFilter) devuelve false si no hay pendientes.
  bool alternarPendientes() {
    if (!filtroPendientes && cantidadPendientes == 0) return false;
    filtroPendientes = !filtroPendientes;
    filtroContacto = null;
    notifyListeners();
    return true;
  }

  void quitarFiltro() {
    filtroContacto = null;
    filtroPendientes = false;
    notifyListeners();
  }

  void verHistorialContacto(String nombre) {
    filtroContacto = nombre;
    notifyListeners();
  }

  void cambiarMes(String m) {
    mesActual = m;
    notifyListeners();
  }

  void cambiarAnio(String y) {
    anioActual = y;
    notifyListeners();
  }

  /// Año y mes de una vez (selector del celular).
  void cambiarPeriodo(String y, String m) {
    anioActual = y;
    mesActual = m;
    notifyListeners();
  }

  /// Flechas ‹ › del celular: mes anterior/siguiente (pasando de año si hace falta, dentro de los
  /// años que existen); con «Todo el año», año anterior/siguiente. Devuelve false si no hay a dónde ir.
  bool puedeMover(int paso) => _destino(paso) != null;
  void moverPeriodo(int paso) {
    final d = _destino(paso);
    if (d != null) cambiarPeriodo(d.$1, d.$2);
  }

  (String, String)? _destino(int paso) {
    final anios = opcionesAnios();
    if (mesActual == 'Todos') {
      if (anioActual == 'Todos') return null;
      final i = anios.indexOf(anioActual) + paso;
      return i >= 0 && i < anios.length ? (anios[i], 'Todos') : null;
    }
    var m = int.parse(mesActual) + paso;
    if (anioActual == 'Todos') return ('Todos', (((m - 1) % 12) + 1).toString().padLeft(2, '0'));
    var y = int.parse(anioActual);
    if (m < 1) {
      m = 12;
      y--;
    } else if (m > 12) {
      m = 1;
      y++;
    }
    if (!anios.contains('$y')) return null;
    return ('$y', m.toString().padLeft(2, '0'));
  }

  void cambiarBusqueda(String q) {
    busqueda = q;
    notifyListeners();
  }

  void cambiarEntorno(String p) {
    entornoActual = p;
    notifyListeners();
  }

  /// Corrige el filtro de pendientes si ya no queda ninguna (updatePendingPill).
  void revisarFiltroPendientes() {
    if (filtroPendientes && cantidadPendientes == 0) filtroPendientes = false;
  }

  // ── Texto de búsqueda (buildSearchIndex) ──
  final Map<Map, String> _indice = HashMap.identity();

  String textoBusqueda(Map j) => _indice[j] ??= _armarTexto(j);

  static String _sinEtiquetas(String? h) => (h ?? '').replaceAll(RegExp(r'<[^>]*>?'), ' ');

  String _armarTexto(Map j) {
    final date = (j['date'] ?? '').toString();
    final d = fechaDe(date);
    final mes = d == null ? '' : mesesLargos[d.month - 1];
    final dia = d == null ? '' : diasSemana[d.weekday - 1];
    final dests = destinosDe(j).map((x) => '${x['location'] ?? ''} ${x['altura'] ?? ''} ${x['type'] ?? ''} ${x['contact'] ?? ''} ${_sinEtiquetas(x['description']?.toString())}').join(' ');
    return '$dests ${j['profile']} ${_sinEtiquetas(j['description']?.toString())} ${j['status']} $date ${fechaCorta(date)} $mes $dia ${jsNum(ingreso(j))} ${jsNum(gasto(j))}'.toLowerCase();
  }

  // ===================================================================================
  //  AÑOS (initCustomYears / syncYearsFromDatabase / handleYearChange)
  // ===================================================================================

  /// Años para el selector, de menor a mayor.
  /// Al abrir la app: el mes y el año de hoy (el entorno elegido se mantiene).
  void irAlMesDeHoy() {
    final hoy = DateTime.now();
    anioActual = hoy.year.toString();
    mesActual = hoy.month.toString().padLeft(2, '0');
    notifyListeners();
  }

  List<String> opcionesAnios() {
    final s = <String>{...aniosExtra, DateTime.now().year.toString()};
    for (final j in jornadas.values) {
      final y = _parteFecha(j, 0);
      if (RegExp(r'^\d{4}$').hasMatch(y)) s.add(y);
    }
    final l = s.toList()..sort();
    return l;
  }

  /// Agrega el año siguiente al mayor. Devuelve el año nuevo.
  String agregarAnio() {
    final ys = opcionesAnios().map(int.parse).toList();
    final nuevo = ((ys.isEmpty ? DateTime.now().year : ys.reduce((a, b) => a > b ? a : b)) + 1).toString();
    if (!aniosExtra.contains(nuevo)) aniosExtra.add(nuevo);
    anioActual = nuevo;
    marcarCambio();
    return nuevo;
  }

  // ===================================================================================
  //  TEMA
  // ===================================================================================

  /// ¿Se ve oscuro ahora? Automático = SEGÚN LA HORA, igual que Música JB: claro de 7:00 a 18:59 y
  /// oscuro de 19:00 a 6:59 (no depende del tema de Windows ni del celular).
  static bool temaOscuro(String modo, [DateTime? ahora]) {
    if (modo == 'dark') return true;
    if (modo == 'light') return false;
    final h = (ahora ?? DateTime.now()).hour;
    return h >= 19 || h < 7;
  }

  /// auto → claro → oscuro → auto. El tema viaja con los datos pero no cuenta como cambio pendiente.
  void alternarTema() => elegirTema(modoTema == 'auto' ? 'light' : (modoTema == 'light' ? 'dark' : 'auto'));

  /// Elegir el tema desde el menú ☰: 'auto', 'light' o 'dark'.
  void elegirTema(String modo) {
    if (modo == modoTema) return;
    modoTema = modo;
    notifyListeners();
    guardarAhora(); // para que el celular no lo olvide si Android cierra la app
  }

  String get etiquetaTema => {'auto': 'Automático', 'light': 'Claro', 'dark': 'Oscuro'}[modoTema] ?? 'Automático';

  // ===================================================================================
  //  ENTORNOS (SECCIÓN 2)
  // ===================================================================================

  String colorEntornoActual() => entornoActual == 'Todos' ? '#3b82f6' : (entornos[entornoActual] ?? '#3b82f6');

  void cambiarColorEntorno(String nombre, String color) {
    entornos[nombre] = color;
    marcarCambio();
  }

  /// Devuelve true si algún color cambió.
  bool restaurarColores() {
    var cambio = false;
    for (final k in entornos.keys.toList()) {
      final o = entornosOriginales[k];
      if (o != null && entornos[k] != o) {
        entornos[k] = o;
        cambio = true;
      }
    }
    if (cambio) marcarCambio();
    return cambio;
  }

  /// null si salió bien; si no, el mensaje de error.
  String? crearEntorno(String nombre) {
    final n = nombre.trim();
    if (n.isEmpty) return 'Nombre vacío.';
    if (entornos.keys.any((p) => p.toLowerCase() == n.toLowerCase())) return 'Ya existe un entorno con ese nombre.';
    final c = colorUnico(entornos.values);
    entornos[n] = c;
    entornosOriginales[n] = c;
    marcarCambio();
    return null;
  }

  String? renombrarEntorno(String viejo, String nuevo) {
    final n = nuevo.trim();
    if (n.isEmpty) return 'Nombre vacío.';
    if (n == viejo) return null;
    if (entornos.keys.any((p) => p.toLowerCase() == n.toLowerCase())) return 'Ya existe un entorno con ese nombre.';
    final nuevoMapa = LinkedHashMap<String, String>.of({});
    entornos.forEach((k, v) => nuevoMapa[k == viejo ? n : k] = v);
    // el nombre nuevo queda al final, como en el original (se agrega y se borra el viejo)
    final color = nuevoMapa.remove(n)!;
    nuevoMapa[n] = color;
    entornos = nuevoMapa;
    _renombrarEntornoEnLugares(viejo, n);
    if (entornosOriginales.containsKey(viejo)) {
      entornosOriginales[n] = entornosOriginales.remove(viejo)!;
    }
    if (entornoActual == viejo) entornoActual = n;
    for (final j in jornadas.values) {
      if (j['profile'] == viejo) j['profile'] = n;
    }
    marcarCambio();
    return null;
  }

  int jornadasDeEntorno(String p) => jornadas.values.where((j) => j['profile'] == p).length;

  /// Borra un entorno sin jornadas, o pasa sus jornadas a [destino] y lo borra.
  void borrarEntorno(String p, {String? destino}) {
    _renombrarEntornoEnLugares(p, destino);
    entornos.remove(p);
    entornosOriginales.remove(p);
    if (destino != null) {
      for (final j in jornadas.values) {
        if (j['profile'] == p) j['profile'] = destino;
      }
    }
    if (entornoActual == p) entornoActual = 'Todos';
    marcarCambio();
  }

  /// (renameLocationProfile) los lugares acompañan al entorno renombrado o borrado (null = se quita).
  void _renombrarEntornoEnLugares(String viejo, String? nuevo) {
    for (final l in lugares) {
      final ps = l['profiles'];
      if (ps is List && ps.contains(viejo)) {
        final s = <String>[];
        for (final x in ps) {
          final v = x == viejo ? nuevo : x?.toString();
          if (v != null && v.isNotEmpty && !s.contains(v)) s.add(v);
        }
        l['profiles'] = s;
      }
    }
  }

  // ===================================================================================
  //  LUGARES FRECUENTES
  // ===================================================================================

  /// [indice] -1 = nuevo. Si se corrigió la calle o la altura de un lugar que ya estaba, los
  /// contactos que tenían esa dirección pasan a la nueva (siguen relacionados).
  void guardarLugar(int indice, Map<String, dynamic> l) {
    if (indice > -1 && indice < lugares.length) {
      final viejo = lugares[indice];
      final calleV = nombreLugar(viejo), altV = (viejo['altura'] ?? '').toString();
      final calleN = nombreLugar(l), altN = (l['altura'] ?? '').toString();
      if (!mismaDireccion(calleV, altV, calleN, altN)) {
        for (final c in contactos) {
          final ds = direccionesDe(c);
          if (!ds.any((d) => mismaDireccion(d['street'], d['altura'], calleV, altV))) continue;
          _ponerDirecciones(c, [for (final d in ds) mismaDireccion(d['street'], d['altura'], calleV, altV) ? {...d, 'street': calleN, 'altura': altN} : d]);
        }
      }
      lugares[indice] = l;
    } else {
      lugares.add(l);
    }
    marcarCambio();
  }

  void borrarLugar(int i) {
    lugares.removeAt(i);
    marcarCambio();
  }

  /// (toggleLocProfile) tocar el punto de un entorno en la lista.
  void alternarEntornoLugar(int i, String p) {
    final l = lugares[i];
    final set = <String>{...((l['profiles'] as List?) ?? const []).map((e) => e.toString())};
    if (!set.remove(p)) set.add(p);
    l['profiles'] = entornos.keys.where(set.contains).toList();
    marcarCambio();
  }

  // ===================================================================================
  //  CONTACTOS
  // ===================================================================================

  /// Un contacto leído (del archivo, de un respaldo o de la sincronización) con sus direcciones
  /// en la forma nueva (los de antes tenían un solo texto 'place').
  Map<String, dynamic> _conDirecciones(Map<String, dynamic> original) {
    final c = Map<String, dynamic>.from(original); // (no toca el mapa que llegó: puede ser de un respaldo)
    if (c['addresses'] is List) {
      _ponerDirecciones(c, direccionesDe(c));
    } else if ((c['place'] ?? '').toString().trim().isNotEmpty) {
      _ponerDirecciones(c, direccionesDe(c, lugares));
    }
    return c;
  }

  static void _ponerDirecciones(Map c, List<Map<String, String>> ds) {
    if (ds.isEmpty) {
      c.remove('addresses');
      c.remove('place');
    } else {
      c['addresses'] = ds;
      c['place'] = textoDireccion(ds.first);
    }
  }

  /// Sus direcciones (calle + altura), ya separadas.
  List<Map<String, String>> direccionesContacto(Map c) => direccionesDe(c, lugares);

  /// Los contactos que están en esa dirección (los de un lugar, o los de una parada).
  List<Map<String, dynamic>> contactosEn(String calle, String altura) =>
      contactos.where((c) => direccionesDe(c, lugares).any((d) => mismaDireccion(d['street'], d['altura'], calle, altura))).toList();

  /// El Lugar Frecuente de esa dirección (para su mapa), o null.
  Map<String, dynamic>? lugarDe(String calle, String altura) {
    for (final l in lugares) {
      if (mismaDireccion(nombreLugar(l), l['altura'], calle, altura)) return l;
    }
    return null;
  }

  /// null si salió bien; si no, el mensaje. [indice] -1 = nuevo.
  /// [apellido] (dic 2026, lo trae la ventana única de Contactos por lib/serie/frecuentes_serie.
  /// dart): null = el que ya tenía queda igual.
  String? guardarContacto(int indice, {required String nombre, required String telefono, required String descripcion, required List<Map<String, String>> direcciones, String? apellido}) {
    final name = nombre.trim();
    if (name.isEmpty) return 'El nombre es obligatorio.';
    // (el mismo nombre sin tildes, mayúsculas ni puntos es el mismo contacto: no se repite)
    final existe = contactos.indexWhere((c) => normalFrec(c['name'].toString()) == normalFrec(name));
    final previo = indice > -1 && indice < contactos.length ? contactos[indice]['apellido'] : null;
    final ap = (apellido ?? (previo is String ? previo : '')).trim();
    final c = <String, dynamic>{'name': name, 'phone': telefono.trim(), 'description': descripcion, if (ap.isNotEmpty) 'apellido': ap};
    _ponerDirecciones(c, direccionesDe({'addresses': direcciones}));
    if (indice > -1) {
      if (existe != -1 && existe != indice) return 'Ya existe otro contacto con ese nombre.';
      final viejo = contactos[indice]['name'].toString();
      contactos[indice] = c;
      if (viejo != name) {
        bool mismo(String v) => v.toLowerCase() == viejo.toLowerCase();
        String cambiar(String? v) {
          final l = listaContactos(v);
          if (!l.any(mismo)) return v ?? '';
          return l.map((n) => mismo(n) ? name : n).join('; ');
        }
        for (final j in jornadas.values) {
          final ds = j['destinations'];
          if (ds is List) {
            for (final d in ds) {
              if (d is Map) d['contact'] = cambiar(d['contact']?.toString());
            }
          }
          if (j['contact'] is String) j['contact'] = cambiar(j['contact'] as String);
        }
        if (filtroContacto != null && mismo(filtroContacto!)) filtroContacto = name;
      }
    } else {
      if (existe != -1) return 'Este contacto ya existe.';
      contactos.add(c);
    }
    marcarCambio();
    return null;
  }

  /// Cuántas veces se importó un respaldo (lib/serie/frecuentes_serie.dart: después de importar
  /// se UNEN los contactos de las secciones, en vez de tomar lo que faltó como borrado).
  int importaciones = 0;

  /// UN SOLO contacto por nombre (sin tildes, mayúsculas ni puntos: «Admin. Bratter» = «admin
  /// bratter») y UN SOLO lugar por dirección. Los repetidos se juntan en uno —el primero en orden
  /// alfabético, así la PC y el celular eligen el mismo—: lo vacío se completa con el otro, las
  /// direcciones y los entornos se suman, un teléfono distinto pasa a la nota («Otro teléfono»)
  /// y las jornadas que nombraban al que sobra pasan al que queda. Nada se pierde. Devuelve si
  /// cambió algo ([avisar]: false cuando el que llama ya guarda y avisa).
  bool unirRepetidos({bool avisar = true}) {
    var cambio = false;
    String juntarNota(Object? a, Object? b) {
      final x = (a ?? '').toString(), y = (b ?? '').toString();
      final tx = normalizar(notaATextoPlano(x)), ty = normalizar(notaATextoPlano(y));
      if (ty.isEmpty || tx.contains(ty)) return x;
      if (tx.isEmpty || ty.contains(tx)) return y;
      return '$x<br>$y';
    }

    // lugares
    String claveL(Map l) => '${normalFrec(nombreLugar(l))}|${(l['altura'] ?? '').toString().trim()}';
    final gruposL = <String, List<Map<String, dynamic>>>{};
    for (final l in lugares) {
      if (nombreLugar(l).trim().isEmpty) continue;
      gruposL.putIfAbsent(claveL(l), () => []).add(l);
    }
    for (final g in gruposL.values.where((g) => g.length > 1)) {
      // (orden fijo: por nombre y, si es el mismo, el que ya estaba primero)
      final pos = {for (final (i, l) in lugares.indexed) identityHashCode(l): i};
      int orden(Map a, Map b) {
        final c = claveLugar(a).compareTo(claveLugar(b));
        return c != 0 ? c : pos[identityHashCode(a)]!.compareTo(pos[identityHashCode(b)]!);
      }
      g.sort(orden);
      final q = g.first;
      for (final o in g.skip(1)) {
        if ((q['link'] ?? '').toString().isEmpty && (o['link'] ?? '').toString().isNotEmpty) q['link'] = o['link'];
        q['description'] = juntarNota(q['description'], o['description']);
        final ps = <String>{...((q['profiles'] as List?) ?? const []).map((e) => '$e'), ...((o['profiles'] as List?) ?? const []).map((e) => '$e')};
        q['profiles'] = ps.toList();
        lugares.remove(o);
      }
      cambio = true;
    }
    // contactos
    final gruposC = <String, List<Map<String, dynamic>>>{};
    for (final c in contactos) {
      final n = normalFrec((c['name'] ?? '').toString());
      if (n.isEmpty) continue;
      gruposC.putIfAbsent(n, () => []).add(c);
    }
    for (final g in gruposC.values.where((g) => g.length > 1)) {
      final pos = {for (final (i, c) in contactos.indexed) identityHashCode(c): i};
      g.sort((a, b) {
        final c = '${a['name']}'.compareTo('${b['name']}');
        return c != 0 ? c : pos[identityHashCode(a)]!.compareTo(pos[identityHashCode(b)]!);
      });
      final q = g.first;
      final nombre = '${q['name']}';
      final dirs = [...direccionesDe(q, lugares)];
      for (final o in g.skip(1)) {
        if ('${q['apellido'] ?? ''}'.trim().isEmpty && '${o['apellido'] ?? ''}'.trim().isNotEmpty) q['apellido'] = o['apellido'];
        final tq = (q['phone'] ?? '').toString().trim(), to = (o['phone'] ?? '').toString().trim();
        String dig(String t) => t.replaceAll(RegExp(r'\D'), '');
        if (tq.isEmpty) {
          q['phone'] = to;
        } else if (dig(to).isNotEmpty && dig(to) != dig(tq) && !dig(notaATextoPlano('${q['description'] ?? ''}')).contains(dig(to))) {
          q['description'] = juntarNota(q['description'], 'Otro teléfono: $to');
        }
        q['description'] = juntarNota(q['description'], o['description']);
        for (final d in direccionesDe(o, lugares)) {
          final i = dirs.indexWhere((x) => mismaDireccion(x['street'], x['altura'], d['street'], d['altura']));
          if (i < 0) {
            dirs.add(d);
          } else if ((dirs[i]['label'] ?? '').isEmpty && (d['label'] ?? '').isNotEmpty) {
            dirs[i] = {...dirs[i], 'label': d['label']!};
          }
        }
        // las jornadas que lo nombraban pasan al que queda
        final viejo = normalFrec('${o['name']}');
        String cambiar(String? v) {
          final l = listaContactos(v);
          if (!l.any((n) => normalFrec(n) == viejo)) return v ?? '';
          final out = <String>[];
          for (final n in l) {
            final m = normalFrec(n) == viejo ? nombre : n;
            if (!out.any((x) => x.toLowerCase() == m.toLowerCase())) out.add(m);
          }
          return out.join('; ');
        }
        for (final j in jornadas.values) {
          final ds = j['destinations'];
          if (ds is List) {
            for (final d in ds) {
              if (d is Map && d['contact'] is String) d['contact'] = cambiar(d['contact'] as String);
            }
          }
          if (j['contact'] is String) j['contact'] = cambiar(j['contact'] as String);
        }
        contactos.remove(o);
      }
      _ponerDirecciones(q, dirs);
      cambio = true;
    }
    if (cambio && avisar) marcarCambio();
    return cambio;
  }

  void borrarContacto(int i) {
    contactos.removeAt(i);
    marcarCambio();
  }

  /// Contacto creado desde el formulario («Crear nuevo: …»), sin teléfono. Si la parada ya tiene
  /// dirección, queda con esa dirección (así la próxima vez aparece como contacto de ese lugar).
  void crearContactoRapido(String nombre, {String calle = '', String altura = ''}) {
    if (contactos.any((c) => c['name'].toString().toLowerCase() == nombre.toLowerCase())) return;
    final c = <String, dynamic>{'name': nombre, 'phone': '', 'description': ''};
    if (calle.trim().isNotEmpty && !esNA(calle)) _ponerDirecciones(c, [{'street': calle.trim(), 'altura': altura.trim()}]);
    contactos.add(c);
    marcarCambio();
  }

  Map<String, dynamic>? contactoPorNombre(String n) {
    for (final c in contactos) {
      if (c['name'].toString().toLowerCase() == n.toLowerCase()) return c;
    }
    return null;
  }

  int trabajosDeContacto(String nombre) => jornadas.values.where((j) => destinosDe(j).any((d) => listaContactos(d['contact']?.toString()).any((n) => n.toLowerCase() == nombre.toLowerCase()))).length;

  // ===================================================================================
  //  PROMPT DE LA IA
  // ===================================================================================

  void cambiarOpcionIA(String k, bool v) {
    iaOpciones = {...iaOpciones, k: v};
    _iaGuardado = true;
    marcarCambio();
  }

  bool get iaGuardado => _iaGuardado;

  // ===================================================================================
  //  IMPORTAR (applySnapshot)
  // ===================================================================================

  /// mode 'replace': deja todo EXACTAMENTE como el respaldo. 'merge': suma lo del respaldo.
  void aplicarRespaldo(Respaldo snap, String modo) {
    if (modo == 'replace') jornadas.clear();
    for (final j in snap.jobs) {
      final id = j['id'] as String;
      // SUMAR (auditoría dic 2026): si la jornada ya está y la de acá es MÁS NUEVA (la editaste
      // después de hacer ese respaldo), queda la de acá. Antes el respaldo la pisaba con la
      // versión vieja y se perdía lo último que habías cambiado.
      final ya = jornadas[id];
      if (modo != 'replace' && ya != null && numSeguro(ya['updatedAt']) > numSeguro(j['updatedAt'])) continue;
      jornadas[id] = j;
    }
    if (modo == 'replace') {
      if (snap.locations != null) lugares = snap.locations!;
      if (snap.contacts != null) contactos = [for (final c in snap.contacts!) _conDirecciones(c)];
      if (snap.profiles != null) {
        entornos = LinkedHashMap.of(snap.profiles!);
        entornosOriginales = LinkedHashMap.of(snap.originalProfiles ?? snap.profiles!);
      }
      if (snap.customYears != null) aniosExtra = [...snap.customYears!];
      if (snap.themeMode != null) modoTema = snap.themeMode!;
      if (snap.iaPrompt != null) {
        iaOpciones = {...snap.iaPrompt!};
        _iaGuardado = true;
      }
    } else {
      // (los del respaldo se AGREGAN todos y después unirRepetidos —abajo— junta cada uno con
      // el que ya estaba: lo que ya tenías manda y el respaldo completa lo que te faltaba —un
      // teléfono, el link del mapa, una dirección—, en vez de ignorarlo)
      if (snap.locations != null) lugares.addAll(snap.locations!);
      if (snap.contacts != null) contactos.addAll([for (final c in snap.contacts!) _conDirecciones(c)]);
      if (snap.profiles != null) {
        snap.profiles!.forEach((p, c) {
          if (!entornos.containsKey(p)) {
            entornos[p] = c;
            entornosOriginales[p] = snap.originalProfiles?[p] ?? c;
          }
        });
      }
      if (snap.customYears != null) {
        for (final y in snap.customYears!) {
          if (!aniosExtra.contains(y)) aniosExtra.add(y);
        }
      }
    }
    unirRepetidos(avisar: false);
    importaciones++;
    if (entornoActual != 'Todos' && !entornos.containsKey(entornoActual)) entornoActual = 'Todos';
    filtroContacto = null;
    if (anioActual != 'Todos' && !opcionesAnios().contains(anioActual)) anioActual = DateTime.now().year.toString();
    marcarCambio();
  }
}
