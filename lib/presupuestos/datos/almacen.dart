// =====================================================================================
//  ALMACÉN — dónde quedan guardados TODOS los presupuestos (la base de datos de la app)
// =====================================================================================
//  Como las otras apps JB, la app guarda sola todos los presupuestos en UN archivo:
//    %APPDATA%\Serie JB (Trabajo)\Presupuestos\datos\presupuestos.json   (Windows)
//    carpeta interna de la app/datos/presupuestos.json    (Android)
//  Tiene el MISMO formato que el respaldo que se exporta (ver editor.dart, «boccanera_presupuestos_v1»).
//
//  · Escritura segura: primero presupuestos.json.tmp y después se renombra (si se corta la luz a
//    mitad de un guardado, queda entero el anterior).
//  · Copias solas: una por día (copias\dia-AAAA-MM-DD.json, las últimas 14) y una antes de
//    importar un respaldo o sincronizar (copias\antes-de-<motivo>-<hora>.json, las últimas 10).
//  · Si presupuestos.json no se puede leer, se aparta como presupuestos-dañado-<hora>.json y se
//    abre la copia más reciente que sí se pueda leer (nunca se borra nada). «Leer» quiere decir que
//    la app lo ENTIENDE entero (leer() recibe el validador del editor): un .json bien escrito pero
//    que no es de la app no se toma como vacío (si no, el próximo guardado lo pisaría).
//  · Si el archivo está pero Windows no deja abrirlo (lo tiene trabado el antivirus o Drive), se
//    reintenta y, si sigue trabado, se avisa con [AlmacenTrabado]: el editor queda SIN GUARDAR
//    (no pisa nada) hasta que se vuelva a abrir la app. Trabado no es dañado: no se aparta.
//  · borrador.json: el archivo de la versión anterior (un solo presupuesto, sin base de datos).
//    Solo se lee una vez, para pasarlo a la lista (Editor.abrir), y queda donde está.
//  · ventana.json: tamaño y posición de la ventana (PC).
//  · preferencias.json: dónde se descargan los PDF en la PC, si va una subcarpeta por
//    presupuesto, y el tema. Es de este aparato: no viaja en el respaldo.
//  · sincronizacion.json: la sincronización PC ↔ celular (activada, el aparato conectado y su
//    clave). Es de este aparato: nunca va en el respaldo.
//  · Antes de que una sincronización cambie algo: copia «antes-de-sincronizar-<hora>.json».
//  · AUDITORÍA dic 2026 (como las otras secciones): una copia por MES (copias\mensual-AAAA-MM.json,
//    las últimas 12: la del mes que terminó, tal como quedó) y una base VACÍA nunca reemplaza a una
//    con datos sin dejar antes una copia aparte (copias\antes-de-vaciar-<hora>.json).
//  · en-uso (celular): marca «la app está abierta» para que la sincronización con la app cerrada
//    no escriba al mismo tiempo que la app.
// =====================================================================================

import 'dart:convert';
import 'dart:io';


import '../../serie/rutas.dart';

/// El archivo de datos está, pero el sistema no deja leerlo (trabado por otro programa).
class AlmacenTrabado implements Exception {
  const AlmacenTrabado(this.detalle);
  final String detalle;
  @override
  String toString() => detalle;
}

class Almacen {
  Almacen(this.carpeta);

  /// Carpeta de datos de la PC (o la que se indique en PRESUPUESTOS_DATOS, para las pruebas).
  factory Almacen.dePC() {
    // (Serie JB: la carpeta de esta sección adentro de la de Serie JB; ver lib/serie/rutas.dart.
    // PRESUPUESTOS_DATOS sigue sirviendo para las pruebas.)
    final override = Platform.environment['PRESUPUESTOS_DATOS'];
    if (override != null && override.isNotEmpty) return Almacen(override);
    return Almacen(carpetaDatosPC(carpetaPresupuestos));
  }

  /// Según el aparato: en Windows la de la PC; en Android, la carpeta interna y privada de la app.
  static Future<Almacen> delDispositivo() async {
    if (Platform.isAndroid) {
      return Almacen(await carpetaDatosAndroid(carpetaPresupuestos));
    }
    return Almacen.dePC();
  }

  final String carpeta;
  static const copiasAGuardar = 10, copiasDiarias = 14, mesesAGuardar = 12;

  String get _sep => Platform.pathSeparator;
  File get archivo => File('$carpeta${_sep}presupuestos.json');
  File get archivoViejo => File('$carpeta${_sep}borrador.json');
  Directory get dirCopias => Directory('$carpeta${_sep}copias');
  File get archivoVentana => File('$carpeta${_sep}ventana.json');
  File get archivoPreferencias => File('$carpeta${_sep}preferencias.json');

