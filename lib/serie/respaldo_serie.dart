// =====================================================================================
//  RESPALDO ÚNICO DE SERIE JB — UN solo .json con TODO (las cuatro secciones)
// =====================================================================================
//  Dos niveles (lo pidió Javier así):
//    · el menú ☰ de cada sección exporta e importa el .json DE ESA SECCIÓN, como en su app suelta;
//    · la pantalla general (botón «Respaldo») guarda UN archivo con absolutamente todo, e
//      «Importar» lo vuelve a cargar entero.
//
//  FORMATO («serie_jb_v1»): adentro van, tal cual, los respaldos de siempre de cada sección, así
//  cada parte se lee con el lector probado de su sección y se puede seguir abriendo con las apps
//  sueltas si hiciera falta (sacando esa parte):
//      { "type": "serie_jb_v1", "app": "...", "savedAt": ms,
//        "trabajo":      { respaldo de Registro de Trabajo  — "boccanera_backup_v2" },
//        "gastos":       { respaldo de Registro de Gastos   — "boccanera_gastos_v1" },
//        "presupuestos": { respaldo de Presupuestos         — "boccanera_presupuestos_v1" },
//        "calendario":   { respaldo de Calendario JB        — "calendario_jb_v1" } }
//  (el Calendario entró en dic 2026: un respaldo de antes no lo trae y esa sección queda igual)
//
//  NOMBRE: «Serie JB - Respaldo AAAA-MM.json» (sin día ni hora): dentro del mes se reemplaza el
//  mismo archivo; al cambiar de mes sale uno nuevo al lado.
//
//  DÓNDE: la app RECUERDA la carpeta del último respaldo:
//    · PC: el «Guardar como» de Windows abre en esa carpeta con el nombre del mes puesto →
//      «Guardar» → «Sí, reemplazar» (lo pregunta Windows) y listo.
//    · Celular: Android no deja pisar un archivo desde su «Guardar como» (le agrega « (1)»).
//      Entonces, si ya se guardó el de este mes, se ofrece «Reemplazar el de este mes» y se
//      escribe directo sobre ese archivo (permiso que Android guarda: ver MainActivity.kt, canal
//      «seriejb/respaldo»); el «Guardar como» abre en la misma carpeta que la vez anterior.
//  Antes de guardar se comprueba que el archivo se vuelve a leer entero (lo mismo que haría
//  «Importar»); en la PC además se relee lo que quedó en el disco.
//
//  IMPORTAR: el respaldo de Serie JB pregunta UNA vez (Sumar / Reemplazar todo) y carga las tres
//  secciones; antes, cada sección guarda una copia interna de lo que tenía. También se aceptan los
//  respaldos VIEJOS de cada app suelta (y los presupuestos sueltos): cada uno va a su sección,
//  con la ventana de importar de siempre de esa sección.
// =====================================================================================

import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calendario/datos/agenda.dart' as ca;
import '../gastos/datos/gastos.dart';
import '../gastos/datos/respaldo.dart' as rg;
import '../gastos/ui/acciones.dart' as ag;
import '../presupuestos/datos/editor.dart';
import '../presupuestos/ui/acciones.dart' as ap;
import '../trabajo/datos/registro.dart';
import '../trabajo/datos/respaldo.dart' as rt;
import '../trabajo/ui/acciones.dart' as at;
import 'marco.dart' show PrefsSerie;
import 'secciones.dart';

const tipoRespaldoSerie = 'serie_jb_v1';

/// Lo pone el marco de Serie JB al arrancar (lo usa el botón «Respaldo» de la pantalla general).
RespaldoSerie? respaldoSerie;

/// «Serie JB - Respaldo 2026-12.json»
String nombreRespaldoSerie([DateTime? d]) {
  final x = d ?? DateTime.now();
  return 'Serie JB - Respaldo ${x.year}-${x.month.toString().padLeft(2, '0')}.json';
}

