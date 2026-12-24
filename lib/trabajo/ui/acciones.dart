// =====================================================================================
//  ACCIONES — respaldo, importar, PDF (las usa el panel de gestión ☰)
// =====================================================================================
//  · exportarRespaldo(): «Exportar Respaldo (.json)» del panel: pregunta DÓNDE guardarlo, en la PC
//    (cuadro «Guardar como» de Windows) y en el celular (el «Guardar como» de Android, donde también
//    aparece Google Drive). El nombre lleva solo el MES y el año (Respaldo_Agenda_Boccanera_2026-12):
//    así, en la PC, al guardarlo en la misma carpeta de respaldo Windows ofrece REEMPLAZAR el del
//    mismo mes en vez de ir juntando uno por día.
//  · importarRespaldo(): «Importar Respaldo». Con el registro vacío reemplaza directo; si ya hay
//    datos pregunta Reemplazar / Combinar (applySnapshot del original). Queda guardado al instante.
//  · imprimirReporte(): arma el PDF y pregunta dónde guardarlo («Guardar como» en la PC y en el
//    celular; la app NO crea carpetas propias de PDFs), o con imprimir: true abre el cuadro de
//    impresión.
// =====================================================================================

import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../datos/registro.dart';
import '../datos/reporte.dart';
import '../datos/respaldo.dart';
import '../datos/util.dart';
import 'estilo.dart';
import '../../serie/carpetas.dart';

/// Carpeta Descargas de Windows (o la que se indique en REGISTRO_DESCARGAS, para las pruebas).
String carpetaDescargas() {
  final o = Platform.environment['REGISTRO_DESCARGAS'];
  if (o != null && o.isNotEmpty) return o;
  final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '.';
  return '$home${Platform.pathSeparator}Downloads';
}

/// Nombre del respaldo: solo mes y año (antes llevaba el día, y en la carpeta de respaldo se iban
/// juntando archivos en vez de reemplazarse).
String nombreRespaldo() => 'Respaldo_Agenda_Boccanera_${fechaISO().substring(0, 7)}.json';

/// «Guardar como…» de Android (ACTION_CREATE_DOCUMENT, hecho en MainActivity.kt): Javier elige la
/// carpeta (Descargas, Documentos, Drive...) y el nombre. Devuelve el nombre con el que quedó, o
/// null si canceló. Android no pisa archivos: si ya hay uno igual, le agrega « (1)».
const _canalGuardar = MethodChannel('registro/guardar_como');
Future<String?> _guardarComoAndroid(String nombre, String tipo, List<int> bytes) =>
    _canalGuardar.invokeMethod<String>('guardar', {'nombre': nombre, 'tipo': tipo, 'bytes': Uint8List.fromList(bytes)});

/// La versión 1.0.23 guardaba los PDF sola en Descargas › Registro de Trabajo JB. Ya no: si esa
/// carpeta quedó VACÍA se borra al abrir la app (si tiene algún PDF, no se toca nada).
void borrarCarpetaViejaDePdfs() {
  const nombre = 'Registro de Trabajo JB';
  final rutas = Platform.isAndroid
      ? ['/storage/emulated/0/Download/$nombre']
      : (Platform.isWindows ? ['${carpetaDescargas()}${Platform.pathSeparator}$nombre'] : <String>[]);
  for (final r in rutas) {
    try {
      final d = Directory(r);
      if (d.existsSync() && d.listSync().isEmpty) d.deleteSync();
    } catch (_) {}
  }
}

/// El cuadro «Guardar como» de Windows (getSaveLocation). Está en una variable solo para que las
/// pruebas puedan comprobar que se abre al tocar «Guardar PDF» / «Exportar Respaldo».
Future<FileSaveLocation?> Function({String? suggestedName, String? initialDirectory, List<XTypeGroup> acceptedTypeGroups, String? confirmButtonText}) pedirDondeGuardar = getSaveLocation;

/// Escribe en la ruta que eligió en Windows. Si falla (casi siempre: ese archivo está abierto en
/// otro programa, como el lector de PDF), lo dice claro.
Future<bool> _escribirEnPc(BuildContext context, String ruta, List<int> bytes) async {
  try {
    File(ruta).writeAsBytesSync(bytes, flush: true);
    return true;
  } catch (e) {
    if (context.mounted) await dialogo(context, 'No se pudo guardar', 'Si ese archivo está abierto en otro programa (por ejemplo, el lector de PDF), cerralo y probá de nuevo, o guardalo con otro nombre.\n\nDetalle: $e');
    return false;
  }
}

