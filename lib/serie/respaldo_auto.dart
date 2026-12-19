// =====================================================================================
//  RESPALDO AUTOMÁTICO DE SERIE JB (carpeta «Respaldo automático», a la vista)
// =====================================================================================
//  Aparte del respaldo que exportás a mano, Serie JB deja SOLA una copia de TODO (las tres
//  secciones, en el mismo formato que «Respaldo → Exportar todo») cada vez que cambiás algo:
//
//    PC:       %APPDATA%\Serie JB (Trabajo)\Respaldo automático\
//    Celular:  Documentos/Serie JB/Respaldo automático/  (Android no la borra al desinstalar)
//
//  Adentro:
//    · «Serie JB - Respaldo automático.json»: SIEMPRE lo último (se reemplaza a cada cambio).
//    · «Serie JB - AAAA-MM-DD.json»: cómo quedó cada día (los últimos [diasAGuardar] días).
//    · «LEEME.txt»: qué es cada archivo y cómo se usa.
//  Se importa igual que cualquier respaldo: pantalla general → Respaldo → Importar respaldo.
//  En la PC, el menú Inicio tiene un acceso «Respaldo automático (Serie JB)» que abre la carpeta,
//  y en la pantalla general, Respaldo → «Abrir la carpeta del respaldo automático».
//
//  CUÁNDO: escucha las tres secciones y, 3 segundos después del último cambio, arma el respaldo;
//  si el contenido no cambió (solo cambió lo que se mira: mes, filtros…), no escribe nada. Se
//  escribe primero a un archivo «.tmp» y después se reemplaza (un corte de luz no deja un archivo
//  a medias). Al cerrar la app ([guardarYa]) se escribe enseguida lo pendiente.
//  RED DE SEGURIDAD (dic 2026): si de un respaldo al siguiente desaparece MÁS DE LA MITAD de lo
//  guardado (jornadas, movimientos, presupuestos, contactos…), antes de pisar «lo último» se deja
//  una copia aparte, «Serie JB - Antes de un cambio grande AAAA-MM-DD HH-MM.json», que no se poda:
//  un «Reemplazar todo» con el archivo equivocado o un borrado sin querer se recuperan de ahí.
//  Nunca molesta: si no se puede escribir (disco lleno, permiso), queda en [error] y reintenta
//  con el próximo cambio; los datos de cada sección siguen en su lugar de siempre.
// =====================================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../gastos/datos/gastos.dart';
import '../calendario/datos/agenda.dart' as ca;
import '../presupuestos/datos/editor.dart';
import '../trabajo/datos/registro.dart';
import 'respaldo_serie.dart' show tipoRespaldoSerie;
import 'rutas.dart';

const nombreCarpetaAuto = 'Respaldo automático';
const nombreArchivoAuto = 'Serie JB - Respaldo automático.json';
const diasAGuardar = 30;

/// Carpeta del respaldo automático (la PC: junto a las carpetas de las secciones; el celular: en
/// Documentos, para que se vea y quede aunque se desinstale).
String carpetaRespaldoAuto() {
  final sep = Platform.pathSeparator;
  if (Platform.isAndroid) return '/storage/emulated/0/Documents/Serie JB/$nombreCarpetaAuto';
  return '${carpetaSeriePC()}$sep$nombreCarpetaAuto';
}

/// El de la app (lo pone el marco; lo usa el botón «Respaldo» de la pantalla general).
RespaldoAuto? respaldoAutoSerie;

class RespaldoAuto {
  RespaldoAuto({required this.registro, required this.gastos, required this.editor, this.agenda, String? carpeta, this.demora = const Duration(seconds: 3)}) : carpeta = carpeta ?? carpetaRespaldoAuto();
  final Registro registro;
  final Gastos gastos;
  final Editor editor;
  /// El Calendario (null en pruebas viejas).
  final ca.Agenda? agenda;
  final String carpeta;
  final Duration demora;

  Timer? _t;
  String? _huella;
  bool _activo = false;
  /// Cuántas cosas tenía el último respaldo escrito (ver [_cuenta]); null = todavía no se sabe.
  int? _cantidad;
  /// El último problema al escribir (null si anduvo bien).
  String? error;
  /// Cuándo se escribió por última vez.
  DateTime? ultimo;

  String get _sep => Platform.pathSeparator;
  File get archivo => File('$carpeta$_sep$nombreArchivoAuto');

  void iniciar() {
    if (_activo) return;
    _activo = true;
    registro.addListener(_cambio);
    gastos.addListener(_cambio);
    editor.addListener(_cambio);
    agenda?.addListener(_cambio);
    // (al abrir: si no hay respaldo automático todavía o quedó viejo, se arma uno)
    _cambio();
  }

  void dispose() {
    if (!_activo) return;
    _activo = false;
    _t?.cancel();
    registro.removeListener(_cambio);
    gastos.removeListener(_cambio);
    editor.removeListener(_cambio);
    agenda?.removeListener(_cambio);
  }

  void _cambio() {
    _t?.cancel();
    _t = Timer(demora, guardarYa);
  }

  /// Lo que se compara para saber si cambió el contenido (sin las horas de guardado).
  static Object? _sinHoras(Object? v) {
    if (v is Map) return {for (final e in v.entries) if (e.key != 'savedAt') '${e.key}': _sinHoras(e.value)};
    if (v is List) return [for (final x in v) _sinHoras(x)];
    return v;
  }

