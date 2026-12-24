// =====================================================================================
//  ACCIONES — PDF para el cliente, respaldo .json, importar, imprimir
// =====================================================================================
//  Todos los presupuestos viven ADENTRO de la app (ver datos/editor.dart). Lo que sale afuera:
//
//  · descargarPdf(): el PDF de un presupuesto para mandarle al cliente.
//      PC: directo a DESCARGAS, sin preguntar, o a la carpeta elegida en ☰ → «Dónde se guardan los
//      PDF» (por ejemplo, la de Google Drive), con una SUBCARPETA por presupuesto si se pidió
//      («FECHA - DIRECCIÓN - CLIENTE - TRABAJO», como las carpetas que ya usaba con los Word).
//      Con el mismo nombre se REEMPLAZA (volver a bajar el mismo presupuesto corregido no junta
//      copias). Si el PDF está abierto en otro programa, lo dice claro.
//      Celular: el «Guardar como» de Android (MainActivity.kt): se elige la carpeta.
//      Si el presupuesto era un Borrador, el aviso ofrece «Marcar como enviado».
//  · exportarRespaldo(): UN .json con TODO (presupuestos, papelera, Mis datos, aclaraciones).
//      Nombre sin hora, solo año y mes («Presupuestos JB - Respaldo 2026-12.json»): el del mes se
//      reemplaza en la carpeta de respaldos en vez de juntar decenas.
//  · importar(): uno o VARIOS .json a la vez. Un respaldo → pregunta Sumar o Reemplazar todo. Un
//      presupuesto suelto (de esta app o del HTML viejo) → se suma a la lista. No se duplica nada
//      (mismo id → queda el más nuevo; mismo contenido → «ya estaba»).
//  · exportarJsonDe(): el .json de UN presupuesto (el formato del HTML), por si hace falta.
//  · imprimir(): el cuadro de impresión del sistema, con el mismo PDF.
// =====================================================================================

import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../datos/editor.dart';
import '../datos/pdf.dart';
import '../datos/presupuesto.dart';
import 'estilo.dart';
import '../../serie/carpetas.dart';

/// Tope de un respaldo (con miles de presupuestos sigue siendo mucho menos).
const maxRespaldoBytes = 300 * 1024 * 1024;

/// Cuántos archivos se leen como mucho de una vez (importar varios).
const maxArchivosCarpeta = 5000;

/// Carpeta Descargas de la PC (o la que se indique en PRESUPUESTOS_DESCARGAS, para las pruebas).
String carpetaDescargas() {
  final o = Platform.environment['PRESUPUESTOS_DESCARGAS'];
  if (o != null && o.isNotEmpty) return o;
  final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '.';
  return '$home${Platform.pathSeparator}Downloads';
}

/// Nombre del respaldo: solo año y mes (se reemplaza el del mes en la carpeta de respaldos).
String nombreRespaldo([DateTime? d]) => 'Presupuestos JB - Respaldo ${isoDia(d ?? DateTime.now()).substring(0, 7)}.json';

/// «Guardar como…» de Android (ACTION_CREATE_DOCUMENT, hecho en MainActivity.kt). Devuelve el
/// nombre con el que quedó, o null si se canceló.
const _canalGuardar = MethodChannel('presupuestos/guardar_como');
Future<String?> _guardarComoAndroid(String nombre, String tipo, List<int> bytes) =>
    _canalGuardar.invokeMethod<String>('guardar', {'nombre': nombre, 'tipo': tipo, 'bytes': Uint8List.fromList(bytes)});

/// El cuadro «Guardar como» de Windows (en una variable para las pruebas).
Future<FileSaveLocation?> Function({String? suggestedName, String? initialDirectory, List<XTypeGroup> acceptedTypeGroups, String? confirmButtonText}) pedirDondeGuardar = getSaveLocation;

/// Para las pruebas: lo que devuelve el selector de archivos (varios a la vez).
Future<List<XFile>> Function({List<XTypeGroup> acceptedTypeGroups, String? confirmButtonText, String? initialDirectory}) elegirArchivos = openFiles;