  static Map<String, dynamic>? _leerArchivo(File f) {
    final d = jsonDecode(f.readAsStringSync().replaceFirst('\uFEFF', ''));
    return d is Map ? Map<String, dynamic>.from(d) : null;
  }

  /// Hora (del archivo) de lo último que leyó o escribió ESTA app. Si el archivo cambió después,
  /// lo cambió otro (la sincronización del celular con la app en el fondo): hay que releerlo.
  int? _horaPropia;
  int? _horaArchivo() {
    try {
      return archivo.existsSync() ? archivo.lastModifiedSync().millisecondsSinceEpoch : null;
    } catch (_) {
      return null;
    }
  }

  bool cambioAfuera() {
    final h = _horaArchivo();
    return h != null && _horaPropia != null && h != _horaPropia;
  }

  /// Los presupuestos guardados (null si todavía no hay). [valido]: ¿la app lo entiende? (el
  /// editor pasa leerBase). Si el archivo está dañado o no se entiende, se aparta y se abre la copia
  /// más reciente que sí se entienda. Si está trabado por otro programa: [AlmacenTrabado].
  Map<String, dynamic>? leer({bool Function(Map<String, dynamic> d)? valido}) {
    final f = archivo;
    if (!f.existsSync()) return null;
    bool sirve(Map<String, dynamic>? d) {
      if (d == null) return false;
      try {
        return valido == null || valido(d);
      } catch (_) {
        return false;
      }
    }

    // el texto, con reintentos si está trabado (FileSystemException ≠ archivo dañado)
    String? texto;
    for (var i = 0; texto == null; i++) {
      try {
        texto = f.readAsStringSync();
      } on FileSystemException catch (e) {
        if (!f.existsSync()) return null;
        if (i >= 4) throw AlmacenTrabado('${e.message} (${e.osError?.message ?? ''})');
        sleep(const Duration(milliseconds: 250));
      } on FormatException {
        texto = ''; // (bytes que no son texto: dañado)
      }
    }
    Map<String, dynamic>? d;
    try {
      final x = jsonDecode(texto.replaceFirst('\uFEFF', ''));
      d = x is Map ? Map<String, dynamic>.from(x) : null;
    } catch (_) {}
    if (sirve(d)) {
      _horaPropia = _horaArchivo();
      return d;
    }
    // dañado o no se entiende: se aparta (nunca se borra) y se abre la copia más nueva que sirva
    try {
      f.renameSync('$carpeta${_sep}presupuestos-dañado-${DateTime.now().millisecondsSinceEpoch}.json');
    } catch (_) {}
    for (final c in _copias((_) => true)) {
      try {
        final d = _leerArchivo(c);
        if (sirve(d)) return d;
      } catch (_) {}
    }
    return null;
  }

  /// El borrador de la versión anterior (para pasarlo a la lista una sola vez).
  Map<String, dynamic>? leerBorradorViejo() {
    try {
      return archivoViejo.existsSync() ? _leerArchivo(archivoViejo) : null;
    } catch (_) {
      return null;
    }
  }

  /// Escribe todo de forma segura (tmp + renombrar). La primera vez de cada día deja una copia.
  void escribir(String texto) {
    Directory(carpeta).createSync(recursive: true);
    _antesDeVaciar(texto);
    _copiaDelMes();
    _copiaDelDia();
    final tmp = File('${archivo.path}.tmp');
    tmp.writeAsStringSync(texto, flush: true);
    tmp.renameSync(archivo.path);
    _horaPropia = _horaArchivo();
  }

  /// ¿Tiene presupuestos, contactos o lugares?
  static bool tieneDatos(Map? d) => d != null && [d['presupuestos'], d['contactos'], d['lugares']].any((x) => x is List && x.isNotEmpty);

  /// Si lo que se va a escribir no tiene nada y el archivo de ahora sí, primero una copia aparte
  /// (nunca se borra: se puede restaurar a mano o la abre sola la app si el archivo se daña).
  void _antesDeVaciar(String texto) {
    try {
      if (!archivo.existsSync()) return;
      final nuevo = jsonDecode(texto);
      if (tieneDatos(nuevo is Map ? nuevo : null)) return;
      if (!tieneDatos(_leerArchivo(archivo))) return;
      dirCopias.createSync(recursive: true);
      archivo.copySync('${dirCopias.path}${_sep}antes-de-vaciar-${DateTime.now().millisecondsSinceEpoch}.json');
    } catch (_) {}
  }

  /// La primera vez que se guarda en un mes nuevo, antes de escribir: el archivo tal como quedó el
  /// mes anterior («mensual-2026-11.json», las últimas 12).
  void _copiaDelMes() {
    try {
      if (!archivo.existsSync()) return;
      final m = archivo.lastModifiedSync();
      final hoy = DateTime.now();
      if (m.year == hoy.year && m.month == hoy.month) return;
      final f = File('${dirCopias.path}${_sep}mensual-${m.year}-${m.month.toString().padLeft(2, '0')}.json');
      if (f.existsSync()) return;
      dirCopias.createSync(recursive: true);
      archivo.copySync(f.path);
      _podar((x) => x.startsWith('mensual-'), mesesAGuardar);
    } catch (_) {}
  }

