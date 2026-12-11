// =====================================================================================
//  ALMACÉN — dónde viven los datos y cómo se escriben (el «respaldo automático»)
// =====================================================================================
//  Archivo de datos:  %APPDATA%\Serie JB (Trabajo)\Registro de Gastos\datos\gastos.json (Windows)
//                     carpeta interna de la app/datos/gastos.json (Android)
//  Formato: el del respaldo .json del HTML original («boccanera_gastos_v1»).
//
//  · CADA CAMBIO se guarda solo (Gastos.marcarCambio → guardarAhora): el .json anterior se
//    reemplaza por uno nuevo. Escritura segura: primero a gastos.json.tmp y después se renombra;
//    si se corta la luz a mitad de un guardado, el gastos.json anterior queda entero.
//  · Copias de seguridad silenciosas en datos\copias: una por día (las últimas 30) y una por mes
//    (las últimas 12, con cómo quedó cada mes). Son silenciosas: solo se usan solas si gastos.json
//    aparece dañado al abrir (no hay botón para restaurarlas, a propósito).
//  · Si gastos.json no se puede leer, se aparta como gastos-dañado-<fecha>.json y se abre la copia
//    más nueva que sirva (avisando).
//  · Un registro vacío nunca reemplaza a uno con datos sin dejar antes una copia aparte.
//  · ventana.json guarda el tamaño y la posición de la ventana; preferencias.json, el tema.
//  · sincronizacion.json: la sincronización PC ↔ celular (activada, aparato conectado y su clave
//    secreta). Va APARTE de gastos.json: la clave nunca sale en un respaldo exportado.
//  · Antes de que una sincronización cambie algo: copia «antes-de-sincronizar-<hora>.json»
//    (quedan las últimas 10).
//
//  REGLA: NO cambiar el nombre de la carpeta «Registro de Gastos» ni del archivo: es donde están
//  los datos (aunque la app cambie de nombre, por ejemplo al pasar a la serie «JB»).
// =====================================================================================

import 'dart:convert';
import 'dart:io';


import 'util.dart' show iso;

import '../../serie/rutas.dart';

/// ¿Hay algún movimiento? (lo que no se puede perder)
bool tieneDatos(Map<String, dynamic>? d) => d != null && d['entries'] is List && (d['entries'] as List).isNotEmpty;

class Almacen {
  Almacen(this.carpeta);

  /// Carpeta de datos de la PC (o la que se indique en GASTOS_DATOS, para las pruebas).
  factory Almacen.dePC() {
    // (Serie JB: la carpeta de esta sección adentro de la de Serie JB; ver lib/serie/rutas.dart.
    // GASTOS_DATOS sigue sirviendo para las pruebas.)
    final override = Platform.environment['GASTOS_DATOS'];
    if (override != null && override.isNotEmpty) return Almacen(override);
    return Almacen(carpetaDatosPC(carpetaGastos));
  }

  /// Según el aparato: en Windows la de la PC; en Android, la carpeta interna y privada de la app.
  static Future<Almacen> delDispositivo() async {
    if (Platform.isAndroid) {
      return Almacen(await carpetaDatosAndroid(carpetaGastos));
    }
    return Almacen.dePC();
  }

  final String carpeta;
  static const copiasAGuardar = 30, mesesAGuardar = 12;

  String get _sep => Platform.pathSeparator;
  File get archivo => File('$carpeta${_sep}gastos.json');
  Directory get dirCopias => Directory('$carpeta${_sep}copias');
  File get archivoVentana => File('$carpeta${_sep}ventana.json');

  void _asegurar() => dirCopias.createSync(recursive: true);