/// Para las pruebas: el cuadro de Windows para elegir una carpeta.
Future<String?> Function({String? initialDirectory, String? confirmButtonText}) pedirCarpeta = getDirectoryPath;

/// PC: la carpeta donde va el PDF de [p]: Descargas o la elegida en ☰, y adentro (si se pidió)
/// una subcarpeta por presupuesto con el nombre «FECHA - DIRECCIÓN - CLIENTE - TRABAJO».
String carpetaDe(Editor ed, Presupuesto p) {
  final base = ed.carpetaDestino ?? carpetaDescargas();
  return ed.subcarpeta ? '$base${Platform.pathSeparator}${p.nombreJson}' : base;
}

/// Nombre corto de la carpeta para los avisos («Descargas», «Presupuestos»…).
String nombreCarpeta(Editor ed) {
  final c = ed.carpetaDestino;
  if (c == null) return 'Descargas';
  final partes = c.split(RegExp(r'[\\/]')).where((x) => x.isNotEmpty).toList();
  return partes.isEmpty ? c : partes.last;
}

/// Escribe un archivo en [carpeta] (PC). Devuelve la ruta, o null si no se pudo (avisando).
Future<String?> _aCarpeta(BuildContext context, String carpeta, String nombre, List<int> bytes, {String? raiz}) async {
  final dir = Directory(carpeta);
  final ruta = '${dir.path}${Platform.pathSeparator}$nombre';
  // la carpeta ELEGIDA tiene que existir (si es de Google Drive y Drive está cerrado, no está): no
  // se inventan carpetas en un disco que no aparece
  if (raiz != null && !Directory(raiz).existsSync()) {
    if (context.mounted) {
      await dialogo(context, 'No encuentro la carpeta elegida', 'No aparece «$raiz». Si es de Google Drive, fijate que Drive esté abierto. También podés elegir otra en el menú (las tres rayitas), «Dónde se guardan los PDF», o volver a Descargas.');
    }
    return null;
  }
  try {
    dir.createSync(recursive: true);
    File(ruta).writeAsBytesSync(bytes, flush: true);
    return ruta;
  } catch (e) {
    if (context.mounted) {
      await dialogo(context, 'No se pudo guardar «$nombre»', 'Si ese archivo está abierto en otro programa (por ejemplo, el lector de PDF), cerralo y probá de nuevo.\n\nDetalle: $e');
    }
    return null;
  }
}

/// Dónde quedó el último archivo guardado con [guardarComo] (PC), para comprobarlo.
String? _ultimaRuta;

/// Guarda un archivo donde el usuario elija (PC: «Guardar como» de Windows; celular: Android).
Future<String?> guardarComo(BuildContext context, {required String nombre, required String extension, required String tipo, required String etiqueta, required List<int> bytes}) async {
  _ultimaRuta = null;
  if (Platform.isAndroid) {
    try {
      return await _guardarComoAndroid(nombre, tipo, bytes);
    } catch (e) {
      if (context.mounted) await dialogo(context, 'No se pudo guardar', 'Detalle: $e');
      return null;
    }
  }
  // (cada tipo de archivo de Presupuestos recuerda su última carpeta: lib/serie/carpetas.dart)
  final loc = await pedirDondeGuardar(
    suggestedName: nombre,
    initialDirectory: CarpetasRecordadas.deO('presupuestos.$extension', carpetaDescargas()),
    acceptedTypeGroups: [XTypeGroup(label: etiqueta, extensions: [extension])],
    confirmButtonText: 'Guardar',
  );
  if (loc == null || !context.mounted) return null;
  var ruta = loc.path;
  if (!ruta.toLowerCase().endsWith('.$extension')) ruta += '.$extension';
  _ultimaRuta = ruta;
  CarpetasRecordadas.recordar('presupuestos.$extension', ruta);
  try {
    // (primero un .tmp y después se renombra encima: si se corta a la mitad o el disco se llena,
    // el respaldo anterior con el mismo nombre queda entero)
    final tmp = File('$ruta.tmp');
    tmp.writeAsBytesSync(bytes, flush: true);
    tmp.renameSync(ruta);
  } catch (e) {
    try {
      final tmp = File('$ruta.tmp');
      if (tmp.existsSync()) tmp.deleteSync();
    } catch (_) {}
    if (context.mounted) await dialogo(context, 'No se pudo guardar', 'Si ese archivo está abierto en otro programa, cerralo y probá de nuevo, o guardalo con otro nombre.\n\nDetalle: $e');
    return null;
  }
  return ruta.split(Platform.pathSeparator).last;
}