Future<void> exportarRespaldo(BuildContext context, Registro r) async {
  await r.guardarAhora();
  if (Platform.isAndroid) {
    try {
      final n = await _guardarComoAndroid(nombreRespaldo(), 'application/json', utf8.encode(r.respaldoTexto()));
      if (n != null && context.mounted) aviso(context, 'Respaldo guardado: $n');
    } catch (e) {
      if (context.mounted) await dialogo(context, 'No se pudo guardar el respaldo', 'Detalle: $e');
    }
    return;
  }
  final loc = await pedirDondeGuardar(
    suggestedName: nombreRespaldo(),
    // (la última carpeta donde guardaste / abriste un respaldo de Trabajo; si no, Descargas)
    initialDirectory: CarpetasRecordadas.deO('trabajo.json', carpetaDescargas()),
    acceptedTypeGroups: const [XTypeGroup(label: 'Respaldo del registro (.json)', extensions: ['json'])],
    confirmButtonText: 'Guardar',
  );
  if (loc == null) return;
  var ruta = loc.path;
  if (!ruta.toLowerCase().endsWith('.json')) ruta += '.json';
  if (!context.mounted) return;
  if (await _escribirEnPc(context, ruta, utf8.encode(r.respaldoTexto())) && context.mounted) {
    CarpetasRecordadas.recordar('trabajo.json', ruta);
    aviso(context, 'Respaldo guardado: ${ruta.split(Platform.pathSeparator).last}');
  }
}

Future<void> importarRespaldo(BuildContext context, Registro r) async {
  // En Android el selector filtra por «tipo de archivo»: se muestran solo los JSON (y los de texto,
  // porque algunas apps guardan el .json como texto). El selector de Android abre en «Recientes»,
  // con lo más nuevo arriba.
  final f = await openFile(
    acceptedTypeGroups: Platform.isAndroid
        ? const [XTypeGroup(label: 'Respaldo (.json)', mimeTypes: ['application/json', 'text/json', 'text/plain'], extensions: ['json'])]
        : const [XTypeGroup(label: 'Respaldo del registro (.json)', extensions: ['json'])],
    confirmButtonText: 'Importar',
    initialDirectory: Platform.isAndroid ? null : CarpetasRecordadas.deO('trabajo.json', carpetaDescargas()),
  );
  if (f == null || !context.mounted) return;
  CarpetasRecordadas.recordar('trabajo.json', f.path);
  final tam = await f.length();
  if (tam > importarMaxMB * 1048576) {
    if (context.mounted) await dialogo(context, 'Archivo demasiado grande', 'Ese archivo pesa ${(tam / 1048576).round()} MB. Un respaldo de la agenda pesa mucho menos (el máximo que se acepta es $importarMaxMB MB): fijate que sea el archivo correcto.');
    return;
  }
  // (se lee en bytes: un .json guardado como «Unicode» con el Bloc de notas viene en UTF-16, y uno
  // con caracteres raros no tiene que hacer fallar la lectura)
  final texto = decodificarTexto(await f.readAsBytes());
  if (!context.mounted) return;
  await importarTexto(context, r, texto);
}

