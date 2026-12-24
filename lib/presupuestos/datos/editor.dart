// =====================================================================================
//  EDITOR — LA BASE DE DATOS DE PRESUPUESTOS (todos adentro de la app, guardados solos)
// =====================================================================================
//  Como las otras apps JB: TODOS los presupuestos viven adentro de la app y se guardan solos en
//  un archivo (presupuestos.json, ver almacen.dart). El único respaldo es UN .json con todo
//  («Exportar respaldo»). El PDF de cada presupuesto se sigue descargando para el cliente.
//
//  QUÉ GUARDA
//    · [lista]        los presupuestos (cada uno con id, estado, creado, modificado, pdf).
//    · [borrados]     la PAPELERA: lo eliminado, con su contenido, 180 días (después se olvida).
//                     Eliminar «para siempre» deja solo la marca (sin contenido), para que la
//                     sincronización no lo resucite desde el otro aparato.
//    · [misDatos]     Mis datos (columna «Electricista») y [aclaraciones] (las del pie): con eso
//                     arranca cada presupuesto NUEVO. Se actualizan solos cuando se editan en
//                     cualquier presupuesto.
//    · [historial]    versiones que perdieron en una sincronización (por si hace falta recuperar).
//    · [contactos] y [lugares]: CONTACTOS Y LUGARES FRECUENTES (ver frecuentes.dart). Se arman
//                     solos con cada presupuesto (aprender) y se editan a mano. Lo eliminado a mano
//                     queda marcado en [borrados] («c:» / «l:») y no se vuelve a aprender.
//
//  LA PANTALLA
//    · [actual] = el presupuesto abierto en el editor (null = se está mirando la LISTA).
//    · [version] sube cuando cambia QUÉ presupuesto está abierto (o lo cambió la sincronización):
//      el formulario se vuelve a armar desde cero.
//    · Un presupuesto NUEVO que se cierra sin nada del trabajo ni del cliente (aunque se hayan
//      tocado Mis datos, o se haya escrito y borrado) no queda en la lista.
//
//  CADA CAMBIO: marca el presupuesto como modificado ahora, suma [numeroCambios] (la
//  sincronización lo usa para saber si hay algo para mandar), guarda un instante después y avisa
//  a la pantalla.
//
//  SINCRONIZACIÓN: estadoSincro() / aplicarEstadoSincro() en el formato de lib/datos/sincro.dart
//  (claves «p:<id>» para cada presupuesto, «c:<id>» cada contacto, «l:<id>» cada lugar y
//  «d:datos» para Mis datos y las aclaraciones).
// =====================================================================================

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'almacen.dart';
import 'frecuentes.dart';
import 'presupuesto.dart';

/// Formato del archivo de datos y del respaldo.
const formatoBase = 'boccanera_presupuestos_v1';

/// Lo eliminado queda en la papelera estos días.
const diasPapelera = 180;
const maxPresupuestos = 20000, maxHistorial = 60;

/// Lo que se leyó de un respaldo (o del archivo de datos), ya validado.
class Base {
  Base({required this.lista, required this.borrados, required this.misDatos, required this.aclaraciones, this.marcaDatos = 0, this.historial = const [], this.contactos = const [], this.lugares = const [], this.conFrecuentes = false});
  final List<Presupuesto> lista;
  final List<Contacto> contactos;
  final List<Lugar> lugares;
  /// ¿El archivo ya tenía contactos y lugares? (uno de antes no: se aprenden de los presupuestos)
  final bool conFrecuentes;
  final Map<String, Map<String, dynamic>> borrados;
  final Map<String, String> misDatos;
  final List<Extra> aclaraciones;
  final int marcaDatos;
  final List<Map<String, dynamic>> historial;
}

/// Una entrada del historial (una versión que perdió en una sincronización), validada: la clave,
/// las horas y el contenido, en el formato de lo que guarda (presupuesto, contacto, lugar o Mis
/// datos). Lo que no se entiende se descarta.
Map<String, dynamic>? _entradaHistorial(Map h) {
  final clave = h['clave'];
  if (clave is! String || clave.length > 100) return null;
  final v = h['v'];
  Object? limpio;
  if (clave.startsWith('p:')) {
    limpio = v is Map ? leerPresupuesto({...v, 'type': formatoPresupuesto})?.p.toJsonBase() : null;
  } else if (clave.startsWith('c:')) {
    limpio = Contacto.leer(v)?.toJson();
  } else if (clave.startsWith('l:')) {
    limpio = Lugar.leer(v)?.toJson();
  } else if (clave == 'd:datos' && v is Map) {
    limpio = {
      for (final e in v.entries)
        if (e.key is String && (e.key as String).length <= 40 && (e.value is String || e.value is num || e.value is List || e.value is Map)) e.key as String: _sinExcesos(e.value, 3),
    };
  }
  if (limpio == null) return null;
  return {
    'clave': clave,
    'm': horaValida(h['m']) ?? 0,
    'cuando': horaValida(h['cuando']) ?? 0,
    if (horaValida(h['ganador']) != null) 'ganador': horaValida(h['ganador']),
    if (h['de'] == 'a' || h['de'] == 'b') 'de': h['de'],
    'v': limpio,
  };
}

/// Copia de un valor de un .json con tope de profundidad y de largo (textos, listas y mapas).
Object? _sinExcesos(Object? v, int nivel) {
  if (v is String) return v.length > maxTexto ? v.substring(0, maxTexto) : v;
  if (v is num || v is bool || v == null) return v is double && !v.isFinite ? null : v;
  if (nivel <= 0) return null;
  if (v is List) return [for (final x in v.take(maxExtras)) _sinExcesos(x, nivel - 1)];
  if (v is Map) {
    return {
      for (final e in v.entries.take(maxExtras))
        if (e.key is String) e.key as String: _sinExcesos(e.value, nivel - 1),
    };
  }
  return null;
}

/// Lee un respaldo (o el archivo de datos) y lo valida entero. null si no es un respaldo.
Base? leerBase(Object? d) {
  // (nunca tira error: un archivo raro es «no es un respaldo», no una app que no arranca)
  try {
    return _leerBase(d);
  } catch (_) {
    return null;
  }
}