// ── PDF ──────────────────────────────────────────────────────────────────────────

/// Descarga el PDF de [p] (por defecto, el abierto). Devuelve true si se guardó.
Future<bool> descargarPdf(BuildContext context, Editor ed, [Presupuesto? p]) async {
  final pr = p ?? ed.actual;
  if (pr == null) return false;
  await ed.guardarAhora();
  // PC: la carpeta ELEGIDA tiene que existir (si es de Google Drive y Drive está cerrado, no
  // está): se avisa antes de armar nada
  final raiz = ed.carpetaDestino;
  if (!Platform.isAndroid && raiz != null && !Directory(raiz).existsSync()) {
    if (context.mounted) {
      await dialogo(context, 'No encuentro la carpeta elegida', 'No aparece «$raiz». Si es de Google Drive, fijate que Drive esté abierto. También podés elegir otra en el menú (las tres rayitas), «Dónde se guardan los PDF», o volver a Descargas.');
    }
    return false;
  }
  List<int> bytes;
  try {
    bytes = await pdfPresupuesto(pr, autor: pr.me['name'] ?? '');
  } catch (e) {
    if (context.mounted) await dialogo(context, 'No se pudo armar el PDF', 'El presupuesto sigue guardado en la app.\n\nDetalle: $e');
    return false;
  }
  if (!context.mounted) return false;
  String mensaje;
  if (Platform.isAndroid) {
    String? n;
    try {
      n = await _guardarComoAndroid('${pr.nombrePdf}.pdf', 'application/pdf', bytes);
    } catch (e) {
      if (context.mounted) await dialogo(context, 'No se pudo guardar', 'Detalle: $e');
      return false;
    }
    if (n == null) return false;
    mensaje = 'PDF guardado';
  } else {
    final r = await _aCarpeta(context, carpetaDe(ed, pr), '${pr.nombrePdf}.pdf', bytes, raiz: ed.carpetaDestino);
    if (r == null) return false;
    mensaje = ed.subcarpeta ? 'PDF guardado en su carpeta dentro de ${nombreCarpeta(ed)}' : 'PDF guardado en ${nombreCarpeta(ed)}';
  }
  final eraBorrador = pr.estado == 'borrador';
  ed.marcarPdf(pr);
  if (context.mounted) {
    if (eraBorrador) {
      avisoAccion(context, mensaje, 'Marcar como enviado', () => ed.cambiarEstado(pr, 'enviado'));
    } else {
      aviso(context, mensaje);
    }
  }
  return true;
}

/// El .json de UN presupuesto (el formato del HTML), por si hace falta abrirlo en el HTML.
Future<void> exportarJsonDe(BuildContext context, Editor ed, Presupuesto p) async {
  await ed.guardarAhora();
  if (!context.mounted) return;
  final n = await guardarComo(context, nombre: '${p.nombreJson}.json', extension: 'json', tipo: 'application/json', etiqueta: 'Presupuesto (.json)', bytes: utf8.encode(p.toJsonTexto(themeMode: ed.modoTema)));
  if (n != null && context.mounted) aviso(context, 'Guardado: $n');
}

/// Imprimir (o «Guardar como PDF» desde el cuadro de impresión del sistema).
Future<void> imprimir(BuildContext context, Editor ed, [Presupuesto? p]) async {
  final pr = p ?? ed.actual;
  if (pr == null) return;
  await ed.guardarAhora();
  try {
    await Printing.layoutPdf(name: pr.nombrePdf, onLayout: (_) => pdfPresupuesto(pr, autor: pr.me['name'] ?? ''));
  } catch (e) {
    if (context.mounted) await dialogo(context, 'No se pudo imprimir', 'Detalle: $e');
  }
}

