// PRUEBAS DE LOS AVISOS ENTRE SECCIONES (lib/serie/avisos_serie.dart) Y DEL CARTEL AL GUARDAR UNA
// JORNADA. Todo con datos INVENTADOS.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/presupuesto.dart';
import 'package:serie_jb/serie/avisos_serie.dart';
import 'package:serie_jb/serie/marco.dart';
import 'package:serie_jb/serie/secciones.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';

import 'ayuda_serie.dart';

Map<String, dynamic> _j(String id, String perfil, String fecha, int cobro, {String calle = 'Calle Inventada', String altura = '', String contacto = '', String estado = 'Finalizado'}) => {
      'id': id,
      'profile': perfil,
      'date': fecha,
      'startTime': '08:00',
      'endTime': '12:30',
      'description': '',
      'income': cobro,
      'expense': 0,
      'status': estado,
      'noCharge': false,
      'createdAt': 1,
      'updatedAt': 1,
      'location': calle,
      'altura': altura,
      'contact': contacto,
      'paymentMethod': 'Transferencia',
    };

Map<String, dynamic> _m(String k, String d, int a, String c) => {'id': 'mov${d.replaceAll('-', '')}$a$c', 'k': k, 'd': d, 'a': a, 't': 'Inventado', 'c': c};

Gastos _gastos(List<Map<String, dynamic>> movs) => Gastos()
  ..cargar({
    'type': 'boccanera_gastos_v1',
    'cats': [
      {'id': 'c0', 'name': 'COMIDA', 'color': '#f97316'},
    ],
    'srcs': [
      {'id': 's0', 'name': 'JOSE', 'color': '#eab308'},
      {'id': 's1', 'name': 'LUIS (PAPA)', 'color': '#10b981'},
      {'id': 's2', 'name': 'MIS TRABAJOS', 'color': '#3b82f6'},
    ],
    'entries': movs,
  });

PrefsSerie _prefs() => PrefsSerie(Directory.systemTemp.createTempSync('serie_avisos_').path);