/// Importa el contenido de un respaldo (separado para poder probarlo sin el cuadro de Windows).
Future<bool> importarTexto(BuildContext context, Registro r, String texto) async {
  Respaldo snap;
  try {
    snap = parsearRespaldo(jsonDecode(texto.replaceFirst('﻿', '')));
  } catch (_) {
    await dialogo(context, 'Error al leer el archivo', 'Asegurate de que sea un respaldo de la agenda (.json).');
    return false;
  }
  final local = r.snapshot();
  var modo = 'merge';
  final tengo = r.jornadas.keys.toSet();
  final repetidas = snap.jobs.where((j) => tengo.contains(j['id'])).length;
  final extra = (snap.discarded > 0 ? '\n\n${snap.discarded} registros del archivo no son válidos y se van a descartar.' : '') + (repetidas > 0 ? '\n\n$repetidas de esas jornadas ya existen acá: al COMBINAR queda la versión más nueva de cada una (lo que editaste después del respaldo no se pisa).' : '');
  if (!snap.legacy && !tieneDatos(local)) {
    modo = 'replace';
  } else if (!snap.legacy) {
    if (!context.mounted) return false;
    final m = await elegir<String>(
      context,
      'Importar respaldo',
      'El respaldo tiene ${snap.jobs.length} jornadas${snap.savedAt > 0 ? ' (guardado el ${sello(snap.savedAt)})' : ''}. Ahora tenés ${r.jornadas.length}.\n\nREEMPLAZAR deja la agenda exactamente como el respaldo.\nCOMBINAR suma lo del respaldo a lo que ya tenés.$extra',
      [('Cancelar', 'cancel', false), ('Combinar', 'merge', false), ('Reemplazar', 'replace', true)],
    );
    if (m == null || m == 'cancel') return false;
    modo = m;
  }
  // antes de tocar nada: lo que había queda guardado como copia «antes de importar»
  await r.guardarAhora();
  try {
    r.almacen?.copiaAntesDeImportar();
  } catch (_) {}
  r.aplicarRespaldo(snap, modo);
  await r.guardarAhora();
  if (!context.mounted) return true;
  await dialogo(context, 'Importación exitosa',
      'Se ${modo == 'replace' ? 'restauraron' : 'incorporaron'} ${snap.jobs.length} jornadas${snap.locations != null ? ', ${snap.locations!.length} lugares' : ''}${snap.contacts != null ? ' y ${snap.contacts!.length} contactos' : ''}.${snap.discarded > 0 ? ' Se descartaron ${snap.discarded} registros no válidos.' : ''}\n\nYa quedó guardado en la aplicación.');
  return true;
}

/// Arma el PDF y pregunta dónde guardarlo («Guardar como», en la PC y en el celular), con un nombre
/// que dice qué tiene. No guarda nada por su cuenta en ninguna carpeta. Con [imprimir] abre el
/// cuadro de impresión del aparato.
Future<void> imprimirReporte(BuildContext context, Registro r, List<Map<String, dynamic>> js, OpcionesReporte o, {bool imprimir = false}) async {
  try {
    final Uint8List bytes = await pdfReporte(r, js, o);
    final alcance = o.unaJornada && js.isNotEmpty ? alcanceUnaJornada(js.first) : alcanceReporte(o);
    final nombre = nombreReporte(alcance, o.unaJornada);
    if (imprimir) {
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: nombre);
      return;
    }
    if (Platform.isAndroid) {
      final n = await _guardarComoAndroid('$nombre.pdf', 'application/pdf', bytes);
      if (n != null && context.mounted) aviso(context, 'PDF guardado: $n');
      return;
    }
    final loc = await pedirDondeGuardar(
      suggestedName: '$nombre.pdf',
      initialDirectory: CarpetasRecordadas.deO('trabajo.pdf', carpetaDescargas()),
      acceptedTypeGroups: const [XTypeGroup(label: 'PDF', extensions: ['pdf'])],
      confirmButtonText: 'Guardar',
    );
    if (loc == null) return;
    var ruta = loc.path;
    if (!ruta.toLowerCase().endsWith('.pdf')) ruta += '.pdf';
    if (!context.mounted) return;
    if (await _escribirEnPc(context, ruta, bytes) && context.mounted) {
      CarpetasRecordadas.recordar('trabajo.pdf', ruta);
      aviso(context, 'PDF guardado: ${ruta.split(Platform.pathSeparator).last}');
    }
  } catch (e) {
    if (context.mounted) await dialogo(context, 'No se pudo armar el PDF', 'Detalle: $e');
  }
}

/// Bytes de un .json → texto: UTF-16 (el «Unicode» del Bloc de notas) o UTF-8, con o sin la marca
/// BOM al principio.
String decodificarTexto(List<int> b) {
  if (b.length >= 2 && b[0] == 0xFF && b[1] == 0xFE) {
    return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) b[i] | (b[i + 1] << 8)]);
  }
  if (b.length >= 2 && b[0] == 0xFE && b[1] == 0xFF) {
    return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) (b[i] << 8) | b[i + 1]]);
  }
  return utf8.decode(b, allowMalformed: true).replaceFirst('\uFEFF', '');
}