  Map<String, dynamic> _leerJSON(File f) {
    final txt = f.readAsStringSync().replaceFirst('﻿', '');
    final d = jsonDecode(txt);
    if (d is! Map) throw const FormatException('formato inesperado');
    return Map<String, dynamic>.from(d);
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

  /// Lee los datos guardados. Devuelve (datos, aviso). datos = null → registro virgen.
  (Map<String, dynamic>?, String?) leer() {
    _asegurar();
    if (!archivo.existsSync()) return (null, null);
    try {
      final d = _leerJSON(archivo);
      _horaPropia = _horaArchivo();
      return (d, null);
    } catch (_) {
      final apartado = File('$carpeta${_sep}gastos-dañado-${DateTime.now().millisecondsSinceEpoch}.json');
      try {
        archivo.renameSync(apartado.path);
      } catch (_) {}
      final nombreApartado = apartado.uri.pathSegments.last;
      // primero las diarias (de la más nueva a la más vieja), después las mensuales y las «antes-de-vaciar»
      final todas = dirCopias.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList();
      bool diaria(File f) => RegExp(r'[/\\]\d{4}-\d{2}-\d{2}\.json$').hasMatch(f.path);
      final copias = [
        ...todas.where(diaria).toList()..sort((a, b) => b.path.compareTo(a.path)),
        ...todas.where((f) => !diaria(f)).toList()..sort((a, b) => b.path.compareTo(a.path)),
      ];
      for (final c in copias) {
        try {
          final d = _leerJSON(c);
          final nombre = c.uri.pathSegments.last.replaceAll('.json', '');
          return (d, 'El archivo de datos no se pudo leer (quedó apartado como $nombreApartado). Se abrió la copia de seguridad «$nombre».\n\nSi te falta algo, importá tu último respaldo .json desde el menú (☰) → Importar respaldo.');
        } catch (_) {}
      }
      return (null, 'El archivo de datos no se pudo leer (quedó apartado como $nombreApartado) y no había copias de seguridad.\n\nImportá tu último respaldo .json desde el menú (☰) → Importar respaldo.');
    }
  }

  /// Guarda el texto JSON de los datos. Lanza si no se pudo.
  void escribir(String texto, Map<String, dynamic> datos) {
    _asegurar();
    if (!tieneDatos(datos) && archivo.existsSync()) {
      try {
        final viejo = _leerJSON(archivo);
        if (tieneDatos(viejo)) archivo.copySync('${dirCopias.path}${_sep}antes-de-vaciar-${DateTime.now().millisecondsSinceEpoch}.json');
      } catch (_) {}
    }
    _copiaDelMes();
    final tmp = File('${archivo.path}.tmp');
    tmp.writeAsStringSync(texto, flush: true);
    tmp.renameSync(archivo.path);
    _horaPropia = _horaArchivo();
    _copiaDelDia();
  }

  // Cuando se guarda por primera vez en un mes nuevo, ANTES de escribir se copia el archivo tal
  // como quedó el mes anterior: «mensual-2026-11.json» (quedan las últimas 12).
  void _copiaDelMes() {
    try {
      if (!archivo.existsSync()) return;
      final antes = archivo.lastModifiedSync();
      final ahora = DateTime.now();
      if (antes.year == ahora.year && antes.month == ahora.month) return;
      final mes = '${antes.year}-${antes.month.toString().padLeft(2, '0')}';
      archivo.copySync('${dirCopias.path}${_sep}mensual-$mes.json');
      final mensuales = copiasMensuales().reversed.toList(); // más vieja primero
      for (var i = 0; i < mensuales.length - mesesAGuardar; i++) {
        try {
          mensuales[i].deleteSync();
        } catch (_) {}
      }
    } catch (_) {}
  }

  void _copiaDelDia() {
    try {
      archivo.copySync('${dirCopias.path}$_sep${iso(DateTime.now())}.json');
      final diarias = copiasDiarias().reversed.toList(); // más vieja primero
      for (var i = 0; i < diarias.length - copiasAGuardar; i++) {
        try {
          diarias[i].deleteSync();
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Copias mensuales, la más nueva primero.
  List<File> copiasMensuales() {
    if (!dirCopias.existsSync()) return [];
    return dirCopias.listSync().whereType<File>().where((f) => RegExp(r'mensual-\d{4}-\d{2}\.json$').hasMatch(f.path)).toList()..sort((a, b) => b.path.compareTo(a.path));
  }

  /// Copias diarias, la más nueva primero.
  List<File> copiasDiarias() {
    if (!dirCopias.existsSync()) return [];
    return dirCopias.listSync().whereType<File>().where((f) => RegExp(r'[/\\]\d{4}-\d{2}-\d{2}\.json$').hasMatch(f.path)).toList()..sort((a, b) => b.path.compareTo(a.path));
  }

  Map<String, dynamic>? leerCopia(File f) {
    try {
      return _leerJSON(f);
    } catch (_) {
      return null;
    }
  }

  // ── Preferencias de este aparato (avisos ya vistos) y ventana ──
  File get _archivoPrefs => File('$carpeta${_sep}preferencias.json');
  Map<String, dynamic> leerPrefs() {
    try {
      return Map<String, dynamic>.from(jsonDecode(_archivoPrefs.readAsStringSync()) as Map);
    } catch (_) {
      return {};
    }
  }

  void escribirPrefs(Map<String, dynamic> v) {
    try {
      _asegurar();
      _archivoPrefs.writeAsStringSync(jsonEncode(v));
    } catch (_) {}
  }

  Map<String, dynamic>? leerVentana() {
    try {
      return Map<String, dynamic>.from(jsonDecode(archivoVentana.readAsStringSync()) as Map);
    } catch (_) {
      return null;
    }
  }

  void escribirVentana(Map<String, dynamic> v) {
    try {
      _asegurar();
      archivoVentana.writeAsStringSync(jsonEncode(v));
    } catch (_) {}
  }

  // ── «La app está abierta» (celular) ──
  //  La app abierta deja una marca que renueva cada 30 s; la sincronización con la app cerrada no
  //  toca nada si la marca es reciente (si no, dos copias de la app escribirían el mismo archivo).
  File get _marcaEnUso => File('$carpeta${_sep}en-uso');
  void marcarEnUso() {
    try {
      _asegurar();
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

  // ── Sincronización PC ↔ celular ──
  File get archivoSincro => File('$carpeta${_sep}sincronizacion.json');

  Map<String, dynamic>? leerSincro() {
    try {
      return Map<String, dynamic>.from(jsonDecode(archivoSincro.readAsStringSync()) as Map);
    } catch (_) {
      return null;
    }
  }

  void escribirSincro(Map<String, dynamic> v) {
    _asegurar();
    final tmp = File('${archivoSincro.path}.tmp');
    tmp.writeAsStringSync(jsonEncode(v), flush: true);
    tmp.renameSync(archivoSincro.path);
  }

  static const copiasSincroAGuardar = 10;

  /// Foto de seguridad antes de que una sincronización cambie algo (quedan las últimas 10).
  String? copiaAntesDeSincronizar() {
    if (!archivo.existsSync()) return null;
    _asegurar();
    final ruta = '${dirCopias.path}${_sep}antes-de-sincronizar-${DateTime.now().millisecondsSinceEpoch}.json';
    archivo.copySync(ruta);
    final viejas = copiasAntesDeSincronizar();
    for (var i = copiasSincroAGuardar; i < viejas.length; i++) {
      try {
        viejas[i].deleteSync();
      } catch (_) {}
    }
    return ruta;
  }

  /// Foto de seguridad antes de IMPORTAR un respaldo (sobre todo «Reemplazar todo»): copia del
  /// archivo actual como «antes-de-importar-<hora>.json» en datos\copias (quedan las últimas 10).
  /// El «Deshacer» del aviso dura unos segundos; esta copia queda por si te das cuenta más tarde.
  String? copiaAntesDeImportar() {
    if (!archivo.existsSync()) return null;
    _asegurar();
    final ruta = '${dirCopias.path}${_sep}antes-de-importar-${DateTime.now().millisecondsSinceEpoch}.json';
    archivo.copySync(ruta);
    final viejas = dirCopias.listSync().whereType<File>().where((f) => f.path.contains('antes-de-importar-')).toList()..sort((a, b) => b.path.compareTo(a.path));
    for (var i = copiasSincroAGuardar; i < viejas.length; i++) {
      try {
        viejas[i].deleteSync();
      } catch (_) {}
    }
    return ruta;
  }

  /// Fotos «antes de sincronizar», la más nueva primero.
  List<File> copiasAntesDeSincronizar() {
    if (!dirCopias.existsSync()) return [];
    return dirCopias.listSync().whereType<File>().where((f) => f.path.contains('antes-de-sincronizar-')).toList()
      ..sort((a, b) => b.path.compareTo(a.path));
  }
}