void main() {
  final hoy = DateTime(2026, 3, 20);

  ({AvisosSerie av, Registro r, Gastos g, Editor e}) armar() {
    final r = Registro()
      ..cargar({
        'type': 'boccanera_backup_v2',
        'jobs': [
          _j('jose1', 'Tío José', '2026-03-10', 50000),
          _j('jose2', 'Tío José', '2026-03-11', 50000),
          _j('jose3', 'Tío José', '2026-03-18', 50000),
          _j('prop1', 'Trabajos Propios', '2026-03-15', 30000, contacto: 'Cliente Inventado'),
          _j('prop2', 'Trabajos Propios', '2026-03-16', 20000, calle: 'Calle Inventada', altura: '100'),
          _j('papa1', 'Papá (Luis)', '2026-03-17', 40000),
          _j('vieja', 'Tío José', '2026-01-05', 90000),
          _j('pendiente', 'Tío José', '2026-03-19', 50000, estado: 'Pendiente'),
        ],
      });
    final g = _gastos([
      _m('g', '2026-01-01', 1000, 'c0'),
      _m('i', '2026-03-12', 100000, 's0'), // paga las dos jornadas de José juntas
      _m('i', '2026-03-15', 30000, 's2'),
      _m('i', '2026-03-17', 25000, 's1'), // Papá pagó una parte
    ]);
    final e = Editor();
    final x = Presupuesto.nuevo();
    x.client['address'] = 'Calle Inventada 100';
    x.job['date'] = '2026-03-01';
    e.lista.add(x);
    return (av: AvisosSerie(registro: r, gastos: g, editor: e, prefs: _prefs()), r: r, g: g, e: e);
  }

  test('cada entorno encuentra su fuente de ingreso por el nombre', () {
    final a = armar().av;
    expect(a.fuenteDe('Tío José'), 's0');
    expect(a.fuenteDe('Papá (Luis)'), 's1');
    expect(a.fuenteDe('Trabajos Propios'), 's2');
    expect(a.fuenteDe('Otro Jefe'), isNull);
    a.elegirFuente('Otro Jefe', 's1');
    expect(a.fuenteDe('Otro Jefe'), 's1');
  });

  test('cobros sin anotar: pagos juntos, pagos a medias, viejos y no finalizados', () {
    final a = armar().av;
    final faltan = a.faltantesEnGastos(hoy: hoy);
    expect(faltan.containsKey('jose1'), isFalse, reason: 'un pago de 100.000 cubre dos jornadas de 50.000');
    expect(faltan.containsKey('jose2'), isFalse);
    expect(faltan['jose3'], 50000);
    expect(faltan.containsKey('prop1'), isFalse, reason: 'mismo monto, mismo día');
    expect(faltan['prop2'], 20000);
    expect(faltan['papa1'], 15000, reason: 'le pagaron 25.000 de 40.000');
    final l = a.lista(hoy: hoy);
    final deGastos = l.where((x) => x.tipo == TipoAviso.gastos).map((x) => x.id).toList();
    expect(deGastos, ['jose3', 'papa1', 'prop2'], reason: 'los más nuevos primero; sin la vieja (más de $diasAviso días) ni la pendiente');
  });

  test('trabajo propio cobrado sin presupuesto (con uno por dirección no avisa)', () {
    final a = armar().av;
    final p = a.lista(hoy: hoy).where((x) => x.tipo == TipoAviso.presupuesto).map((x) => x.id).toList();
    expect(p, ['prop1'], reason: 'prop2 tiene presupuesto en «Calle Inventada 100»; los de los jefes no necesitan');
  });

  test('anotar en Gastos, esperar el cobro y descartar', () {
    final d = armar();
    final a = d.av;
    final jose = a.lista(hoy: hoy).firstWhere((x) => x.id == 'jose3');
    final antes = d.g.entries.length;
    a.anotarEnGastos(jose, fuente: a.fuenteDe(jose.perfil)!);
    expect(d.g.entries.length, antes + 1);
    final m = d.g.entries.last;
    expect(m['k'], 'i');
    expect(m['d'], '2026-03-18');
    expect(m['a'], 50000);
    expect(m['c'], 's0');
    expect(m['hr'], '12:30');
    expect('${m['t']}', contains('Calle Inventada'));
    expect(a.lista(hoy: hoy).any((x) => x.id == 'jose3' && x.tipo == TipoAviso.gastos), isFalse);

    final papa = a.lista(hoy: hoy).firstWhere((x) => x.id == 'papa1');
    a.esperarCobro(papa);
    expect(a.lista(hoy: hoy).any((x) => x.id == 'papa1'), isFalse);
    expect(a.esperandoCobro(hoy: hoy).single.id, 'papa1');

    final prop = a.lista(hoy: hoy).firstWhere((x) => x.id == 'prop2');
    a.descartar(prop);
    expect(a.lista(hoy: hoy).any((x) => x.id == 'prop2' && x.tipo == TipoAviso.gastos), isFalse);
    // queda guardado
    final otra = AvisosSerie(registro: d.r, gastos: d.g, editor: d.e, prefs: a.prefs);
    expect(otra.esperando, contains('g:papa1'));
    expect(otra.descartados, contains('g:prop2'));
  });

  test('«Hacer el presupuesto» lo crea con el cliente, la dirección y la fecha', () {
    final d = armar();
    final av = d.av;
    final a = av.lista(hoy: hoy).firstWhere((x) => x.tipo == TipoAviso.presupuesto);
    final x = av.hacerPresupuesto(a);
    expect(x.client['name'], 'Cliente Inventado');
    expect(x.client['address'], 'Calle Inventada');
    expect(x.job['date'], '2026-03-15');
    expect(d.e.actual, same(x));
    expect(av.lista(hoy: hoy).any((y) => y.tipo == TipoAviso.presupuesto), isFalse);
  });

  group('en la app', () {
    setUpAll(cargarFuentes);
    tearDown(() => forzarCelular = null);

    Future<void> asentar(WidgetTester t) async {
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 250));
      }
    }

    testWidgets('al guardar una jornada cobrada pregunta si la anota en Gastos (y se puede deshacer)', (t) async {
      forzarCelular = false;
      t.view.physicalSize = const Size(1600, 950);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = registroInventado();
      final g = gastosInventados();
      await t.pumpWidget(serieInventada(inicial: Seccion.trabajo, registro: r, gastos: g));
      await asentar(t);
      expect(find.text('Cobro sin anotar en Gastos'), findsNothing, reason: 'lo que ya estaba no avisa al abrir');
      final h = DateTime.now();
      r.guardarJornada(_j('nueva', 'Trabajos Propios', isoDiaSerie(h), 33000));
      await asentar(t);
      expect(find.text('Cobro sin anotar en Gastos'), findsOneWidget);
      final antes = g.entries.length;
      await t.tap(find.text('Anotar en Gastos'));
      await asentar(t);
      expect(g.entries.length, antes + 1);
      expect(find.textContaining('Anotado en Gastos'), findsOneWidget);
      await t.tap(find.text('Deshacer'));
      await asentar(t);
      expect(g.entries.length, antes);
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('la pantalla general muestra «Para revisar» y la barra marca los avisos', (t) async {
      forzarCelular = false;
      t.view.physicalSize = const Size(1600, 950);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio));
      await asentar(t);
      expect(find.text('Para revisar'), findsOneWidget);
      expect(find.text('Cobro sin anotar en Gastos'), findsWidgets);
    });
  });
}
