// =====================================================================================
//  DÓNDE GUARDA CADA SECCIÓN (Serie JB)
// =====================================================================================
//  Las tres secciones guardan cada una en SU carpeta, como hacían las apps sueltas, pero todas
//  adentro de la carpeta de Serie JB. Así la app nueva arranca vacía (nunca lee ni pisa lo de
//  las apps sueltas, que siguen en %APPDATA%\Registro de Trabajo, ...\Registro de Gastos y
//  ...\Presupuestos JB) y todo lo de Serie JB queda junto:
//
//    PC:      %APPDATA%\Serie JB (Trabajo)\<sección>\datos\...
//    Android: carpeta privada de la app\<sección>\datos\...   (se borra solo al desinstalar)
//
//  <sección> es «Registro de Trabajo», «Registro de Gastos», «Presupuestos» o «Calendario».
//  SERIE_DATOS (variable de entorno) cambia la carpeta base: lo usan las pruebas en Windows.
// =====================================================================================

import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Nombre de la app (ventana, instalador, carpeta de datos).
const nombreSerie = 'Serie JB (Trabajo)';

/// Carpeta de cada sección adentro de la de Serie JB.
const carpetaTrabajo = 'Registro de Trabajo', carpetaGastos = 'Registro de Gastos', carpetaPresupuestos = 'Presupuestos', carpetaCalendario = 'Calendario';

String get _sep => Platform.pathSeparator;

/// Carpeta base de Serie JB en la PC.
String carpetaSeriePC() {
  final o = Platform.environment['SERIE_DATOS'];
  if (o != null && o.isNotEmpty) return o;
  final appdata = Platform.environment['APPDATA'];
  final base = (appdata != null && appdata.isNotEmpty) ? appdata : '${Platform.environment['HOME'] ?? '.'}/.config';
  return '$base$_sep$nombreSerie';
}

/// Carpeta «datos» de una sección en la PC.
String carpetaDatosPC(String seccion) => '${carpetaSeriePC()}$_sep$seccion${_sep}datos';

/// Carpeta «datos» de una sección en Android (carpeta privada de la app).
Future<String> carpetaDatosAndroid(String seccion) async {
  final d = await getApplicationSupportDirectory();
  return '${d.path}$_sep$seccion${_sep}datos';
}

/// Lo de la pantalla general (tema elegido, ventana): `datos\serie` (PC) o la carpeta privada.
Future<String> carpetaGeneral() async {
  if (Platform.isAndroid) return carpetaDatosAndroid('Serie JB');
  return '${carpetaSeriePC()}${_sep}Serie JB';
}

/// Android: copia mensual fuera de la app (Documentos), que no se borra al desinstalar.
String carpetaDocumentosAndroid0(String seccion) => '/storage/emulated/0/Documents/Serie JB/$seccion';