Base? _leerBase(Object? d) {
  if (d is! Map || d['type'] != formatoBase) return null;
  String str(Object? v) {
    final s = v is String ? v : (v == null || v is Map || v is List ? '' : '$v');
    return s.length > maxTexto ? s.substring(0, maxTexto) : s;
  }

  final lista = <Presupuesto>[];
  final ids = <String>{};
  for (final x in (d['presupuestos'] is List ? d['presupuestos'] as List : const []).take(maxPresupuestos)) {
    final l = leerPresupuesto(x is Map ? {...x, 'type': formatoPresupuesto} : null);
    if (l == null) continue;
    // (un id repetido dentro del mismo archivo: el segundo recibe uno nuevo)
    if (!ids.add(l.p.id)) {
      l.p.id = idNuevo();
      ids.add(l.p.id);
    }
    lista.add(l.p);
  }
  final borrados = <String, Map<String, dynamic>>{};
  final b = d['borrados'];
  if (b is Map) {
    for (final e in b.entries.take(maxPresupuestos)) {
      final k = '${e.key}';
      final v = e.value;
      final t = v is Map ? horaValida(v['t']) : null;
      if (k.length < 3 || !idValido.hasMatch(k.substring(2)) || t == null) continue;
      v as Map;
      if (k.startsWith('p:')) {
        if (ids.contains(k.substring(2))) continue;
        final l = v['v'] is Map ? leerPresupuesto({...(v['v'] as Map), 'type': formatoPresupuesto, 'id': k.substring(2)}) : null;
        borrados[k] = {'t': t, if (l != null) 'v': l.p.toJsonBase(), if (l == null) 'purgado': true};
      } else if (k.startsWith('c:')) {
        // (contacto eliminado a mano: se guarda cómo era, para no volver a aprenderlo)
        final c = Contacto.leer(v['v'], id: k.substring(2));
        borrados[k] = {'t': t, if (c != null) 'v': c.toJson()};
      } else if (k.startsWith('l:')) {
        final l = Lugar.leer(v['v'], id: k.substring(2));
        borrados[k] = {'t': t, if (l != null) 'v': l.toJson()};
      }
    }
  }
  final contactos = <Contacto>[], lugares = <Lugar>[];
  final idsC = <String>{}, idsL = <String>{};
  // (AUDITORÍA dic 2026: un contacto que está Y figura como borrado —se volvió a agregar con el
  //  mismo id— vale si es más nuevo que el borrado; antes se descartaba siempre y un respaldo
  //  así perdía ese contacto al importarlo)
  bool vale(String k, int modificado) {
    final b = borrados[k];
    if (b == null) return true;
    if (modificado > (b['t'] as num)) {
      borrados.remove(k);
      return true;
    }
    return false;
  }

  for (final x in (d['contactos'] is List ? d['contactos'] as List : const []).take(maxFrecuentes)) {
    final c = Contacto.leer(x);
    if (c == null || !vale('c:${c.id}', c.modificado)) continue;
    if (!idsC.add(c.id)) c.id = idNuevo();
    contactos.add(c);
  }
  for (final x in (d['lugares'] is List ? d['lugares'] as List : const []).take(maxFrecuentes)) {
    final l = Lugar.leer(x);
    if (l == null || !vale('l:${l.id}', l.modificado)) continue;
    if (!idsL.add(l.id)) l.id = idNuevo();
    lugares.add(l);
  }
  final md = d['misDatos'];
  final ac = d['aclaraciones'];
  final hist = d['historial'];
  final marca = d['marcaDatos'];
  return Base(
    lista: lista,
    borrados: borrados,
    misDatos: {for (final k in clavesMe) k: str(md is Map ? md[k] : null)},
    aclaraciones: ac is List ? [for (final x in ac.whereType<Map>().take(maxExtras)) Extra(text: str(x['text']), link: str(x['link']))] : [for (final t in extrasDeSiempre) Extra(text: t)],
    marcaDatos: horaValida(marca) ?? 0,
    historial: hist is List ? [for (final h in hist.whereType<Map>().take(maxHistorial)) ?_entradaHistorial(h)] : const [],
    contactos: contactos,
    lugares: lugares,
    conFrecuentes: d['contactos'] is List || d['lugares'] is List,
  );
}

/// Resultado de sumar presupuestos (importar).
class Sumados {
  int nuevos = 0, actualizados = 0, repetidos = 0, invalidos = 0;
  String texto() {
    String n(int c, String uno, String varios) => '$c ${c == 1 ? uno : varios}';
    final p = [
      if (nuevos > 0) n(nuevos, 'presupuesto nuevo', 'presupuestos nuevos'),
      if (actualizados > 0) n(actualizados, 'actualizado', 'actualizados'),
      if (repetidos > 0) n(repetidos, 'ya estaba', 'ya estaban'),
      if (invalidos > 0) n(invalidos, 'archivo que no es un presupuesto', 'archivos que no son presupuestos'),
    ];
    return p.isEmpty ? 'No había nada para agregar' : p.join(' · ');
  }
}

/// Un cliente ya usado (para autocompletar): sus datos del presupuesto más reciente.
class ClienteConocido {
  ClienteConocido(this.datos, this.veces);
  final Map<String, String> datos;
  final int veces;
  String get nombre => datos['name'] ?? '';
}

/// Un ítem ya usado (para autocompletar): la descripción y el último precio que se le puso.
class ItemConocido {
  ItemConocido(this.desc, this.precio, this.veces);
  final String desc, precio;
  final int veces;
}

/// Texto para comparar sin mayúsculas, tildes ni espacios de más.
String normal(String s) {
  const de = 'áàäâéèëêíìïîóòöôúùüûñ', a = 'aaaaeeeeiiiioooouuuun';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().trim().split('')) {
    final i = de.indexOf(ch);
    b.write(i >= 0 ? a[i] : ch);
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ');
}

class Editor extends ChangeNotifier {
  /// [inicial]: para las pruebas, un presupuesto ya abierto.
  Editor({this.almacen, Presupuesto? inicial}) {
    if (inicial != null) {
      lista.add(inicial);
      actual = inicial;
      misDatos = Map.of(inicial.me);
    }
  }

  final Almacen? almacen;

  // ── Los datos ──
  final List<Presupuesto> lista = [];
  final Map<String, Map<String, dynamic>> borrados = {};
  Map<String, String> misDatos = {for (final k in clavesMe) k: ''};
  List<Extra> aclaraciones = [for (final t in extrasDeSiempre) Extra(text: t)];
  int marcaDatos = 0;
  List<Map<String, dynamic>> historial = [];
  final List<Contacto> contactos = [];
  final List<Lugar> lugares = [];

  // ── La pantalla ──
  Presupuesto? actual;
  Presupuesto get p => actual!;
  int version = 0;
  String? _recienCreado;

  /// 'auto' (oscuro de 19 a 7, el predeterminado), 'light' o 'dark'. Es de este aparato.
  String modoTema = 'auto';

  /// Cuántos cambios se hicieron desde que se abrió la app (la sincronización lo mira).
  int numeroCambios = 0;

  /// Cuándo se guardó por última vez, y si el último intento falló (disco lleno, sin permiso…):
  /// el encabezado lo muestra en rojo en vez de «Guardado».
  DateTime? guardado;
  bool errorAlGuardar = false;

  /// El archivo de datos estaba TRABADO al abrir la app (otro programa no dejaba leerlo): la app
  /// arranca sin guardar nada, para no pisar los presupuestos que no pudo leer. Se avisa en
  /// pantalla (inicio.dart) y se arregla cerrando y volviendo a abrir la app.
  String? trabado;

  Timer? _t;

  /// PC: carpeta donde se descargan los PDF (null = Descargas) y si cada presupuesto va en su
  /// propia subcarpeta «FECHA - DIRECCIÓN - CLIENTE - TRABAJO» (como su carpeta de Drive).
  String? carpetaDestino;
  bool subcarpeta = false;

