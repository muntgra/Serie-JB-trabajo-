// =====================================================================================
//  ALMACÉN — dónde viven los datos en la PC y cómo se escriben
// =====================================================================================
//  Archivo de datos:  %APPDATA%\Serie JB (Trabajo)\Registro de Trabajo\datos\registro.json (Windows)
//                     carpeta interna de la app/datos/registro.json (Android)
//  (la MISMA carpeta y el MISMO archivo que usaba la primera versión de la app: al
//  actualizar no se pierde nada; aunque la app pasó a llamarse «Registro de Trabajo JB», la
//  carpeta de datos NO se renombra). Formato: el del respaldo .json ("boccanera_backup_v2").
//
//  · Escritura segura: primero a registro.json.tmp y después se renombra. Si se corta la luz a
//    mitad de un guardado, el registro.json anterior queda entero.
//  · Copias de seguridad silenciosas: una por día en datos\copias (las últimas 30). No hay
//    pantalla para esto a propósito (Javier no quiere sistemas de copias complicados): existen
//    solo para que un archivo dañado nunca signifique perder todo.
//  · Si registro.json no se puede leer, se aparta como registro-dañado-<fecha>.json y se abre la
//    copia diaria más nueva que sirva (avisando).
//  · Un registro vacío nunca reemplaza a uno con datos sin dejar antes una copia aparte.
//  · ventana.json guarda el tamaño y la posición de la ventana.
//
//  REGLA: no cambiar el nombre de la carpeta "Registro de Trabajo": es donde están los datos.
// =====================================================================================

import 'dart:convert';
import 'dart:io';

import 'respaldo.dart' show tieneDatos;

import 'util.dart' show fechaISO;

import '../../serie/rutas.dart';

class Almacen {
  Almacen(this.carpeta);

  /// Carpeta de datos de la PC (o la que se indique, para las pruebas).
  factory Almacen.dePC() {
    // (Serie JB: la carpeta de esta sección adentro de la de Serie JB; ver lib/serie/rutas.dart.
    // REGISTRO_DATOS sigue sirviendo para las pruebas.)
    final override = Platform.environment['REGISTRO_DATOS'];
    if (override != null && override.isNotEmpty) return Almacen(override);
    return Almacen(carpetaDatosPC(carpetaTrabajo));
  }

  /// Carpeta de datos según el aparato: en Windows la de la PC (dePC); en Android, la carpeta
  /// interna y privada de la app (se borra solo si se desinstala la app).
  static Future<Almacen> delDispositivo() async {
    if (Platform.isAndroid) {
      return Almacen(await carpetaDatosAndroid(carpetaTrabajo));
    }
    return Almacen.dePC();
  }

  final String carpeta;
  static const copiasAGuardar = 30;

  String get _sep => Platform.pathSeparator;
  File get archivo => File('$carpeta${_sep}registro.json');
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
  /// lo cambió otro (la sincronización en segundo plano del celular): hay que volver a leerlo.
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
      final apartado = File('$carpeta${_sep}registro-dañado-${DateTime.now().millisecondsSinceEpoch}.json');
      try {
        archivo.renameSync(apartado.path);
      } catch (_) {}
      final nombreApartado = apartado.uri.pathSegments.last;
      // primero las copias diarias, de la más nueva a la más vieja; después las «antes-de-vaciar»
      final todas = dirCopias.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList();
      bool diaria(File f) => RegExp(r'\d{4}-\d{2}-\d{2}\.json$').hasMatch(f.path);
      final copias = [
        ...todas.where(diaria).toList()..sort((a, b) => b.path.compareTo(a.path)),
        ...todas.where((f) => !diaria(f)).toList()..sort((a, b) => b.path.compareTo(a.path)),
      ];
      for (final c in copias) {
        try {
          final d = _leerJSON(c);
          final nombre = c.uri.pathSegments.last.replaceAll('.json', '');
          return (d, 'El archivo de datos no se pudo leer (quedó apartado como $nombreApartado). Se abrió la copia de seguridad del $nombre.\n\nSi te falta algo, importá tu último respaldo .json desde el menú de las tres rayitas (arriba a la izquierda), sección «Respaldo (.json)».');
        } catch (_) {}
      }
      return (null, 'El archivo de datos no se pudo leer (quedó apartado como $nombreApartado) y no había copias de seguridad.\n\nImportá tu último respaldo .json desde el menú de las tres rayitas (arriba a la izquierda), sección «Respaldo (.json)».');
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

