// AYUDA PARA LAS PRUEBAS DE SERIE JB: las cuatro secciones con datos INVENTADOS (nada real).
//   · Trabajo: unas jornadas de este mes en los tres entornos, en calles inventadas.
//   · Gastos: el demo inventado de las pruebas de Gastos (test/gastos/datos/demo.json).
//   · Presupuestos: la base de ejemplo inventada de sus pruebas (test/presupuestos/ayuda.dart).
//   · Calendario: la agenda inventada de sus pruebas (test/calendario/ayuda.dart).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/calendario/datos/agenda.dart';
import 'package:serie_jb/calendario/datos/red.dart' as rc;
import 'package:serie_jb/gastos/datos/red.dart' as rg;
import 'package:serie_jb/presupuestos/datos/red.dart' as rp;
import 'package:serie_jb/trabajo/datos/red.dart' as rt;
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/serie/marco.dart';
import 'package:serie_jb/serie/secciones.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';

import '../calendario/ayuda.dart' show agendaInventada;
import '../presupuestos/ayuda.dart' show baseDeEjemplo;

Future<void> cargarFuentes() async {
  final inter = FontLoader('Inter');
  for (final w in [400, 500, 600, 700, 800]) {
    inter.addFont(rootBundle.load('assets/fuentes/Inter-$w.ttf'));
  }
  await inter.load();
  // (los íconos de Material, que usa el Calendario; sin esto en las capturas salen cuadraditos)
  final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await iconos.load();
}

String _dia(int d) {
  final h = DateTime.now();
  return '${h.year}-${h.month.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
}

Map<String, dynamic> _jornada(String id, String entorno, int dia, String desde, String hasta, String calle, num cobro, num gasto) => {
      'id': id,
      'profile': entorno,
      'date': _dia(dia),
      'startTime': desde,
      'endTime': hasta,
      'description': '',
      'income': cobro,
      'expense': gasto,
      'status': 'Finalizado',
      'noCharge': false,
      'createdAt': 1790000000000 + dia,
      'updatedAt': 1790000000000 + dia,
      'location': calle,
      'altura': '',
      'mapLink': '',
      'contact': '',
      'type': '',
      'destinations': [
        {'location': calle, 'altura': '', 'mapLink': '', 'contact': '', 'type': '', 'startTime': '', 'endTime': '', 'description': ''},
      ],
    };

Registro registroInventado([String modo = 'dark']) => Registro()
  ..cargar({
    'type': 'boccanera_backup_v2',
    'app': 'Agenda de Trabajo - Pruebas',
    'savedAt': 1790000000000,
    'themeMode': modo,
    'jobs': [
      _jornada('job_inv_1', 'Tío José', 2, '08:00', '16:30', 'Calle Falsa 123', 52000, 4000),
      _jornada('job_inv_2', 'Papá (Luis)', 3, '09:00', '13:00', 'Avenida Siempreviva 742', 28000, 0),
      _jornada('job_inv_3', 'Trabajos Propios', 4, '14:00', '18:00', 'Pasaje Imaginario 55', 61000, 9500),
      _jornada('job_inv_4', 'Tío José', 5, '07:45', '15:15', 'Diagonal Falsa 77', 47000, 3000),
    ],
  })
  ..irAlMesDeHoy();

Gastos gastosInventados([String modo = 'dark']) {
  final d = jsonDecode(File('test/gastos/datos/demo.json').readAsStringSync()) as Map<String, dynamic>;
  d['themeMode'] = modo;
  return Gastos()
    ..cargar(d)
    ..modoTema = modo;
}

Editor presupuestosInventados([String modo = 'dark']) => baseDeEjemplo(modo);

/// Serie JB armada como en main.dart, con datos inventados. La sincronización está (para ver su
/// tarjeta en la pantalla general) pero apagada y sin arrancar: no abre la red.
Widget serieInventada({required Seccion inicial, String modo = 'dark', Registro? registro, Gastos? gastos, Editor? editor, Agenda? agenda}) {
  final carpeta = Directory.systemTemp.createTempSync('serie_prefs_');
  final prefs = PrefsSerie(carpeta.path)..tema = modo;
  final r = registro ?? registroInventado(modo), g = gastos ?? gastosInventados(modo), e = editor ?? presupuestosInventados(modo);
  final a = agenda ?? agendaInventada(tema: modo);
  final pc = forzarCelular != true;
  return SerieApp(
    registro: r,
    gastos: g,
    editor: e,
    prefs: prefs,
    inicial: inicial,
    introGeneral: false,
    sincroTrabajo: rt.Sincronizador(r, esServidor: pc),
    sincroGastos: rg.Sincronizador(g, esServidor: pc),
    sincroPresupuestos: rp.Sincronizador(e, esServidor: pc),
    agenda: a,
    sincroCalendario: rc.Sincronizador(a, esServidor: pc),
    carpetaRespaldoAuto: Directory.systemTemp.createTempSync('serie_auto_').path,
  );
}