  /// Escribe ya (si cambió algo). Devuelve true si escribió.
  bool guardarYa() {
    _t?.cancel();
    try {
      final partes = {
        'trabajo': jsonDecode(registro.respaldoTexto()),
        'gastos': jsonDecode(gastos.respaldoTexto()),
        'presupuestos': jsonDecode(editor.respaldoTexto()),
        if (agenda != null) 'calendario': jsonDecode(agenda!.respaldoTexto()),
      };
      final huella = sha256.convert(utf8.encode(jsonEncode(_sinHoras(partes)))).toString();
      if (huella == _huella && archivo.existsSync()) return false;
      final ahora = DateTime.now();
      // red de seguridad: ¿desapareció más de la mitad? → copia aparte de lo que había
      final n = _cuenta(partes);
      _cantidad ??= _cuentaDelArchivo();
      if (_cantidad != null && _cantidad! >= 10 && n * 2 < _cantidad! && archivo.existsSync()) {
        String dos(int x) => x.toString().padLeft(2, '0');
        final nombre = 'Serie JB - Antes de un cambio grande ${ahora.year}-${dos(ahora.month)}-${dos(ahora.day)} ${dos(ahora.hour)}-${dos(ahora.minute)}.json';
        archivo.copySync('$carpeta$_sep$nombre');
      }
      final texto = const JsonEncoder.withIndent(' ').convert({
        'type': tipoRespaldoSerie,
        'app': 'Serie JB (Trabajo) - Javier Boccanera',
        'savedAt': ahora.millisecondsSinceEpoch,
        'automatico': true,
        ...partes,
      });
      final dir = Directory(carpeta)..createSync(recursive: true);
      _escribirSeguro(archivo, texto);
      final dia = '${ahora.year}-${ahora.month.toString().padLeft(2, '0')}-${ahora.day.toString().padLeft(2, '0')}';
      _escribirSeguro(File('${dir.path}${_sep}Serie JB - $dia.json'), texto);
      _podar(dir);
      final leeme = File('${dir.path}${_sep}LEEME.txt');
      if (!leeme.existsSync()) leeme.writeAsStringSync(_leeme, flush: true);
      _huella = huella;
      _cantidad = n;
      ultimo = ahora;
      error = null;
      return true;
    } catch (e) {
      error = '$e';
      return false;
    }
  }

  /// Cuántas cosas hay en las partes: la suma de todas las listas de primer nivel de cada sección
  /// (jornadas, contactos, lugares, movimientos, presupuestos…).
  static int _cuenta(Map<String, Object?> partes) {
    var n = 0;
    for (final v in partes.values) {
      if (v is Map) {
        for (final x in v.values) {
          if (x is List) n += x.length;
          if (x is Map) n += x.length;
        }
      }
    }
    return n;
  }

  /// [_cuenta] del respaldo automático que ya está en la carpeta (de la vez anterior).
  int? _cuentaDelArchivo() {
    try {
      if (!archivo.existsSync()) return null;
      final d = jsonDecode(archivo.readAsStringSync());
      if (d is! Map) return null;
      return _cuenta({'trabajo': d['trabajo'], 'gastos': d['gastos'], 'presupuestos': d['presupuestos'], 'calendario': d['calendario']});
    } catch (_) {
      return null;
    }
  }

  void _escribirSeguro(File f, String texto) {
    // (renombrar reemplaza al anterior de una: nunca queda un rato sin archivo)
    final tmp = File('${f.path}.tmp');
    tmp.writeAsStringSync(texto, flush: true);
    tmp.renameSync(f.path);
  }

  /// Deja los últimos [diasAGuardar] archivos por día.
  void _podar(Directory dir) {
    final dias = dir.listSync().whereType<File>().where((f) => RegExp(r'Serie JB - \d{4}-\d{2}-\d{2}\.json$').hasMatch(f.path)).toList()..sort((a, b) => a.path.compareTo(b.path));
    for (var i = 0; i < dias.length - diasAGuardar; i++) {
      try {
        dias[i].deleteSync();
      } catch (_) {}
    }
  }

  /// Abre la carpeta en el Explorador (PC).
  Future<void> abrirCarpeta() async {
    try {
      Directory(carpeta).createSync(recursive: true);
      if (Platform.isWindows) await Process.run('explorer', [carpeta]);
    } catch (_) {}
  }
}

@visibleForTesting
String get leemeRespaldoAuto => _leeme;

const _leeme = '''RESPALDO AUTOMÁTICO DE SERIE JB (Trabajo)
==========================================

Esta carpeta la llena Serie JB sola, cada vez que cambiás algo (en cualquiera de las
secciones: Registro de Trabajo, Registro de Gastos y Presupuestos).

  · «Serie JB - Respaldo automático.json»  →  SIEMPRE lo último.
  · «Serie JB - AAAA-MM-DD.json»            →  cómo quedó cada día (los últimos 30 días).

Cada archivo tiene TODO (todas las secciones). Podés copiarlo a un pendrive o a la nube por las
dudas. Para usarlo: Serie JB → pantalla general → Respaldo → Importar respaldo, y elegí el
archivo.

No hace falta tocar nada acá: la app la mantiene sola.
''';