  // ── Respaldo mensual ──
  //  Cuando se guarda por primera vez en un mes nuevo, ANTES de escribir se copia el archivo tal
  //  como quedó el mes anterior: «mensual-2026-11.json» (quedan las últimas 12). En el celular
  //  además se deja una copia en Documentos/Serie JB/Registro de Trabajo, que Android NO borra si se
  //  desinstala la app (se puede importar con «Importar Respaldo»).
  static const mesesAGuardar = 12;
  static String carpetaDocumentosAndroid = carpetaDocumentosAndroid0(carpetaTrabajo);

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
      if (Platform.isAndroid) {
        try {
          Directory(carpetaDocumentosAndroid).createSync(recursive: true);
          var destino = File('$carpetaDocumentosAndroid/Respaldo mensual $mes.json');
          // (si quedó uno de una instalación anterior, Android no deja pisarlo: va con otro nombre)
          try {
            archivo.copySync(destino.path);
          } catch (_) {
            destino = File('$carpetaDocumentosAndroid/Respaldo mensual $mes (${ahora.millisecondsSinceEpoch}).json');
            archivo.copySync(destino.path);
          }
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Copias mensuales, la más nueva primero.
  List<File> copiasMensuales() {
    if (!dirCopias.existsSync()) return [];
    return dirCopias.listSync().whereType<File>().where((f) => RegExp(r'mensual-\d{4}-\d{2}\.json$').hasMatch(f.path)).toList()
      ..sort((a, b) => b.path.compareTo(a.path));
  }

  /// Copias diarias, la más nueva primero.
  List<File> copiasDiarias() {
    if (!dirCopias.existsSync()) return [];
    return dirCopias.listSync().whereType<File>().where((f) => RegExp(r'\d{4}-\d{2}-\d{2}\.json$').hasMatch(f.path) && !f.path.contains('mensual')).toList()
      ..sort((a, b) => b.path.compareTo(a.path));
  }

  // ── «La app está abierta» (celular) ──
  //  La app abierta deja una marca que renueva cada 30 s; la sincronización en segundo plano no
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

  // ── Preferencias de este aparato (arranque con Windows, avisos ya vistos) ──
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

  void _copiaDelDia() {
    try {
      archivo.copySync('${dirCopias.path}$_sep${fechaISO()}.json');
      final diarias = dirCopias.listSync().whereType<File>().where((f) => RegExp(r'\d{4}-\d{2}-\d{2}\.json$').hasMatch(f.path)).toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      final sobran = diarias.length - copiasAGuardar;
      for (var i = 0; i < sobran; i++) {
        try {
          diarias[i].deleteSync();
        } catch (_) {}
      }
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

  // ── Sincronización PC ↔ celular ──

  /// Configuración de la sincronización (activada, aparato emparejado y su clave, última vez).
  /// Va en un archivo aparte, NO en registro.json: así la clave del emparejamiento nunca sale en
  /// un respaldo exportado.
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

  /// Foto de seguridad antes de sincronizar: copia del archivo actual en copias/ como
  /// «antes-de-sincronizar-<hora>.json» (quedan las últimas 10). Devuelve la ruta.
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

  /// Foto de seguridad antes de IMPORTAR un respaldo (sobre todo «Reemplazar»): copia del archivo
  /// actual como «antes-de-importar-<hora>.json» (quedan las últimas 10). Devuelve la ruta.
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

  Map<String, dynamic>? leerCopia(File f) {
    try {
      return _leerJSON(f);
    } catch (_) {
      return null;
    }
  }
}