  /// Copias de la carpeta «copias» que cumplen [filtro], la más nueva primero.
  List<File> _copias(bool Function(String nombre) filtro) {
    if (!dirCopias.existsSync()) return [];
    final l = dirCopias.listSync().whereType<File>().where((f) => filtro(f.uri.pathSegments.last)).toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return l;
  }

  void _podar(bool Function(String) filtro, int quedan) {
    final l = _copias(filtro);
    for (var i = quedan; i < l.length; i++) {
      try {
        l[i].deleteSync();
      } catch (_) {}
    }
  }

  void _copiaDelDia() {
    try {
      if (!archivo.existsSync()) return;
      final hoy = DateTime.now();
      final n = 'dia-${hoy.year}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}.json';
      final f = File('${dirCopias.path}$_sep$n');
      if (f.existsSync()) return;
      dirCopias.createSync(recursive: true);
      archivo.copySync(f.path);
      _podar((x) => x.startsWith('dia-'), copiasDiarias);
    } catch (_) {}
  }

  /// Copia de todo antes de algo grande ([motivo]: «importar», «sincronizar»).
  String? copiaAntesDe(String motivo) {
    try {
      if (!archivo.existsSync()) return null;
      dirCopias.createSync(recursive: true);
      final ruta = '${dirCopias.path}${_sep}antes-de-$motivo-${DateTime.now().millisecondsSinceEpoch}.json';
      archivo.copySync(ruta);
      _podar((x) => x.startsWith('antes-de-'), copiasAGuardar);
      return ruta;
    } catch (_) {
      return null;
    }
  }

  /// Copia antes de que una sincronización cambie algo.
  String? copiaAntesDeSincronizar() => copiaAntesDe('sincronizar');

  // ── Sincronización PC ↔ celular ──
  File get archivoSincro => File('$carpeta${_sep}sincronizacion.json');

  Map<String, dynamic>? leerSincro() {
    try {
      final d = jsonDecode(archivoSincro.readAsStringSync());
      return d is Map ? Map<String, dynamic>.from(d) : null;
    } catch (_) {
      return null;
    }
  }

  void escribirSincro(Map<String, dynamic> v) {
    Directory(carpeta).createSync(recursive: true);
    final tmp = File('${archivoSincro.path}.tmp');
    tmp.writeAsStringSync(jsonEncode(v), flush: true);
    tmp.renameSync(archivoSincro.path);
  }

  // ── «La app está abierta» (celular) ──
  //  La app abierta deja una marca que renueva cada 30 s; la sincronización con la app cerrada no
  //  toca nada si la marca es reciente (si no, dos copias de la app escribirían el mismo archivo).
  File get _marcaEnUso => File('$carpeta${_sep}en-uso');
  void marcarEnUso() {
    try {
      Directory(carpeta).createSync(recursive: true);
      _marcaEnUso.writeAsStringSync('${DateTime.now().millisecondsSinceEpoch}');
    } catch (_) {}
  }

  void soltarEnUso() {
    try {
      if (_marcaEnUso.existsSync()) _marcaEnUso.deleteSync();
    } catch (_) {}
  }

  bool enUsoReciente() {
    try {
      final t = int.parse(_marcaEnUso.readAsStringSync().trim());
      return DateTime.now().millisecondsSinceEpoch - t < 90000;
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> leerPreferencias() {
    try {
      final d = jsonDecode(archivoPreferencias.readAsStringSync());
      return d is Map ? Map<String, dynamic>.from(d) : {};
    } catch (_) {
      return {};
    }
  }

  void escribirPreferencias(Map<String, dynamic> v) {
    try {
      Directory(carpeta).createSync(recursive: true);
      escribirSeguro(archivoPreferencias, jsonEncode(v));
    } catch (_) {}
  }

  /// Escribe un archivo sin dejarlo nunca a medias: primero «.tmp» y después se renombra encima.
  static void escribirSeguro(File f, String texto) {
    final tmp = File('${f.path}.tmp');
    tmp.writeAsStringSync(texto, flush: true);
    tmp.renameSync(f.path);
  }

  Map<String, dynamic>? leerVentana() {
    try {
      final d = jsonDecode(archivoVentana.readAsStringSync());
      return d is Map ? Map<String, dynamic>.from(d) : null;
    } catch (_) {
      return null;
    }
  }

  void escribirVentana(Map<String, dynamic> v) {
    try {
      Directory(carpeta).createSync(recursive: true);
      escribirSeguro(archivoVentana, jsonEncode(v));
    } catch (_) {}
  }
}