  static bool temaOscuro(String modo, [DateTime? ahora]) {
    if (modo == 'dark') return true;
    if (modo == 'light') return false;
    final h = (ahora ?? DateTime.now()).hour;
    return h >= 19 || h < 7;
  }

  static int get _ahora => DateTime.now().millisecondsSinceEpoch;

  /// La hora de un cambio: ahora, pero SIEMPRE después de la anterior (si la hora del aparato fue
  /// para atrás, el cambio igual tiene que ganarle a lo que había al sincronizar).
  static int _despues(int antes) {
    final a = _ahora;
    return a > antes ? a : antes + 1;
  }

  // ── Abrir y guardar ─────────────────────────────────────────────────────────────

  /// Al abrir la app: los presupuestos guardados. La primera vez con esta versión, el borrador de
  /// la versión anterior (la que no tenía base de datos) pasa a ser un presupuesto de la lista.
  void abrir() {
    final pref = almacen?.leerPreferencias() ?? const {};
    final c = pref['carpeta'];
    if (c is String && c.isNotEmpty && c.length < 1000) carpetaDestino = c;
    subcarpeta = pref['subcarpeta'] == true;
    final t = pref['tema'];
    if (t is String && const ['auto', 'light', 'dark'].contains(t)) modoTema = t;
    Map<String, dynamic>? crudo;
    try {
      crudo = almacen?.leer(valido: (d) => leerBase(d) != null);
    } on AlmacenTrabado catch (e) {
      trabado = '$e';
      errorAlGuardar = true;
      version++;
      return;
    }
    final base = leerBase(crudo);
    if (base != null) {
      _cargar(base);
      // (un archivo de antes de los contactos y lugares frecuentes: se arman con lo que ya hay)
      if (!base.conFrecuentes && aprenderTodo()) guardarAhora();
      // (contactos / lugares repetidos de versiones anteriores: quedan en uno solo)
      if (unirRepetidos()) guardarAhora();
    } else {
      // migración desde la versión con «borrador» (un solo presupuesto)
      final viejo = leerPresupuesto(almacen?.leerBorradorViejo());
      if (viejo != null) {
        if (viejo.themeMode != null && t == null) modoTema = viejo.themeMode!;
        misDatos = Map.of(viejo.p.me);
        if (viejo.p.extras.isNotEmpty) aclaraciones = [for (final e in viejo.p.extras) Extra(text: e.text, link: e.link)];
        if (misDatos.values.any((v) => v.trim().isNotEmpty)) marcaDatos = _despues(marcaDatos);
        if (viejo.p.tieneContenido) lista.add(viejo.p);
        aprenderTodo();
        guardarAhora();
      }
    }
    _olvidarViejos();
    version++;
  }

  void _cargar(Base b) {
    lista
      ..clear()
      ..addAll(b.lista);
    borrados
      ..clear()
      ..addAll(b.borrados);
    misDatos = b.misDatos;
    aclaraciones = b.aclaraciones;
    marcaDatos = b.marcaDatos;
    historial = [...b.historial];
    contactos
      ..clear()
      ..addAll(b.contactos);
    lugares
      ..clear()
      ..addAll(b.lugares);
  }

  /// La papelera se olvida a los 180 días.
  void _olvidarViejos() {
    final limite = _ahora - diasPapelera * 86400000;
    borrados.removeWhere((_, b) => (b['t'] as num) < limite);
    if (historial.length > maxHistorial) historial = historial.sublist(historial.length - maxHistorial);
  }

  /// Todo, en el formato del archivo de datos y del respaldo.
  Map<String, dynamic> base() => {
        'type': formatoBase,
        'savedAt': _ahora,
        'misDatos': misDatos,
        'aclaraciones': [for (final e in aclaraciones) e.toJson()],
        'marcaDatos': marcaDatos,
        'presupuestos': [
          for (final x in lista)
            if (!(x.id == _recienCreado && !x.tieneContenido)) x.toJsonBase(),
        ],
        'contactos': [for (final c in contactos) c.toJson()],
        'lugares': [for (final l in lugares) l.toJson()],
        'borrados': borrados,
        'historial': historial,
      };

  String respaldoTexto() => const JsonEncoder.withIndent(' ').convert(base());