/// PC: elegir la carpeta donde se guardan los PDF.
Future<void> elegirCarpetaDestino(BuildContext context, Editor ed) async {
  final c = await pedirCarpeta(initialDirectory: ed.carpetaDestino ?? carpetaDescargas(), confirmButtonText: 'Usar esta carpeta');
  if (c == null || c.isEmpty || !context.mounted) return;
  ed.cambiarDestino(carpeta: c);
  aviso(context, 'Los PDF se van a guardar en «${nombreCarpeta(ed)}»');
}

// ── Respaldo ─────────────────────────────────────────────────────────────────────

/// El respaldo: TODO (presupuestos, papelera, Mis datos, aclaraciones, contactos, lugares e
/// historial) en un .json. Antes de guardarlo se comprueba que se vuelve a leer entero (lo mismo
/// que haría «Importar»); en la PC, además, se relee el archivo ya escrito.
Future<void> exportarRespaldo(BuildContext context, Editor ed) async {
  await ed.guardarAhora();
  if (!context.mounted) return;
  final texto = ed.respaldoTexto();
  final esperado = resumenRespaldo(leerBase(ed.base()));
  if (resumenRespaldo(leerBase(jsonDecode(texto))) != esperado) {
    await dialogo(context, 'No se guardó el respaldo', 'Al comprobarlo, no se leía completo. Tus presupuestos siguen guardados en la app. Probá de nuevo en un rato.');
    return;
  }
  final n = await guardarComo(context, nombre: nombreRespaldo(), extension: 'json', tipo: 'application/json', etiqueta: 'Respaldo de presupuestos (.json)', bytes: utf8.encode(texto));
  if (n == null || !context.mounted) return;
  // PC: releer lo que quedó en el disco (Drive, un pendrive lleno…)
  final ruta = _ultimaRuta;
  if (!Platform.isAndroid && ruta != null) {
    String? leido;
    try {
      leido = resumenRespaldo(leerBase(jsonDecode(decodificarTexto(File(ruta).readAsBytesSync()))));
    } catch (_) {}
    if (leido != esperado) {
      if (context.mounted) await dialogo(context, 'El respaldo quedó incompleto', 'Se guardó «$n», pero al volver a leerlo no está completo. Guardalo de nuevo (mejor en otra carpeta o en el disco de la PC).');
      return;
    }
  }
  if (context.mounted) aviso(context, 'Respaldo guardado y comprobado: $n ($esperado)');
}

/// «12 presupuestos · 3 en la papelera · 8 contactos · 7 lugares»: para comparar el respaldo
/// escrito con lo que hay en la app.
String resumenRespaldo(Base? b) {
  if (b == null) return '';
  String n(int x, String uno, String varios) => '$x ${x == 1 ? uno : varios}';
  final pap = b.borrados.keys.where((k) => k.startsWith('p:')).length;
  return [
    n(b.lista.length, 'presupuesto', 'presupuestos'),
    if (pap > 0) '$pap en la papelera',
    n(b.contactos.length, 'contacto', 'contactos'),
    n(b.lugares.length, 'lugar', 'lugares'),
  ].join(' · ');
}

// ── Importar ─────────────────────────────────────────────────────────────────────

/// Lo que se encontró en los archivos elegidos.
class Lectura {
  final sueltos = <Presupuesto>[];
  final respaldos = <Base>[];
  int invalidos = 0, grandes = 0;
}

/// Lee el contenido de UN archivo y lo agrega a [l] (presupuesto suelto, respaldo o inválido).
void leerContenido(Lectura l, String texto) {
  Object? d;
  try {
    d = jsonDecode(texto);
  } catch (_) {}
  final b = leerBase(d);
  if (b != null) {
    l.respaldos.add(b);
    return;
  }
  final p = leerPresupuesto(d);
  if (p != null) {
    l.sueltos.add(p.p);
  } else {
    l.invalidos++;
  }
}