/// Para las pruebas: el «Guardar como» de Windows y el selector de archivos.
Future<FileSaveLocation?> Function({String? suggestedName, String? initialDirectory, List<XTypeGroup> acceptedTypeGroups, String? confirmButtonText}) pedirDondeGuardarSerie = getSaveLocation;
Future<List<XFile>> Function({List<XTypeGroup> acceptedTypeGroups, String? confirmButtonText, String? initialDirectory}) elegirArchivosSerie = openFiles;

const _canal = MethodChannel('seriejb/respaldo');

/// Lo que trae un respaldo de Serie JB, ya leído con el lector de cada sección.
class PartesSerie {
  rt.Respaldo? trabajo;
  rg.Respaldo? gastos;
  Base? presupuestos;
  /// El respaldo del Calendario, tal cual (lo lee Agenda.importar, el lector de esa sección).
  Map<String, dynamic>? calendario;
  int savedAt = 0;
  /// Las partes que el archivo TRAÍA pero no se pudieron leer (archivo dañado o editado a mano):
  /// esas secciones quedan como estaban y se avisa.
  final fallidas = <String>[];

  bool get vacio => trabajo == null && gastos == null && presupuestos == null && calendario == null;

  /// «165 jornadas · 265 movimientos · 14 presupuestos»
  String resumen() => [
        if (trabajo != null) _n(trabajo!.jobs.length, 'jornada', 'jornadas'),
        if (gastos != null) _n(gastos!.entries.length, 'movimiento', 'movimientos'),
        if (presupuestos != null) _n(presupuestos!.lista.length, 'presupuesto', 'presupuestos'),
        if (calendario != null) _n(calendario!['eventos'] is List ? (calendario!['eventos'] as List).length : 0, 'cosa en el calendario', 'cosas en el calendario'),
      ].join(' · ');
}

String _n(int x, String uno, String varios) => '$x ${x == 1 ? uno : varios}';

/// Lee un respaldo de Serie JB (null si el archivo no es uno). Una parte que no se puede leer
/// queda en null (no hace fallar a las otras).
PartesSerie? leerRespaldoSerie(Object? d) {
  if (d is! Map || d['type'] != tipoRespaldoSerie) return null;
  final p = PartesSerie()..savedAt = (d['savedAt'] is num) ? (d['savedAt'] as num).toInt() : 0;
  try {
    if (d['trabajo'] != null) p.trabajo = rt.parsearRespaldo(d['trabajo']);
  } catch (_) {}
  if (d['trabajo'] != null && p.trabajo == null) p.fallidas.add('Registro de Trabajo');
  try {
    if (d['gastos'] != null) p.gastos = rg.parsearRespaldo(d['gastos']).respaldo;
  } catch (_) {}
  if (d['gastos'] != null && p.gastos == null) p.fallidas.add('Registro de Gastos');
  p.presupuestos = leerBase(d['presupuestos']);
  if (d['presupuestos'] != null && p.presupuestos == null) p.fallidas.add('Presupuestos');
  final c = d['calendario'];
  if (c is Map && c['type'] == ca.tipoRespaldo) {
    p.calendario = Map<String, dynamic>.from(c);
  } else if (c != null) {
    p.fallidas.add('Calendario JB');
  }
  return p;
}

class RespaldoSerie {
  RespaldoSerie({required this.registro, required this.gastos, required this.editor, this.agenda, required this.prefs, required this.contextoDe});
  final Registro registro;
  final Gastos gastos;
  final Editor editor;
  /// El Calendario (null en pruebas viejas).
  final ca.Agenda? agenda;
  final PrefsSerie prefs;
  /// Lleva a una sección y devuelve el contexto de su navegador (para los respaldos viejos, que
  /// se importan con la ventana de siempre de esa sección).
  final Future<BuildContext?> Function(Seccion) contextoDe;

  /// El respaldo completo, como texto.
  String texto() {
    final d = <String, dynamic>{
      'type': tipoRespaldoSerie,
      'app': 'Serie JB (Trabajo) - Javier Boccanera',
      'savedAt': DateTime.now().millisecondsSinceEpoch,
      'trabajo': jsonDecode(registro.respaldoTexto()),
      'gastos': jsonDecode(gastos.respaldoTexto()),
      'presupuestos': jsonDecode(editor.respaldoTexto()),
      if (agenda != null) 'calendario': jsonDecode(agenda!.respaldoTexto()),
    };
    return const JsonEncoder.withIndent(' ').convert(d);
  }