  void _programarGuardado() {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 400), guardarAhora);
  }

  /// Guarda ya (al cerrar, al ir al fondo, antes de descargar o sincronizar).
  Future<void> guardarAhora() async {
    _t?.cancel();
    final a = almacen;
    if (a == null || trabado != null) return;
    final antes = errorAlGuardar;
    try {
      a.escribir(jsonEncode(base()));
      guardado = DateTime.now();
      errorAlGuardar = false;
    } catch (_) {
      errorAlGuardar = true;
      // (disco lleno, archivo trabado un momento…: se vuelve a intentar solo en unos segundos,
      // aunque no se toque nada más; lo de la memoria no se pierde mientras la app esté abierta)
      _t = Timer(const Duration(seconds: 5), guardarAhora);
    }
    if (antes != errorAlGuardar) notifyListeners();
  }

  void _preferencias() => almacen?.escribirPreferencias({'carpeta': carpetaDestino, 'subcarpeta': subcarpeta, 'tema': modoTema});

  void cambiarDestino({String? carpeta, bool? sub, bool volverADescargas = false}) {
    if (volverADescargas) {
      carpetaDestino = null;
    } else if (carpeta != null) {
      carpetaDestino = carpeta;
    }
    if (sub != null) subcarpeta = sub;
    _preferencias();
    notifyListeners();
  }

  /// El tema es de este aparato (no viaja en el respaldo ni en la sincronización).
  void cambiarTema(String modo) {
    modoTema = modo;
    _preferencias();
    notifyListeners();
  }

  // ── Cambios en el presupuesto abierto ─────────────────────────────────────────

  void _tocado(Presupuesto x) {
    x.modificado = _despues(x.modificado);
    numeroCambios++;
    _programarGuardado();
  }

  /// Algo cambió en el formulario del presupuesto abierto.
  void cambio() {
    final x = actual;
    if (x == null) return;
    _tocado(x);
    notifyListeners();
  }

  /// La casilla «Mostrar mi matrícula» del presupuesto abierto.
  void ponerMatricula(bool si) {
    final x = actual;
    if (x == null || x.conMatricula == si) return;
    x.conMatricula = si;
    cambio();
  }

  /// Cambió Mis datos en el presupuesto abierto: queda también para los próximos.
  void cambioMisDatos() {
    final x = actual;
    if (x == null) return;
    misDatos = Map.of(x.me);
    marcaDatos = _despues(marcaDatos);
    cambio();
  }

  /// Cambiaron las aclaraciones del pie: quedan también para los próximos.
  void cambioAclaraciones() {
    final x = actual;
    if (x == null) return;
    aclaraciones = [for (final e in x.extras) Extra(text: e.text, link: e.link)];
    marcaDatos = _despues(marcaDatos);
    cambio();
  }

  // ── Abrir, cerrar, nuevo ──────────────────────────────────────────────────────

  /// Un presupuesto nuevo que se cierra sin escribirle nada no queda en la lista.
  void _descartarVacio() {
    final x = actual;
    if (x != null && x.id == _recienCreado && !x.tieneContenido) lista.remove(x);
    _recienCreado = null;
  }

  /// Cómo estaba el presupuesto abierto al abrirlo (al cerrarlo, si cambió, enseña a la base).
  String? _huellaAlAbrir;

  /// El presupuesto que se deja (se cierra o se abre otro): si se editó, su cliente y su dirección
  /// van a los contactos y lugares frecuentes.
  void _alDejar() {
    final x = actual;
    if (x != null && x.tieneContenido && x.huellaContenido != _huellaAlAbrir) aprender(x);
  }

  void abrirPresupuesto(Presupuesto x) {
    if (identical(x, actual)) return;
    _alDejar();
    _descartarVacio();
    actual = x;
    _huellaAlAbrir = x.huellaContenido;
    version++;
    notifyListeners();
  }

  /// «Pegar de la IA»: agrega el presupuesto que armó la IA y lo abre. Si ya había uno con el
  /// mismo id (el "codigo" de la IA: se pegó antes), lo REEMPLAZA en su lugar (la IA lo corrigió).
  /// Si ese id está en la papelera, va como uno nuevo (no revive lo eliminado).
  Presupuesto agregarDeIA(Presupuesto p) {
    final i = lista.indexWhere((x) => x.id == p.id);
    if (i >= 0) {
      p.modificado = _despues(lista[i].modificado);
      if (identical(lista[i], actual)) {
        // (el abierto se cambia por el nuevo sin pasar por «dejar»: lo de antes se reemplaza)
        actual = null;
      }
      lista[i] = p;
    } else {
      if (borrados.containsKey('p:${p.id}')) p.id = idNuevo();
      p.modificado = _despues(0);
      lista.insert(0, p);
    }
    aprender(p, avisar: false);
    numeroCambios++;
    _programarGuardado();
    abrirPresupuesto(p);
    return p;
  }

  /// Volver a la lista.
  void cerrar() {
    if (actual == null) return;
    _alDejar();
    _descartarVacio();
    actual = null;
    version++;
    _programarGuardado();
    notifyListeners();
  }

  /// Presupuesto nuevo: con Mis datos y las aclaraciones de siempre.
  Presupuesto nuevo() {
    _alDejar();
    _descartarVacio();
    final x = Presupuesto.nuevo(me: Map.of(misDatos), extras: aclaraciones);
    lista.insert(0, x);
    actual = x;
    _huellaAlAbrir = x.huellaContenido;
    _recienCreado = x.id;
    version++;
    notifyListeners();
    return x;
  }

  /// Nuevo A PARTIR DE [de] (un trabajo parecido): quedan el trabajo, la descripción, los ítems y
  /// las aclaraciones; se vacía el cliente, la fecha pasa a hoy y el estado a Borrador.
  Presupuesto nuevoDesde(Presupuesto de) {
    _alDejar();
    _descartarVacio();
    final x = de.copia(mismoId: false);
    for (final k in clavesCliente) {
      x.client[k] = '';
    }
    x.job['date'] = isoDia(DateTime.now());
    x.me
      ..clear()
      ..addAll({for (final k in clavesMe) k: misDatos[k] ?? ''});
    lista.insert(0, x);
    actual = x;
    _huellaAlAbrir = x.huellaContenido;
    _tocado(x);
    version++;
    notifyListeners();
    return x;
  }

  void nuevoDesdeEste() => nuevoDesde(p);

  void cambiarEstado(Presupuesto x, String estado) {
    if (x.estado == estado || !estados.any((e) => e.$1 == estado)) return;
    x.estado = estado;
    _tocado(x);
    notifyListeners();
  }

  /// Se descargó el PDF de [x].
  void marcarPdf(Presupuesto x) {
    x.pdf = _ahora;
    _tocado(x);
    notifyListeners();
  }

  // ── Papelera ─────────────────────────────────────────────────────────────────

  /// Cuántos hay en la papelera (sin armarlos).
  int get enPapelera => borrados.entries.where((e) => e.key.startsWith('p:') && e.value['v'] != null).length;

  /// Lo que está en la papelera (lo más reciente primero).
  List<({Presupuesto p, int eliminado})> get papelera {
    final r = <({Presupuesto p, int eliminado})>[];
    for (final e in borrados.entries) {
      final v = e.value['v'];
      if (v is! Map || !e.key.startsWith('p:')) continue;
      final l = leerPresupuesto({...v, 'type': formatoPresupuesto});
      if (l != null) r.add((p: l.p, eliminado: (e.value['t'] as num).toInt()));
    }
    r.sort((a, b) => b.eliminado.compareTo(a.eliminado));
    return r;
  }

  void eliminar(Presupuesto x) {
    if (!lista.remove(x)) return;
    final vacio = x.id == _recienCreado && !x.tieneContenido;
    if (!vacio) borrados['p:${x.id}'] = {'t': _despues(x.modificado), 'v': x.toJsonBase()};
    numeroCambios++;
    if (identical(x, actual)) {
      actual = null;
      _recienCreado = null;
      version++;
    }
    _programarGuardado();
    notifyListeners();
  }

  /// Vuelve de la papelera a la lista.
  void restaurar(String id) {
    final v = borrados['p:$id']?['v'];
    if (v is! Map) return;
    final l = leerPresupuesto({...v, 'type': formatoPresupuesto, 'id': id});
    if (l == null) return;
    // (restaurado queda DESPUÉS de cuando se eliminó: si no, la sincronización lo volvería a borrar)
    final t = (borrados['p:$id']?['t'] as num?)?.toInt() ?? 0;
    if (l.p.modificado < t) l.p.modificado = t;
    borrados.remove('p:$id');
    lista.removeWhere((x) => x.id == id);
    lista.insert(0, l.p);
    _tocado(l.p);
    notifyListeners();
  }

  /// Eliminar para siempre: queda solo la marca (sin contenido), así no vuelve por sincronizar.
  void eliminarDefinitivo(String id) {
    if (borrados['p:$id'] == null) return;
    borrados['p:$id'] = {'t': _ahora, 'purgado': true};
    numeroCambios++;
    _programarGuardado();
    notifyListeners();
  }

  void vaciarPapelera() {
    for (final k in borrados.keys.toList()) {
      if (k.startsWith('p:') && borrados[k]!['v'] != null) borrados[k] = {'t': _ahora, 'purgado': true};
    }
    numeroCambios++;
    _programarGuardado();
    notifyListeners();
  }

  // ── Importar ─────────────────────────────────────────────────────────────────

  /// Suma presupuestos sueltos (.json de esta app o del HTML) o los de un respaldo: el mismo id →
  /// queda el más nuevo; el mismo contenido con otro id → ya estaba (no se duplica).
  /// [deRespaldo]: los presupuestos vienen de un respaldo entero (no de archivos elegidos uno por
  /// uno): uno que acá se eliminó DESPUÉS de ese respaldo sigue en la papelera (si no, importar un
  /// respaldo viejo revive todo lo que se borró desde entonces).
  Sumados sumar(List<Presupuesto> nuevos, [Sumados? r, bool deRespaldo = false]) {
    r ??= Sumados();
    final porId = {for (final x in lista) x.id: x};
    final huellas = {for (final x in lista) x.huellaContenido};
    var hubo = false;
    for (final n in nuevos) {
      final ya = porId[n.id];
      if (ya != null) {
        if (n.modificado > ya.modificado && (ya.huellaContenido != n.huellaContenido || ya.estado != n.estado)) {
          lista[lista.indexOf(ya)] = n;
          porId[n.id] = n;
          if (identical(ya, actual)) {
            actual = n;
            version++;
          }
          r.actualizados++;
          hubo = true;
        } else {
          r.repetidos++;
        }
        continue;
      }
      if (huellas.contains(n.huellaContenido)) {
        r.repetidos++;
        continue;
      }
      final t = borrados['p:${n.id}']?['t'];
      if (deRespaldo && t is num && t >= n.modificado) {
        r.repetidos++;
        continue;
      }
      // (si estaba en la papelera con este id, vuelve: lo importó a propósito)
      borrados.remove('p:${n.id}');
      lista.add(n);
      porId[n.id] = n;
      huellas.add(n.huellaContenido);
      r.nuevos++;
      hubo = true;
    }
    // primera vez (Mis datos vacíos): se toman los del presupuesto importado más reciente que los
    // tenga, así los nuevos ya salen con los datos del electricista
    if (hubo && misDatos.values.every((v) => v.trim().isEmpty)) {
      final con = nuevos.where((n) => n.me.values.any((v) => v.trim().isNotEmpty)).toList()..sort((a, b) => b.modificado.compareTo(a.modificado));
      if (con.isNotEmpty) {
        misDatos = {for (final k in clavesMe) k: con.first.me[k] ?? ''};
        marcaDatos = _despues(marcaDatos);
      }
    }
    if (hubo) {
      for (final n in nuevos) {
        if (porId[n.id] == n) aprender(n, avisar: false);
      }
      _ordenarPorFecha();
      numeroCambios++;
      _programarGuardado();
      notifyListeners();
    }
    return r;
  }

  /// La lista queda de lo más nuevo (fecha del trabajo) a lo más viejo, como se muestra.
  void _ordenarPorFecha() => lista.sort((a, b) {
        final c = (b.job['date'] ?? '').compareTo(a.job['date'] ?? '');
        return c != 0 ? c : b.creado.compareTo(a.creado);
      });

  /// Respaldo: SUMAR a lo que hay (no se pierde nada) o REEMPLAZAR TODO (queda copia antes).
  Sumados importarBase(Base b, {required bool reemplazar}) {
    guardarAhora();
    almacen?.copiaAntesDe('importar');
    if (reemplazar) {
      final r = Sumados()..nuevos = b.lista.length;
      // lo de ahora que NO está en el respaldo va a la PAPELERA (no desaparece: se puede
      // restaurar, y con la sincronización el otro aparato también lo saca, en vez de devolverlo)
      final quedan = {for (final x in b.lista) x.id};
      final aPapelera = <String, Map<String, dynamic>>{
        for (final x in lista)
          if (!quedan.contains(x.id) && x.tieneContenido) 'p:${x.id}': {'t': _despues(x.modificado), 'v': x.toJsonBase()},
      };
      _cargar(b);
      for (final e in aPapelera.entries) {
        borrados.putIfAbsent(e.key, () => e.value);
      }
      if (!b.conFrecuentes) aprenderTodo();
      unirRepetidos();
      importaciones++;
      actual = null;
      _recienCreado = null;
      numeroCambios++;
      version++;
      _programarGuardado();
      notifyListeners();
      return r;
    }
    if (misDatos.values.every((v) => v.trim().isEmpty) && b.misDatos.values.any((v) => v.trim().isNotEmpty)) {
      misDatos = Map.of(b.misDatos);
      marcaDatos = _despues(marcaDatos);
    }
    for (final e in b.borrados.entries) {
      final ya = borrados[e.key];
      if (lista.any((x) => 'p:${x.id}' == e.key)) continue;
      if (ya == null || (ya['t'] as num) < (e.value['t'] as num)) borrados[e.key] = e.value;
    }
    // contactos y lugares del respaldo: el mismo id → queda el más nuevo; si no, se suman (los que
    // ya están con el mismo nombre / la misma dirección se juntan al aprender)
    // (el mismo NOMBRE es el mismo contacto: lo del respaldo se junta con el que ya está —
    // unirRepetidos, abajo— en vez de quedar dos)
    for (final c in b.contactos) {
      final i = contactos.indexWhere((x) => x.id == c.id);
      if (i < 0) {
        contactos.add(c);
        borrados.remove('c:${c.id}'); // (vuelve: ya no está borrado)
      } else if (c.modificado > contactos[i].modificado) {
        contactos[i] = c;
      }
    }
    for (final l in b.lugares) {
      final i = lugares.indexWhere((x) => x.id == l.id || x.clave == l.clave);
      if (i < 0) {
        lugares.add(l);
        borrados.remove('l:${l.id}'); // (vuelve: ya no está borrado)
      } else if (lugares[i].id == l.id && l.modificado > lugares[i].modificado) {
        lugares[i] = l;
      } else if (lugares[i].id != l.id) {
        // (la misma dirección con otro id: se completa lo que le falte —el link, las notas—)
        final x = lugares[i], antes = jsonEncode(x.toJson());
        if (x.link.isEmpty && l.link.isNotEmpty) x.link = l.link;
        x.notas = _juntarTexto(x.notas, l.notas);
        if (jsonEncode(x.toJson()) != antes) x.modificado = _despues(x.modificado); // (para que viaje)
      }
    }
    unirRepetidos();
    importaciones++;
    final r = sumar(b.lista, null, true);
    numeroCambios++;
    _programarGuardado();
    notifyListeners();
    return r;
  }

  // ── Contactos y lugares frecuentes (ver frecuentes.dart) ─────────────────────

  /// Cuántas veces se importó un respaldo (lib/serie/frecuentes_serie.dart: después de importar
  /// se UNEN los contactos de las secciones, en vez de tomar lo que faltó como borrado).
  int importaciones = 0;

  /// UN SOLO contacto por nombre y UN SOLO lugar por dirección (dic 2026: al importar los
  /// respaldos de las apps sueltas y sincronizar la PC con el celular, cada aparato había creado
  /// su copia con otro id y quedaban repetidos). Los repetidos se juntan en uno —el de id menor,
  /// así la PC y el celular eligen el MISMO—: los datos vacíos se completan con los del otro, las
  /// direcciones se suman, un teléfono distinto pasa a las notas («Otro teléfono: …») y nada se
  /// pierde. El que sobra queda como borrado SIN contenido (la sincronización lo saca también del
  /// otro aparato, y no cuenta como «contacto olvidado»). Devuelve si cambió algo.
  bool unirRepetidos() {
    var cambio = false;
    // lugares (por calle + altura)
    final porClaveL = <String, List<Lugar>>{};
    for (final l in lugares) {
      porClaveL.putIfAbsent(l.clave, () => []).add(l);
    }
    for (final g in porClaveL.values.where((g) => g.length > 1)) {
      g.sort((a, b) => a.id.compareTo(b.id));
      final q = g.first;
      var mod = q.modificado;
      for (final o in g.skip(1)) {
        if (q.link.isEmpty) q.link = o.link;
        q.notas = _juntarTexto(q.notas, o.notas);
        if (o.modificado > mod) mod = o.modificado;
        lugares.remove(o);
        borrados['l:${o.id}'] = {'t': _despues(o.modificado)};
      }
      q.modificado = _despues(mod);
      cambio = true;
    }
    // contactos (por nombre, sin tildes ni mayúsculas)
    final porNombre = <String, List<Contacto>>{};
    for (final c in contactos) {
      porNombre.putIfAbsent(normalFrec(c.nombre), () => []).add(c);
    }
    for (final g in porNombre.values.where((g) => g.length > 1)) {
      g.sort((a, b) => a.id.compareTo(b.id));
      final q = g.first;
      var mod = q.modificado;
      for (final o in g.skip(1)) {
        if (q.telefono.trim().isEmpty) {
          q.telefono = o.telefono;
        } else if (digitosTelefono(o.telefono).isNotEmpty && digitosTelefono(o.telefono) != digitosTelefono(q.telefono) && !digitosTelefono(q.notas).contains(digitosTelefono(o.telefono))) {
          q.notas = _juntarTexto(q.notas, 'Otro teléfono: ${o.telefono.trim()}');
        }
        if (q.email.trim().isEmpty) q.email = o.email;
        if (q.apellido.trim().isEmpty) q.apellido = o.apellido;
        if (q.cuit.trim().isEmpty) q.cuit = o.cuit;
        if (q.contacto.trim().isEmpty) q.contacto = o.contacto;
        q.notas = _juntarTexto(q.notas, o.notas);
        for (final d in o.direcciones) {
          final i = q.direcciones.indexWhere((x) => x.clave == d.clave);
          if (i < 0) {
            if (q.direcciones.length < maxDirecciones) q.direcciones.add(d);
          } else {
            final x = q.direcciones[i];
            if (x.depto.isEmpty) x.depto = d.depto;
            if (x.detalle.isEmpty) x.detalle = d.detalle;
          }
        }
        if (o.modificado > mod) mod = o.modificado;
        contactos.remove(o);
        borrados['c:${o.id}'] = {'t': _despues(o.modificado)};
      }
      q.modificado = _despues(mod);
      cambio = true;
    }
    if (cambio) {
      numeroCambios++;
      _programarGuardado();
    }
    return cambio;
  }

  /// Junta dos notas sin repetir (si una ya contiene a la otra, queda la más completa).
  static String _juntarTexto(String a, String b) {
    final x = a.trim(), y = b.trim();
    if (y.isEmpty || x.contains(y)) return a;
    if (x.isEmpty || y.contains(x)) return b;
    return '$x\n$y';
  }

  /// El lugar de esa calle y altura (null si no está).
  Lugar? lugarDe(String calle, String altura) {
    if (altura.trim().isEmpty) return null;
    final k = claveLugar(calle, altura);
    for (final l in lugares) {
      if (l.clave == k) return l;
    }
    return null;
  }

  /// El lugar de una dirección escrita («Ecuador 1460 15G» → el lugar Ecuador 1460).
  Lugar? lugarDeTexto(String direccion) {
    final d = partirDireccion(direccion);
    return lugarDe(d.calle, d.altura);
  }

  /// Los contactos que tienen una dirección en ese lugar.
  List<Contacto> contactosEn(Lugar l) => [for (final c in contactos) if (c.direcciones.any((d) => d.clave == l.clave)) c];

  /// Los presupuestos de un contacto (por el nombre, y la dirección o el teléfono si los tiene).
  List<Presupuesto> presupuestosDe(Contacto c) {
    final n = normalFrec(c.nombre);
    final tel = digitosTelefono(c.telefono);
    final claves = {for (final d in c.direcciones) d.clave};
    return [
      for (final x in lista)
        if (normalFrec(x.client['name'] ?? '') == n &&
            ((tel.isEmpty && claves.isEmpty) || (tel.isNotEmpty && digitosTelefono(x.client['phone'] ?? '') == tel) || claves.contains(_claveDe(x.client['address'] ?? ''))))
          x,
    ];
  }

  /// Los presupuestos hechos en un lugar.
  List<Presupuesto> presupuestosEn(Lugar l) => [for (final x in lista) if (_claveDe(x.client['address'] ?? '') == l.clave) x];

  static String _claveDe(String direccion) {
    final d = partirDireccion(direccion);
    return d.altura.isEmpty ? '' : claveLugar(d.calle, d.altura);
  }

  /// El contacto que es «la misma persona»: mismo nombre y, si los dos lo tienen, el mismo
  /// teléfono o una dirección en común (dos «Carolina» distintas no se mezclan).
  Contacto? _contactoParecido(String nombre, String telefono, List<Direccion> dirs) {
    final n = normalFrec(nombre);
    if (n.isEmpty) return null;
    final tel = digitosTelefono(telefono);
    final claves = {for (final d in dirs) d.clave};
    Contacto? sinDatos;
    for (final c in contactos) {
      if (normalFrec(c.nombre) != n) continue;
      final ctel = digitosTelefono(c.telefono);
      if (tel.isNotEmpty && ctel == tel) return c;
      if (c.direcciones.any((d) => claves.contains(d.clave))) return c;
      if (tel.isEmpty || ctel.isEmpty) sinDatos ??= c;
    }
    return sinDatos;
  }

  /// ¿El usuario eliminó a mano un contacto así? (no se vuelve a aprender)
  bool _contactoOlvidado(String nombre, String telefono) {
    final n = normalFrec(nombre), tel = digitosTelefono(telefono);
    for (final e in borrados.entries) {
      if (!e.key.startsWith('c:')) continue;
      final c = Contacto.leer(e.value['v']);
      if (c != null && normalFrec(c.nombre) == n && (tel.isEmpty || digitosTelefono(c.telefono).isEmpty || digitosTelefono(c.telefono) == tel)) return true;
    }
    return false;
  }

  bool _lugarOlvidado(String clave) {
    for (final e in borrados.entries) {
      if (!e.key.startsWith('l:')) continue;
      final l = Lugar.leer(e.value['v']);
      if (l != null && l.clave == clave) return true;
    }
    return false;
  }

  /// APRENDER de un presupuesto: su dirección pasa a los lugares (si tiene altura) y su cliente a
  /// los contactos (con esa dirección). Lo que ya está se completa (teléfono, email… que faltaban;
  /// una dirección nueva), nunca se pisa lo que el usuario escribió en la base. Devuelve si cambió
  /// algo.
  bool aprender(Presupuesto p, {bool avisar = true}) {
    var cambio = false;
    final ahora = _ahora;
    String s(String k) => (p.client[k] ?? '').trim();
    final d = partirDireccion(s('address'));
    final Direccion? dir = d.altura.isEmpty ? null : Direccion(calle: d.calle, altura: d.altura, depto: d.depto);
    if (dir != null) {
      var l = lugarDe(d.calle, d.altura);
      if (l == null && !_lugarOlvidado(dir.clave)) {
        final id = idEstable('l', dir.clave);
        l = Lugar(id: lugares.any((x) => x.id == id) ? null : id, calle: d.calle, altura: d.altura, link: s('mapLink'), modificado: ahora);
        lugares.add(l);
        cambio = true;
      } else if (l != null && l.link.isEmpty && s('mapLink').isNotEmpty) {
        l
          ..link = s('mapLink')
          ..modificado = _despues(l.modificado);
        cambio = true;
      }
    }
    final nombre = s('name');
    if (nombre.isNotEmpty) {
      final c = _contactoParecido(nombre, s('phone'), [?dir]);
      if (c == null) {
        if (!_contactoOlvidado(nombre, s('phone'))) {
          final id = idEstable('c', '${normalFrec(nombre)}|${digitosTelefono(s('phone')).isNotEmpty ? digitosTelefono(s('phone')) : (dir?.clave ?? '')}');
          contactos.add(Contacto(id: contactos.any((x) => x.id == id) ? null : id, nombre: nombre, telefono: s('phone'), email: s('email'), cuit: s('id'), contacto: s('contact') == nombre ? '' : s('contact'), direcciones: [?dir], modificado: ahora));
          cambio = true;
        }
      } else {
        var c2 = false;
        void completar(String actual, String nuevo, void Function(String) poner) {
          if (actual.isEmpty && nuevo.isNotEmpty) {
            poner(nuevo);
            c2 = true;
          }
        }

        completar(c.telefono, s('phone'), (v) => c.telefono = v);
        completar(c.email, s('email'), (v) => c.email = v);
        completar(c.cuit, s('id'), (v) => c.cuit = v);
        if (s('contact') != nombre) completar(c.contacto, s('contact'), (v) => c.contacto = v);
        if (dir != null && c.direcciones.length < maxDirecciones && !c.direcciones.any((x) => x.clave == dir.clave && normalFrec(x.depto) == normalFrec(dir.depto))) {
          c.direcciones.add(dir);
          c2 = true;
        }
        if (c2) {
          c.modificado = _despues(c.modificado);
          cambio = true;
        }
      }
    }
    // (un cliente con el mismo nombre y otro teléfono no queda repetido: se junta)
    if (cambio) unirRepetidos();
    if (cambio) {
      numeroCambios++;
      _programarGuardado();
      if (avisar) notifyListeners();
    }
    return cambio;
  }

  /// Aprende de TODOS los presupuestos (la primera vez, o al traer un respaldo sin contactos).
  bool aprenderTodo() {
    var cambio = false;
    final orden = [...lista]..sort((a, b) => b.modificado.compareTo(a.modificado));
    for (final x in orden) {
      if (aprender(x, avisar: false)) cambio = true;
    }
    return cambio;
  }

  /// Guarda un contacto (nuevo o editado a mano).
  void guardarContacto(Contacto c) {
    c.modificado = _despues(c.modificado);
    final i = contactos.indexWhere((x) => x.id == c.id);
    if (i < 0) {
      contactos.add(c);
    } else {
      contactos[i] = c;
    }
    borrados.remove('c:${c.id}');
    numeroCambios++;
    _programarGuardado();
    notifyListeners();
  }

  void eliminarContacto(Contacto c) {
    if (!contactos.remove(c)) return;
    borrados['c:${c.id}'] = {'t': _despues(c.modificado), 'v': c.toJson()};
    numeroCambios++;
    _programarGuardado();
    notifyListeners();
  }

  /// Guarda un lugar. Si se corrigió la calle o la altura, las direcciones de sus contactos se
  /// corrigen con él (siguen relacionados).
  void guardarLugar(Lugar l, {String? claveVieja}) {
    l.modificado = _despues(l.modificado);
    if (claveVieja != null && claveVieja != l.clave) {
      for (final c in contactos) {
        var tocado = false;
        for (final d in c.direcciones) {
          if (d.clave == claveVieja) {
            d
              ..calle = l.calle
              ..altura = l.altura;
            tocado = true;
          }
        }
        if (tocado) c.modificado = _despues(c.modificado);
      }
    }
    final i = lugares.indexWhere((x) => x.id == l.id);
    if (i < 0) {
      lugares.add(l);
    } else {
      lugares[i] = l;
    }
    borrados.remove('l:${l.id}');
    numeroCambios++;
    _programarGuardado();
    notifyListeners();
  }

  void eliminarLugar(Lugar l) {
    if (!lugares.remove(l)) return;
    borrados['l:${l.id}'] = {'t': _despues(l.modificado), 'v': l.toJson()};
    numeroCambios++;
    _programarGuardado();
    notifyListeners();
  }

  // ── Para autocompletar ────────────────────────────────────────────────────────

  /// Clientes ya usados (el más reciente primero), con los datos de su último presupuesto.
  List<ClienteConocido> clientes() {
    final orden = [...lista]..sort((a, b) => b.modificado.compareTo(a.modificado));
    final m = <String, Map<String, String>>{};
    final veces = <String, int>{};
    for (final x in orden) {
      if (identical(x, actual)) continue;
      final n = normal(x.client['name'] ?? '');
      if (n.isEmpty) continue;
      veces[n] = (veces[n] ?? 0) + 1;
      m.putIfAbsent(n, () => Map.of(x.client));
    }
    return [for (final e in m.entries) ClienteConocido(e.value, veces[e.key]!)];
  }

  /// Ítems ya usados (descripción → el último precio que se le puso), los más usados primero.
  List<ItemConocido> itemsConocidos() {
    final orden = [...lista]..sort((a, b) => b.modificado.compareTo(a.modificado));
    final m = <String, ({String desc, String precio, int ultimo})>{};
    final veces = <String, int>{};
    for (final x in orden) {
      if (identical(x, actual)) continue;
      for (final it in x.items) {
        final d = it.desc.trim();
        final n = normal(d);
        if (n.isEmpty) continue;
        veces[n] = (veces[n] ?? 0) + 1;
        final ya = m[n];
        // el precio del presupuesto más reciente que lo tenga con precio
        if (ya == null || (ya.precio.isEmpty && it.price.trim().isNotEmpty)) m[n] = (desc: d, precio: it.price.trim(), ultimo: x.modificado);
      }
    }
    final r = [for (final e in m.entries) (ItemConocido(e.value.desc, e.value.precio, veces[e.key]!), e.value.ultimo)];
    r.sort((a, b) => b.$1.veces != a.$1.veces ? b.$1.veces.compareTo(a.$1.veces) : b.$2.compareTo(a.$2));
    return [for (final x in r) x.$1];
  }

  // ── Sincronización (formato de lib/datos/sincro.dart) ───────────────────────────

  /// Vuelve a leer el archivo si lo cambió otro (la sincronización del celular con la app en el
  /// fondo). El presupuesto abierto sigue abierto (como al aplicar una sincronización).
  bool recargarSiCambioAfuera() {
    final a = almacen;
    if (a == null || !a.cambioAfuera()) return false;
    final b = leerBase(a.leer());
    if (b == null) return false;
    aplicarEstadoSincro(_comoEstado(b));
    numeroCambios++;
    return true;
  }

  Map<String, dynamic> _comoEstado(Base b) => {
        'items': {
          for (final x in b.lista) 'p:${x.id}': {'m': x.modificado, 'v': x.toJsonBase()},
          for (final c in b.contactos) 'c:${c.id}': {'m': c.modificado, 'v': c.toJson()},
          for (final l in b.lugares) 'l:${l.id}': {'m': l.modificado, 'v': l.toJson()},
          'd:datos': {
            'm': b.marcaDatos,
            'v': {'misDatos': b.misDatos, 'aclaraciones': [for (final e in b.aclaraciones) e.toJson()]},
          },
        },
        'borrados': b.borrados,
        'historial': b.historial,
      };

  /// Un aparato recién instalado (sin presupuestos ni cambios): al sincronizar toma todo del otro.
  bool get virgen => lista.isEmpty && borrados.isEmpty && marcaDatos == 0 && contactos.isEmpty && lugares.isEmpty;

  Map<String, dynamic> estadoSincro() => {
        'items': {
          for (final x in lista)
            if (!(x.id == _recienCreado && !x.tieneContenido)) 'p:${x.id}': {'m': x.modificado, 'v': x.toJsonBase()},
          for (final c in contactos) 'c:${c.id}': {'m': c.modificado, 'v': c.toJson()},
          for (final l in lugares) 'l:${l.id}': {'m': l.modificado, 'v': l.toJson()},
          'd:datos': {
            'm': marcaDatos,
            'v': {'misDatos': misDatos, 'aclaraciones': [for (final e in aclaraciones) e.toJson()]},
          },
        },
        'borrados': borrados,
        'historial': historial,
        if (virgen) 'virgen': true,
      };

  /// Aplica el resultado de una sincronización. Lo que llega se valida como un respaldo. El
  /// presupuesto abierto sigue abierto (si lo cambiaron del otro lado, el formulario se rearma;
  /// si lo eliminaron, se vuelve a la lista). Un presupuesto nuevo todavía vacío no se pierde.
  /// true mientras se aplica lo que llegó del otro aparato (Serie JB no pregunta «¿Lo anoto en
  /// Trabajo?» en el aparato que lo recibe: ver lib/serie/marco.dart).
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
    final items = est['items'] is Map ? est['items'] as Map : const {};
    final pres = <Map>[], cons = <Map>[], lugs = <Map>[];
    Map? datos;
    int? marca;
    for (final e in items.entries) {
      final k = '${e.key}', v = e.value;
      if (v is! Map || v['m'] is! num || v['v'] is! Map) continue;
      if (k == 'd:datos') {
        datos = v['v'] as Map;
        marca = (v['m'] as num).toInt();
      } else if (k.startsWith('p:')) {
        pres.add({...(v['v'] as Map), 'id': k.substring(2), 'modificado': (v['m'] as num).toInt()});
      } else if (k.startsWith('c:')) {
        cons.add({...(v['v'] as Map), 'id': k.substring(2), 'modificado': (v['m'] as num).toInt()});
      } else if (k.startsWith('l:')) {
        lugs.add({...(v['v'] as Map), 'id': k.substring(2), 'modificado': (v['m'] as num).toInt()});
      }
    }
    final b = leerBase({
      'type': formatoBase,
      'presupuestos': pres,
      'contactos': cons,
      'lugares': lugs,
      'borrados': est['borrados'],
      'historial': est['historial'],
      'misDatos': datos?['misDatos'] ?? misDatos,
      'aclaraciones': datos?['aclaraciones'] ?? [for (final e in aclaraciones) e.toJson()],
      'marcaDatos': marca ?? marcaDatos,
    });
    if (b == null) return;
    final abierto = actual;
    final huellaAntes = abierto == null ? null : '${abierto.huellaContenido}|${abierto.estado}';
    final vacioAbierto = abierto != null && abierto.id == _recienCreado && !abierto.tieneContenido ? abierto : null;
    // se conserva el orden de la lista de este aparato (lo nuevo, arriba)
    final orden = {for (final (i, x) in lista.indexed) x.id: i};
    b.lista.sort((x, y) => (orden[x.id] ?? -1).compareTo(orden[y.id] ?? -1));
    _cargar(b);
    unirRepetidos();
    if (vacioAbierto != null) {
      lista.insert(0, vacioAbierto);
    } else if (abierto != null) {
      final i = lista.indexWhere((x) => x.id == abierto.id);
      if (i < 0) {
        actual = null;
        version++;
      } else if ('${lista[i].huellaContenido}|${lista[i].estado}' != huellaAntes) {
        actual = lista[i];
        version++;
      } else {
        // sin cambios del otro lado: sigue el MISMO objeto (el formulario está atado a sus ítems;
        // cambiarlo por una copia igual haría que lo que se escribe vaya a parar a la vieja)
        abierto
          ..modificado = lista[i].modificado
          ..pdf = lista[i].pdf;
        lista[i] = abierto;
      }
    }
    _programarGuardado();
    notifyListeners();
  }

  // ── Ítems y aclaraciones del presupuesto abierto ─────────────────────────────

  /// Agrega un ítem (si el último está completamente vacío, se reutiliza: no se apilan filas en
  /// blanco). Con [desc] (atajos «Mano de obra», etc.) la deja escrita. Devuelve el ítem.
  Item agregarItem([String? desc]) {
    final ult = p.items.isEmpty ? null : p.items.last;
    var it = ult;
    if (it == null || !it.vacio) {
      it = Item();
      p.items.add(it);
    }
    if (desc != null) it.desc = desc;
    cambio();
    return it;
  }

  void quitarItem(Item it) {
    p.items.remove(it);
    if (p.items.isEmpty) p.items.add(Item());
    cambio();
  }

  void moverItem(Item it, int d) {
    final i = p.items.indexOf(it), j = i + d;
    if (i < 0 || j < 0 || j >= p.items.length) return;
    p.items[i] = p.items[j];
    p.items[j] = it;
    cambio();
  }

  Extra agregarExtra() {
    final e = Extra();
    p.extras.add(e);
    cambioAclaraciones();
    return e;
  }

  void quitarExtra(Extra e) {
    p.extras.remove(e);
    cambioAclaraciones();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }
}
