// ═══════════════════════════════════════════════════════════════════════════════════════════
//  CARPETAS RECORDADAS (dic 2026) — cada sección recuerda en qué carpeta de la PC guardaste o
//  abriste su último archivo, por separado.
//
//  Por qué: Javier guarda el respaldo GENERAL de Serie JB en una carpeta («Serie JB respaldo»,
//  lo recuerda PrefsSerie.carpetaRespaldo) y el respaldo de CADA sección en otra («Registro de
//  trabajo», etc.). Antes, «Exportar respaldo» / «Importar» de cada sección abría siempre
//  Descargas. Ahora cada combinación sección + tipo de archivo tiene su carpeta:
//    trabajo.json · trabajo.pdf · gastos.json · gastos.pdf · gastos.csv · presupuestos.json ·
//    presupuestos.pdf · calendario.json  (la clave es libre: '<sección>.<extensión>')
//  Guardar e importar del mismo tipo comparten la carpeta (lo que guardaste ahí, lo abrís de ahí).
//
//  Dónde se guarda: preferencias.json de la carpeta general (el mismo archivo de PrefsSerie), en
//  la clave «carpetas». main.dart pone [CarpetasRecordadas.archivo] al arrancar; en las pruebas o
//  en una app suelta sin eso, no recuerda nada y todo sigue abriendo Descargas como antes.
//
//  Solo PC: en el celular el selector de archivos de Android no deja elegir dónde abrir (abre en
//  «Recientes» / la última carpeta que Android recuerda solo).
// ═══════════════════════════════════════════════════════════════════════════════════════════
import 'dart:convert';
import 'dart:io';

class CarpetasRecordadas {
  /// preferencias.json de la carpeta general (lo pone main.dart). null → no recuerda nada.
  static String? archivo;

  static Map<String, dynamic> _leerTodo() {
    final a = archivo;
    if (a == null) return {};
    try {
      final d = jsonDecode(File(a).readAsStringSync().replaceFirst('\uFEFF', ''));
      return d is Map ? Map<String, dynamic>.from(d) : {};
    } catch (_) {
      return {};
    }
  }

  /// La carpeta recordada para [clave], solo si todavía existe (un pendrive que ya no está, una
  /// carpeta borrada → null, y quien llama usa Descargas).
  static String? de(String clave) {
    final c = _leerTodo()['carpetas'];
    final v = c is Map ? c[clave] : null;
    if (v is! String || v.isEmpty) return null;
    try {
      return Directory(v).existsSync() ? v : null;
    } catch (_) {
      return null;
    }
  }

  /// La carpeta recordada para [clave] o, si no hay, [porDefecto].
  static String deO(String clave, String porDefecto) => de(clave) ?? porDefecto;

  /// Recuerda la carpeta del archivo [rutaArchivo] (la ruta completa que se guardó o abrió).
  static void recordar(String clave, String rutaArchivo) {
    final a = archivo;
    if (a == null || Platform.isAndroid || rutaArchivo.isEmpty) return;
    try {
      final carpeta = File(rutaArchivo).parent.path;
      if (carpeta.isEmpty || !Directory(carpeta).existsSync()) return;
      final todo = _leerTodo();
      final c = todo['carpetas'] is Map ? Map<String, dynamic>.from(todo['carpetas'] as Map) : <String, dynamic>{};
      if (c[clave] == carpeta) return;
      c[clave] = carpeta;
      todo['carpetas'] = c;
      final f = File(a);
      f.parent.createSync(recursive: true);
      final tmp = File('$a.tmp');
      tmp.writeAsStringSync(jsonEncode(todo), flush: true);
      tmp.renameSync(a);
    } catch (_) {}
  }
}