  /// Lo que hay ahora en la app, contado igual que [PartesSerie.resumen].
  String resumenActual() => [
        _n(registro.jornadas.length, 'jornada', 'jornadas'),
        _n(gastos.entries.length, 'movimiento', 'movimientos'),
        _n(editor.lista.length, 'presupuesto', 'presupuestos'),
        if (agenda != null) _n(agenda!.eventos.length, 'cosa en el calendario', 'cosas en el calendario'),
      ].join(' · ');

  // ── Exportar ────────────────────────────────────────────────────────────────

  Future<void> exportar(BuildContext context, {void Function(String)? avisar}) async {
    await Future.wait([registro.guardarAhora(), gastos.guardarAhora(), editor.guardarAhora(), if (agenda != null) agenda!.guardarAhora()].map((f) => f.then((_) {}, onError: (_) {})));
    if (!context.mounted) return;
    final texto = this.texto();
    // comprobación: se vuelve a leer entero, como lo haría «Importar» (las tres partes)
    final leido = leerRespaldoSerie(jsonDecode(texto));
    final esperado = leido?.resumen() ?? '';
    // (el Calendario se comprueba a fondo: se vuelve a cargar en una agenda aparte y tiene que
    //  tener exactamente lo mismo —eventos, contactos, lugares, hechos, feriados—)
    final calendarioEntero = agenda == null || (leido?.calendario != null && (ca.Agenda()..cargar(leido!.calendario)).elementos().length == agenda!.elementos().length);
    if (leido == null || leido.trabajo == null || leido.gastos == null || leido.presupuestos == null || (agenda != null && leido.calendario == null) || !calendarioEntero) {
      await _dialogo(context, 'No se guardó el respaldo', 'Al comprobarlo, no se leía completo. Tus datos siguen guardados en la app. Probá de nuevo en un rato.');
      return;
    }
    final bytes = utf8.encode(texto);
    final nombre = nombreRespaldoSerie();
    void listo(String n) {
      final t = 'Respaldo guardado y comprobado: $n ($esperado)';
      if (avisar != null) {
        avisar(t);
      } else if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t)));
      }
    }

    if (Platform.isAndroid) {
      await _exportarAndroid(context, nombre, bytes, listo);
      return;
    }
    final guardada = prefs.carpetaRespaldo;
    final inicial = (guardada != null && Directory(guardada).existsSync()) ? guardada : ap.carpetaDescargas();
    final loc = await pedirDondeGuardarSerie(
      suggestedName: nombre,
      initialDirectory: inicial,
      acceptedTypeGroups: const [XTypeGroup(label: 'Respaldo de Serie JB (.json)', extensions: ['json'])],
      confirmButtonText: 'Guardar',
    );
    if (loc == null || !context.mounted) return;
    var ruta = loc.path;
    if (!ruta.toLowerCase().endsWith('.json')) ruta += '.json';
    try {
      File(ruta).writeAsBytesSync(bytes, flush: true);
    } catch (e) {
      if (context.mounted) await _dialogo(context, 'No se pudo guardar', 'Si ese archivo está abierto en otro programa, cerralo y probá de nuevo, o guardalo con otro nombre.\n\nDetalle: $e');
      return;
    }
    // releer lo que quedó en el disco (Drive, un pendrive lleno…)
    String? enDisco;
    try {
      enDisco = leerRespaldoSerie(jsonDecode(ag.decodificarTexto(File(ruta).readAsBytesSync())))?.resumen();
    } catch (_) {}
    final n = ruta.split(Platform.pathSeparator).last;
    if (enDisco != esperado) {
      if (context.mounted) await _dialogo(context, 'El respaldo quedó incompleto', 'Se guardó «$n», pero al volver a leerlo no está completo. Guardalo de nuevo (mejor en otra carpeta o en el disco de la PC).');
      return;
    }
    prefs.carpetaRespaldo = File(ruta).parent.path;
    listo(n);
  }

  Future<void> _exportarAndroid(BuildContext context, String nombre, List<int> bytes, void Function(String) listo) async {
    final mes = nombre.substring(nombre.length - 12, nombre.length - 5); // «2026-12»
    final ult = prefs.ultimoRespaldoAndroid;
    try {
      if (ult != null && ult['mes'] == mes && ult['uri'] is String) {
        final que = await _elegir(context, 'Respaldo de este mes', 'Ya guardaste el respaldo de este mes («${ult['nombre']}»). ¿Lo reemplazo por uno nuevo con todo lo de ahora?', [
          ('Cancelar', ''),
          ('Guardar en otro lado', 'otro'),
          ('Reemplazar', 'reemplazar'),
        ]);
        if (que == null || que.isEmpty || !context.mounted) return;
        if (que == 'reemplazar') {
          try {
            final n = await _canal.invokeMethod<String>('reemplazar', {'uri': ult['uri'], 'bytes': Uint8List.fromList(bytes)});
            if (n != null) {
              listo(n);
              return;
            }
          } catch (_) {
            // (lo borraron, o Android ya no deja escribirlo): se guarda de nuevo
          }
          if (!context.mounted) return;
        }
      }
      final r = await _canal.invokeMapMethod<String, Object?>('guardar', {'nombre': nombre, 'bytes': Uint8List.fromList(bytes), 'carpeta': ult?['uri']});
      if (r == null) return;
      prefs.ultimoRespaldoAndroid = {'uri': r['uri'], 'nombre': r['nombre'], 'mes': mes};
      listo('${r['nombre']}');
    } catch (e) {
      if (context.mounted) await _dialogo(context, 'No se pudo guardar el respaldo', 'Detalle: $e');
    }
  }

  // ── Importar ────────────────────────────────────────────────────────────────

  Future<void> importar(BuildContext context) async {
    final fs = await elegirArchivosSerie(
      acceptedTypeGroups: Platform.isAndroid
          ? const [XTypeGroup(label: 'Respaldo (.json)', mimeTypes: ['application/json', 'text/json', 'text/plain', 'application/octet-stream'], extensions: ['json'])]
          : const [XTypeGroup(label: 'Respaldo de Serie JB (.json)', extensions: ['json'])],
      confirmButtonText: 'Importar',
      initialDirectory: Platform.isAndroid ? null : _carpetaInicial(),
    );
    if (fs.isEmpty || !context.mounted) return;
    final textos = <String>[];
    var grandes = 0;
    for (final f in fs.take(ap.maxArchivosCarpeta)) {
      try {
        if (await f.length() > ap.maxRespaldoBytes) {
          grandes++;
          continue;
        }
        textos.add(ag.decodificarTexto(await f.readAsBytes()));
      } catch (_) {
        textos.add('');
      }
    }
    if (!context.mounted) return;
    if (textos.isEmpty) {
      await _dialogo(context, 'No se importó nada', grandes > 0 ? 'El archivo es demasiado grande para ser un respaldo.' : 'No se pudo leer el archivo.');
      return;
    }
    await importarTextos(context, textos);
  }

  String _carpetaInicial() {
    final g = prefs.carpetaRespaldo;
    return (g != null && Directory(g).existsSync()) ? g : ap.carpetaDescargas();
  }

  /// Importa el contenido de uno o varios archivos (separado para poder probarlo sin el selector).
  Future<void> importarTextos(BuildContext context, List<String> textos) async {
    // ¿hay un respaldo de Serie JB? → ese solo, con todo
    for (final t in textos) {
      Object? d;
      try {
        d = jsonDecode(t.replaceFirst('﻿', ''));
      } catch (_) {}
      final p = leerRespaldoSerie(d);
      if (p != null) {
        await importarSerie(context, p);
        return;
      }
    }
    // si no, los respaldos viejos de cada app suelta, cada uno a su sección
    final deTrabajo = <String>[], deGastos = <String>[], deCalendario = <String>[];
    final lectura = ap.Lectura();
    var invalidos = 0;
    for (final t in textos) {
      Object? d;
      try {
        d = jsonDecode(t.replaceFirst('﻿', ''));
      } catch (_) {}
      if (d is List || (d is Map && d['type'] == 'boccanera_backup_v2')) {
        deTrabajo.add(t);
      } else if (d is Map && d['type'] == rg.tipoRespaldo) {
        deGastos.add(t);
      } else if (d is Map && d['type'] == ca.tipoRespaldo && agenda != null) {
        // (un respaldo de Calendario JB: de la sección o de la app suelta)
        deCalendario.add(t);
      } else {
        final antes = lectura.respaldos.length + lectura.sueltos.length;
        ap.leerContenido(lectura, t);
        if (lectura.respaldos.length + lectura.sueltos.length == antes) {
          lectura.invalidos--;
          invalidos++;
        }
      }
    }
    if (deTrabajo.isEmpty && deGastos.isEmpty && deCalendario.isEmpty && lectura.respaldos.isEmpty && lectura.sueltos.isEmpty) {
      await _dialogo(context, 'No se importó nada', 'Ese archivo no es un respaldo de Serie JB (ni de Registro de Trabajo, Registro de Gastos, Presupuestos o Calendario JB).');
      return;
    }
    for (final t in deTrabajo) {
      final c = await contextoDe(Seccion.trabajo);
      if (c == null || !c.mounted) return;
      await at.importarTexto(c, registro, t);
    }
    for (final t in deGastos) {
      final c = await contextoDe(Seccion.gastos);
      if (c == null || !c.mounted) return;
      await ag.importarTexto(c, gastos, t);
    }
    for (final t in deCalendario) {
      final c = await contextoDe(Seccion.calendario);
      if (c == null || !c.mounted) return;
      try {
        final r = agenda!.importar(t);
        await agenda!.guardarAhora();
        if (c.mounted) await _dialogo(c, 'Importación exitosa', 'Calendario JB: $r.');
      } on FormatException catch (e) {
        if (c.mounted) await _dialogo(c, 'No se importó', e.message);
      }
    }
    if (lectura.respaldos.isNotEmpty || lectura.sueltos.isNotEmpty) {
      lectura.invalidos += invalidos;
      final c = await contextoDe(Seccion.presupuestos);
      if (c == null || !c.mounted) return;
      await ap.aplicarLectura(c, editor, lectura);
    }
  }

  /// Carga un respaldo de Serie JB en todas las secciones, preguntando una sola vez.
  Future<bool> importarSerie(BuildContext context, PartesSerie p) async {
    if (p.vacio) {
      await _dialogo(context, 'No se importó nada', 'El respaldo de Serie JB no tiene ninguna sección que se pueda leer.');
      return false;
    }
    final hay = registro.jornadas.isNotEmpty || gastos.entries.isNotEmpty || editor.lista.isNotEmpty || (agenda?.eventos.isNotEmpty ?? false);
    String modo = 'replace';
    if (hay) {
      final m = await _elegir(
        context,
        'Importar respaldo de Serie JB',
        'El respaldo tiene: ${p.resumen()}${p.savedAt > 0 ? '\n(guardado el ${_fecha(p.savedAt)})' : ''}.\nAhora tenés: ${resumenActual()}.\n\nSUMAR agrega lo que falte sin borrar nada; si algo está en los dos lados, queda lo más nuevo (en Gastos, lo tuyo).\nREEMPLAZAR TODO deja todas las secciones exactamente como el respaldo (antes, cada una guarda una copia interna de lo que tiene).',
        [('Cancelar', ''), ('Sumar a lo que tengo', 'merge'), ('Reemplazar todo', 'replace')],
      );
      if (m == null || m.isEmpty || !context.mounted) return false;
      modo = m;
    }
    final hecho = <String>[];
    // (NUNCA SE BORRA POR UN RESPALDO VACÍO: si una parte no trae nada de lo principal y acá sí
    // hay, esa sección SUMA en vez de reemplazar —un respaldo con una sección vacía o mal
    // armada no puede dejarte sin tus jornadas o presupuestos—. Gastos ya lo hacía.)
    // Registro de Trabajo
    final t = p.trabajo;
    if (t != null) {
      await registro.guardarAhora();
      try {
        registro.almacen?.copiaAntesDeImportar();
      } catch (_) {}
      final vacio = t.jobs.isEmpty && registro.jornadas.isNotEmpty;
      registro.aplicarRespaldo(t, (t.legacy || vacio) ? 'merge' : modo);
      await registro.guardarAhora();
      hecho.add('Registro de Trabajo: ${_n(t.jobs.length, 'jornada', 'jornadas')}');
    }
    // Registro de Gastos (un respaldo sin movimientos no borra los de ahora)
    final g = p.gastos;
    if (g != null && g.entries.isNotEmpty) {
      if (gastos.entries.isNotEmpty) {
        try {
          await gastos.guardarAhora();
          gastos.almacen?.copiaAntesDeImportar();
        } catch (_) {}
      }
      gastos.importar(g, modo);
      await gastos.guardarAhora();
      hecho.add('Registro de Gastos: ${_n(g.entries.length, 'movimiento', 'movimientos')}');
    }
    // Presupuestos (importarBase ya guarda una copia interna antes)
    final b = p.presupuestos;
    if (b != null) {
      editor.importarBase(b, reemplazar: modo == 'replace' && !(b.lista.isEmpty && editor.lista.isNotEmpty));
      await editor.guardarAhora();
      hecho.add('Presupuestos: ${_n(b.lista.length, 'presupuesto', 'presupuestos')}');
    }
    // Calendario JB (un respaldo sin nada en el calendario no borra lo de ahora)
    final k = p.calendario, a = agenda;
    if (k != null && a != null) {
      final vacio = !(k['eventos'] is List && (k['eventos'] as List).isNotEmpty) && a.eventos.isNotEmpty;
      try {
        a.importar(jsonEncode(k), reemplazar: modo == 'replace' && !vacio);
        await a.guardarAhora();
        hecho.add('Calendario JB: ${_n(k['eventos'] is List ? (k['eventos'] as List).length : 0, 'cosa', 'cosas')}');
      } on FormatException catch (_) {
        p.fallidas.add('Calendario JB');
      }
    }
    if (!context.mounted) return true;
    final aviso = p.fallidas.isEmpty ? '' : '\n\nOJO: en el archivo, ${p.fallidas.join(' y ')} no se pudo leer (está dañado). Esa parte quedó como estaba, sin tocar.';
    await _dialogo(context, 'Importación exitosa', '${modo == 'replace' ? 'Se restauró' : 'Se sumó'} el respaldo de Serie JB:\n\n${hecho.join('\n')}$aviso\n\nYa quedó guardado en la aplicación.');
    return true;
  }
}

String _fecha(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String dos(int x) => x.toString().padLeft(2, '0');
  return '${dos(d.day)}/${dos(d.month)}/${d.year} ${dos(d.hour)}:${dos(d.minute)}';
}

// ── Ventanas (simples, toman el tema de donde se abren: la pantalla general o una sección) ──

Future<void> _dialogo(BuildContext context, String titulo, String texto) => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(titulo),
        content: SingleChildScrollView(child: Text(texto)),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendido'))],
      ),
    );

Future<String?> _elegir(BuildContext context, String titulo, String texto, List<(String, String)> opciones) => showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(titulo),
        content: SingleChildScrollView(child: Text(texto)),
        actionsOverflowDirection: VerticalDirection.up,
        actions: [
          for (var i = 0; i < opciones.length; i++)
            i == opciones.length - 1
                ? FilledButton(onPressed: () => Navigator.pop(c, opciones[i].$2), child: Text(opciones[i].$1))
                : TextButton(onPressed: () => Navigator.pop(c, opciones[i].$2), child: Text(opciones[i].$1)),
        ],
      ),
    );