/// Elegir uno o varios .json (presupuestos sueltos o un respaldo) y sumarlos.
Future<void> importar(BuildContext context, Editor ed) async {
  final fs = await elegirArchivos(
    acceptedTypeGroups: Platform.isAndroid
        ? const [XTypeGroup(label: 'Presupuestos (.json)', mimeTypes: ['application/json', 'text/json', 'text/plain', 'application/octet-stream'], extensions: ['json'])]
        : const [XTypeGroup(label: 'Presupuestos o respaldo (.json)', extensions: ['json'])],
    confirmButtonText: 'Importar',
    initialDirectory: Platform.isAndroid ? null : CarpetasRecordadas.deO('presupuestos.json', carpetaDescargas()),
  );
  if (fs.isEmpty || !context.mounted) return;
  CarpetasRecordadas.recordar('presupuestos.json', fs.first.path);
  final l = Lectura();
  for (final f in fs.take(maxArchivosCarpeta)) {
    try {
      final tam = await f.length();
      if (tam > maxRespaldoBytes) {
        l.grandes++;
        continue;
      }
      leerContenido(l, decodificarTexto(await f.readAsBytes()));
    } catch (_) {
      l.invalidos++;
    }
  }
  if (!context.mounted) return;
  await aplicarLectura(context, ed, l);
}

/// Aplica lo leído: los respaldos preguntan Sumar / Reemplazar; los sueltos se suman.
Future<void> aplicarLectura(BuildContext context, Editor ed, Lectura l) async {
  if (l.respaldos.isEmpty && l.sueltos.isEmpty) {
    await dialogo(context, 'No se importó nada', l.grandes > 0 ? 'El archivo es demasiado grande para ser un respaldo.' : 'Ese archivo no es un presupuesto ni un respaldo de Presupuestos JB.');
    return;
  }
  final r = Sumados();
  if (l.respaldos.length == 1 && l.sueltos.isEmpty) {
    final b = l.respaldos.first;
    final n = b.lista.length;
    final que = await elegirLista<String>(
      context,
      'Importar respaldo',
      'Tiene $n ${n == 1 ? 'presupuesto' : 'presupuestos'}.\n\nSUMAR agrega lo que falte y actualiza lo que cambió, sin borrar nada.\nREEMPLAZAR TODO deja la app como el respaldo: lo de ahora que no esté en el respaldo va a la papelera (y queda una copia interna de todo).',
      [('Sumar a lo que tengo', 'sumar', true), ('Reemplazar todo', 'reemplazar', false), ('Cancelar', '', false)],
    );
    if (que == null || que.isEmpty || !context.mounted) return;
    if (que == 'reemplazar' && !await confirmar(context, '¿Reemplazar todo?', 'Los ${ed.lista.length} presupuestos de ahora se cambian por los $n del respaldo.')) return;
    final s = ed.importarBase(b, reemplazar: que == 'reemplazar');
    if (context.mounted) aviso(context, que == 'reemplazar' ? 'Listo: ${s.nuevos} ${s.nuevos == 1 ? 'presupuesto' : 'presupuestos'}' : s.texto());
    return;
  }
  // varios archivos: todo se SUMA (nunca se reemplaza nada sin preguntar). Antes, una copia.
  await ed.guardarAhora();
  ed.almacen?.copiaAntesDe('importar');
  for (final b in l.respaldos) {
    final s = ed.importarBase(b, reemplazar: false);
    r
      ..nuevos += s.nuevos
      ..actualizados += s.actualizados
      ..repetidos += s.repetidos;
  }
  // (cuenta como importación: lo que entra no genera avisos en Serie JB)
  if (l.sueltos.isNotEmpty) ed.importaciones++;
  ed.sumar(l.sueltos, r);
  r.invalidos = l.invalidos + l.grandes;
  if (context.mounted) aviso(context, r.texto(), r.nuevos + r.actualizados == 0 ? 'warn' : '');
}
