// PRUEBAS DE LOS AVISOS ENTRE SECCIONES (lib/serie/avisos_serie.dart) Y DEL CARTEL AL GUARDAR UNA
// JORNADA. Todo con datos INVENTADOS.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/gastos/datos/sincro.dart' as sg;
import 'package:serie_jb/trabajo/datos/sincro.dart' as st;
import 'package:serie_jb/serie/detalle_aviso.dart';
import 'package:serie_jb/trabajo/datos/respaldo.dart' as rt;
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

Map<String, dynamic> jsonDecodeMapa(String t) => jsonDecode(t) as Map<String, dynamic>;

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

  test('anotar en Gastos con la fecha y la hora en que llegó el cobro (el vínculo sigue)', () {
    final d = armar();
    final a = d.av;
    final jose = a.lista(hoy: hoy).firstWhere((x) => x.id == 'jose3');
    final id = a.anotarEnGastos(jose, fuente: a.fuenteDe(jose.perfil)!, fecha: '2026-03-19', hora: '18:40');
    final m = d.g.entries.firstWhere((e) => e['id'] == id);
    expect(m['d'], '2026-03-19', reason: 'el día que llegó, no el de la jornada (2026-03-18)');
    expect(m['hr'], '18:40');
    expect(m['jr'], 'jose3');
    expect(a.lista(hoy: hoy).any((x) => x.id == 'jose3' && x.tipo == TipoAviso.gastos), isFalse, reason: 'cubre su jornada aunque la fecha sea otra');
    // si después se le cambia la fecha y la hora en Gastos, sigue unido a su jornada
    d.g.guardarMovimiento({...m, 'd': '2026-03-20', 'hr': '09:15'}, id: id);
    expect(a.lista(hoy: hoy).any((x) => x.id == 'jose3' && x.tipo == TipoAviso.gastos), isFalse);
    // sin hora elegida: sin hora
    final papa = a.lista(hoy: hoy).firstWhere((x) => x.id == 'papa1');
    final id2 = a.anotarEnGastos(papa, fuente: a.fuenteDe(papa.perfil)!, fecha: '2026-03-19', hora: '');
    expect(d.g.entries.firstWhere((e) => e['id'] == id2).containsKey('hr'), isFalse);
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

  // ── Presupuesto aceptado → Trabajo → Gastos (la cadena de un trabajo propio) ──
  Presupuesto aceptado(Editor e, {String fecha = '2026-03-18', String estado = 'aceptado'}) {
    final x = Presupuesto.nuevo();
    x.client['name'] = 'Rodolfo Prueba';
    x.client['address'] = 'Av. Inventada 742';
    x.client['mapLink'] = 'https://maps.example/inventado';
    x.job['title'] = 'Trabajo de luces';
    x.job['date'] = fecha;
    x.items
      ..clear()
      ..add(Item(desc: 'Luces inventadas', qty: '2', price: '150.000'));
    x.estado = estado;
    e.lista.add(x);
    return x;
  }

  test('presupuesto aceptado sin jornada: avisa y arma la jornada con todo puesto', () {
    final d = armar();
    final x = aceptado(d.e);
    final l = d.av.lista(hoy: hoy).where((a) => a.tipo == TipoAviso.trabajo).toList();
    expect(l.map((a) => a.id), [x.id]);
    final a = l.single;
    expect(a.clave, 't:${x.id}');
    expect(a.falta, 300000);
    expect(a.titulo, 'Trabajo de luces');
    final j = a.jornada;
    expect(j['profile'], 'Trabajos Propios', reason: 'el entorno propio');
    expect(j['date'], '2026-03-18');
    expect(j['status'], 'Finalizado');
    expect(j['income'], 300000);
    final dest = (j['destinations'] as List).single as Map;
    expect(dest['location'], 'Av. Inventada');
    expect(dest['altura'], '742');
    expect(dest['contact'], 'Rodolfo Prueba');
    expect(dest['mapLink'], 'https://maps.example/inventado');
    expect('${j['description']}', contains('Trabajo de luces'));
    expect('${j['origen']}', contains('Trabajo de luces'));
    // un borrador, o un aceptado sin importe, no avisan
    final b = aceptado(d.e, estado: 'borrador');
    final sinPlata = aceptado(d.e)..items.clear();
    final ids = d.av.lista(hoy: hoy).map((a) => a.id).toSet();
    expect(ids.contains(b.id), isFalse);
    expect(ids.contains(sinPlata.id), isFalse);
    // con fecha más adelante: la jornada queda «Pendiente»
    final futuro = aceptado(d.e, fecha: '2026-04-02');
    expect(d.av.jornadaDesdePresupuesto(futuro, hoy: hoy)['status'], 'Pendiente');
  });

  test('al guardar la jornada se va el aviso, y el ingreso en Gastos lleva el título del presupuesto', () {
    final d = armar();
    final x = aceptado(d.e);
    final a = d.av.lista(hoy: hoy).firstWhere((a) => a.tipo == TipoAviso.trabajo);
    // lo que guardaría el formulario (con la hora puesta a mano)
    d.r.guardarJornada({
      ..._j('luces', 'Trabajos Propios', '2026-03-18', 300000, calle: 'Av. Inventada', altura: '742', contacto: 'Rodolfo Prueba'),
      'destinations': a.jornada['destinations'],
    });
    final l = d.av.lista(hoy: hoy);
    expect(l.any((y) => y.tipo == TipoAviso.trabajo), isFalse, reason: 'ya tiene su jornada');
    expect(l.any((y) => y.tipo == TipoAviso.presupuesto && y.id == 'luces'), isFalse, reason: 'y la jornada tiene su presupuesto');
    final g = l.firstWhere((y) => y.tipo == TipoAviso.gastos && y.id == 'luces');
    expect(d.av.fuenteDe(g.perfil), 's2', reason: 'trabajos propios → MIS TRABAJOS');
    final id = d.av.anotarEnGastos(g, fuente: 's2');
    final m = d.g.entries.firstWhere((e) => e['id'] == id);
    expect(m['k'], 'i');
    expect(m['a'], 300000);
    expect(m['d'], '2026-03-18');
    expect(m['c'], 's2');
    expect('${m['t']}', startsWith('Cobro por trabajo propio: Trabajo de luces'));
    expect('${m['t']}', contains('Av. Inventada 742'));
    expect(x.estado, 'aceptado', reason: 'los avisos no cambian el presupuesto');
  });

  test('«Ya está» en un presupuesto aceptado no vuelve a avisar', () {
    final d = armar();
    aceptado(d.e);
    final a = d.av.lista(hoy: hoy).firstWhere((a) => a.tipo == TipoAviso.trabajo);
    d.av.descartar(a);
    expect(d.av.lista(hoy: hoy).any((y) => y.tipo == TipoAviso.trabajo), isFalse);
  });

  // ── dic 2026: lo contestado viaja con la sincronización; lo importado no avisa ──

  test('lo que contestás en un aparato deja de avisar en el otro (viaja con Gastos)', () {
    final pc = armar(), cel = armar();
    // los dos tienen los mismos datos (como después de sincronizar)
    final jose = cel.av.lista(hoy: hoy).firstWhere((x) => x.id == 'jose3');
    final papa = cel.av.lista(hoy: hoy).firstWhere((x) => x.id == 'papa1');
    final prop = cel.av.lista(hoy: hoy).firstWhere((x) => x.id == 'prop1' && x.tipo == TipoAviso.presupuesto);
    cel.av.descartar(jose);
    cel.av.esperarCobro(papa);
    cel.av.descartar(prop);
    cel.av.elegirFuente('Otro Jefe', 's1');
    expect(pc.av.lista(hoy: hoy).any((x) => x.id == 'jose3'), isTrue, reason: 'todavía no sincronizaron');
    // la sincronización de Gastos (el mismo juntador que usa la app)
    final r = sg.fusionar(cel.g.estadoSincro(), pc.g.estadoSincro());
    pc.g.aplicarEstadoSincro(r.estado);
    cel.g.aplicarEstadoSincro(r.estado);
    final l = pc.av.lista(hoy: hoy);
    expect(l.any((x) => x.id == 'jose3' && x.tipo == TipoAviso.gastos), isFalse, reason: '«Ya está» del celular');
    expect(l.any((x) => x.id == 'papa1'), isFalse, reason: '«Todavía no me pagaron» del celular');
    expect(pc.av.esperandoCobro(hoy: hoy).map((x) => x.id), ['papa1']);
    expect(l.any((x) => x.id == 'prop1' && x.tipo == TipoAviso.presupuesto), isFalse);
    expect(pc.av.fuenteDe('Otro Jefe'), 's1', reason: 'la fuente elegida también viaja');
    // y lo guardado en el archivo de Gastos lo conserva
    final de = Gastos()..cargar(pc.g.snapshot());
    expect(de.serie.keys, containsAll(['d:g:jose3', 'w:g:papa1', 'd:p:prop1', 'f:Otro Jefe']));
  });

  test('el cobro anotado desde el aviso cuenta en el otro aparato aunque la fuente se llame distinto', () {
    final cel = armar(), pc = armar();
    final jose = cel.av.lista(hoy: hoy).firstWhere((x) => x.id == 'jose3');
    // en el celular lo anotó en OTRA fuente (la PC, por el nombre, buscaría en «JOSE»)
    cel.av.anotarEnGastos(jose, fuente: 's2');
    expect(cel.g.entries.last['jr'], 'jose3', reason: 'el ingreso recuerda su jornada');
    final r = sg.fusionar(cel.g.estadoSincro(), pc.g.estadoSincro());
    pc.g.aplicarEstadoSincro(r.estado);
    expect(pc.av.lista(hoy: hoy).any((x) => x.id == 'jose3' && x.tipo == TipoAviso.gastos), isFalse);
    expect(pc.av.faltantesEnGastos(hoy: hoy).containsKey('jose3'), isFalse);
    // el ingreso ligado no «paga» otras jornadas
    expect(pc.av.faltantesEnGastos(hoy: hoy)['papa1'], 15000);
  });

  test('cuando llega del otro aparato el ingreso anotado, los avisos AVISAN el cambio (el cartel y «Para revisar» lo sacan)', () {
    final cel = armar(), pc = armar();
    var avisados = 0;
    pc.av.addListener(() => avisados++);
    final jose = cel.av.lista(hoy: hoy).firstWhere((x) => x.id == 'jose3');
    cel.av.anotarEnGastos(jose, fuente: 's0');
    final r = sg.fusionar(cel.g.estadoSincro(), pc.g.estadoSincro());
    pc.g.aplicarEstadoSincro(r.estado);
    expect(avisados, greaterThan(0));
    expect(pc.av.lista(hoy: hoy).any((x) => x.clave == jose.clave), isFalse);
  });

  test('lo contestado en versiones anteriores (preferencias del aparato) se pasa a Gastos una vez', () {
    final d = armar();
    final prefs = _prefs()..avisos = {'descartados': ['g:jose3'], 'esperando': ['g:papa1'], 'fuentes': {'Otro Jefe': 's2'}};
    final av = AvisosSerie(registro: d.r, gastos: d.g, editor: d.e, prefs: prefs);
    expect(av.descartados, contains('g:jose3'));
    expect(av.esperando, contains('g:papa1'));
    expect(av.fuenteDe('Otro Jefe'), 's2');
    expect(prefs.avisos, isEmpty, reason: 'ya no se usa');
    expect(d.g.serie.containsKey('d:g:jose3'), isTrue);
  });

  test('importar un respaldo no llena «Para revisar»: solo avisa lo que anotás a mano después', () {
    final d = armar();
    final antes = d.av.lista(hoy: hoy).map((x) => x.clave).toSet();
    final h = DateTime.now();
    final dia = isoDiaSerie(h);
    // un respaldo de Trabajo con dos jornadas cobradas que en Gastos no están
    d.r.aplicarRespaldo(
        rt.parsearRespaldo({
          'type': 'boccanera_backup_v2',
          'jobs': [_j('imp1', 'Tío José', dia, 11000), _j('imp2', 'Trabajos Propios', dia, 22000)],
        }),
        'merge');
    final despues = d.av.lista().map((x) => x.id).toSet();
    expect(despues.contains('imp1'), isFalse, reason: 'vino en el respaldo');
    expect(despues.contains('imp2'), isFalse);
    expect(d.av.lista(hoy: hoy).map((x) => x.clave).toSet(), antes, reason: 'lo que ya estaba pendiente sigue igual');
    // una jornada nueva a mano sí avisa
    d.r.guardarJornada(_j('mano', 'Tío José', dia, 7000));
    expect(d.av.lista().any((x) => x.id == 'mano' && x.tipo == TipoAviso.gastos), isTrue);
    // y un presupuesto aceptado que llega importado tampoco
    final b = Editor();
    final x = aceptado(b, fecha: dia);
    final antesE = d.e.importaciones;
    d.e.importaciones++;
    d.e.sumar([x]);
    expect(d.e.importaciones, antesE + 1);
    expect(d.av.lista().any((a) => a.tipo == TipoAviso.trabajo && a.id == x.id), isFalse);
  });

  test('las respuestas viajan calladas: no cuentan como «borrar mucho» ni dan aviso', () {
    final pc = armar(), cel = armar();
    // muchas respuestas a la vez (como «Marcar todo como revisado»)
    final claves = [for (var i = 0; i < 30; i++) 'g:inventada$i'];
    cel.av.descartarVarios(claves);
    var r = sg.fusionar(cel.g.estadoSincro(), pc.g.estadoSincro());
    expect(r.enB.serie, 30);
    expect(r.enB.hayAlgo, isTrue, reason: 'se sincroniza');
    expect(r.enB.paraMostrar, isFalse, reason: 'pero no se anuncia');
    pc.g.aplicarEstadoSincro(r.estado);
    cel.g.aplicarEstadoSincro(r.estado);
    // deshacerlas: tampoco es «borrar mucho de golpe»
    cel.av.volverAAvisar(claves);
    r = sg.fusionar(cel.g.estadoSincro(), pc.g.estadoSincro());
    expect(r.enB.otrosBorrados + r.enB.movBorrados, 0);
    expect(r.enB.serie, 30);
  });

  test('«Marcar todo como revisado» y «Deshacer»', () {
    final d = armar();
    final n = d.av.lista(hoy: hoy).length;
    expect(n, greaterThan(1));
    final claves = d.av.descartarTodo(hoy: hoy);
    expect(d.av.lista(hoy: hoy), isEmpty);
    expect(claves, isNotEmpty);
    d.av.volverAAvisar(claves);
    expect(d.av.lista(hoy: hoy).length, n);
  });

  test('el detalle desplegado explica el aviso con todos los datos', () {
    final d = armar();
    final papa = d.av.lista(hoy: hoy).firstWhere((x) => x.id == 'papa1');
    final c = detalleDeAviso(papa, d.av);
    expect(c.queEs, contains('Falta anotar \$15.000'));
    final datos = {for (final x in c.datos) x.$1: x.$2};
    expect(datos['Fecha'], 'martes 17 de marzo de 2026');
    expect(datos['Horario'], '08:00 a 12:30');
    expect(datos['Entorno'], 'Papá (Luis)');
    expect(datos['Forma de pago'], 'Transferencia');
    expect(datos['Ya anotado en Gastos'], '\$25.000');
    expect(datos['Se anotaría en'], 'Gastos → LUIS (PAPA)');
    expect(c.botones.map((b) => b.$1), ['Anotar en Gastos', 'Todavía no me pagaron', 'Ya está']);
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
      // (que termine la intro de Trabajo: está encima de las ventanas de la sección)
      // (la intro avanza de a un cuadro —máximo 1/30 s por cuadro—: hay que dibujar ~5 s de cuadros)
      for (var i = 0; i < 170; i++) {
        await t.pump(const Duration(milliseconds: 33));
      }
      await asentar(t);
      expect(find.text('Cobro sin anotar en Gastos'), findsNothing, reason: 'lo que ya estaba no avisa al abrir');
      final h = DateTime.now();
      r.guardarJornada(_j('nueva', 'Trabajos Propios', isoDiaSerie(h), 33000));
      await asentar(t);
      expect(find.text('Cobro sin anotar en Gastos'), findsNothing, reason: 'el cartel espera un momento (por si llega el ingreso del otro aparato)');
      await t.pump(const Duration(seconds: 1));
      await asentar(t);
      expect(find.text('Cobro sin anotar en Gastos'), findsOneWidget);
      final antes = g.entries.length;
      await t.tap(find.text('Anotar en Gastos'));
      await asentar(t);
      // pregunta CUÁNDO llegó el cobro (dic 2026); «Ahora» = hoy, a esta hora
      expect(find.textContaining('¿Cuándo te llegó el cobro'), findsOneWidget);
      expect(g.entries.length, antes, reason: 'hasta elegir, no anota nada');
      await t.tap(find.text('Ahora').last);
      await asentar(t);
      expect(g.entries.length, antes + 1);
      expect(g.entries.last['d'], isoDiaSerie(DateTime.now()));
      expect('${g.entries.last['hr']}', matches(RegExp(r'^\d{2}:\d{2}$')));
      expect(find.textContaining('Anotado en Gastos'), findsOneWidget);
      await t.tap(find.text('Deshacer'));
      await asentar(t);
      expect(g.entries.length, antes);
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('si el ingreso se anota en el OTRO aparato, el cartel de acá se va solo', (t) async {
      forzarCelular = false;
      t.view.physicalSize = const Size(1600, 950);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = registroInventado();
      final g = gastosInventados();
      await t.pumpWidget(serieInventada(inicial: Seccion.trabajo, registro: r, gastos: g));
      await asentar(t);
      final h = DateTime.now();
      r.guardarJornada(_j('nueva2', 'Trabajos Propios', isoDiaSerie(h), 34000));
      await t.pump(const Duration(seconds: 3));
      await asentar(t);
      expect(find.text('Cobro sin anotar en Gastos'), findsOneWidget);
      // en el otro aparato (con los mismos datos) se anota el ingreso, y llega por la sincronización
      final otroR = Registro()..cargar(jsonDecodeMapa(r.respaldoTexto()));
      final otroG = Gastos()..cargar(g.snapshot());
      final otro = AvisosSerie(registro: otroR, gastos: otroG, editor: Editor(), prefs: _prefs());
      final a = otro.lista().firstWhere((x) => x.id == 'nueva2' && x.tipo == TipoAviso.gastos);
      otro.anotarEnGastos(a, fuente: '${otroG.srcs.first['id']}');
      final res = sg.fusionar(otroG.estadoSincro(), g.estadoSincro());
      g.aplicarEstadoSincro(res.estado);
      await asentar(t);
      expect(find.text('Cobro sin anotar en Gastos'), findsNothing, reason: 'ya se anotó en el otro aparato');
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('una jornada que LLEGA del otro aparato no muestra el cartel acá (queda en «Para revisar»)', (t) async {
      forzarCelular = false;
      t.view.physicalSize = const Size(1600, 950);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = registroInventado();
      final g = gastosInventados();
      await t.pumpWidget(serieInventada(inicial: Seccion.trabajo, registro: r, gastos: g));
      await asentar(t);
      // el otro aparato guarda una jornada cobrada; llega por la sincronización de Trabajo
      final otroR = Registro()..cargar(jsonDecodeMapa(r.respaldoTexto()));
      otroR.guardarJornada(_j('delotro', 'Trabajos Propios', isoDiaSerie(DateTime.now()), 35000));
      final res = st.fusionar(otroR.estadoSincro(), r.estadoSincro());
      r.aplicarEstadoSincro(res.estado);
      await t.pump(const Duration(seconds: 3));
      await asentar(t);
      expect(r.jornadas.containsKey('delotro'), isTrue);
      expect(find.text('Cobro sin anotar en Gastos'), findsNothing, reason: 'se pregunta en el aparato que la anotó');
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('al marcar un presupuesto «Aceptado» ofrece anotarlo en Trabajo y abre la jornada llena', (t) async {
      forzarCelular = false;
      t.view.physicalSize = const Size(1600, 950);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final e = presupuestosInventados();
      final r = registroInventado();
      await t.pumpWidget(serieInventada(inicial: Seccion.presupuestos, editor: e, registro: r));
      await asentar(t);
      final x = Presupuesto.nuevo();
      x.client['name'] = 'Cliente Prueba';
      x.client['address'] = 'Calle Nunca Usada 9876';
      x.job['title'] = 'Trabajo de luces';
      x.job['date'] = isoDiaSerie(DateTime.now());
      x.items
        ..clear()
        ..add(Item(desc: 'Luces', price: '300.000'));
      e.lista.add(x);
      e.cambiarEstado(x, 'enviado');
      await asentar(t);
      expect(find.text('Presupuesto aceptado sin jornada'), findsNothing, reason: 'uno enviado (sin aceptar) no avisa');
      e.cambiarEstado(x, 'aceptado');
      await asentar(t);
      expect(find.text('Presupuesto aceptado sin jornada'), findsOneWidget);
      expect(marcasSerie.value[Seccion.trabajo], greaterThanOrEqualTo(1));
      await t.tap(find.text('Anotar en Trabajo'));
      await asentar(t);
      expect(serie!.actual, Seccion.trabajo);
      expect(find.textContaining('Completada con el presupuesto «Trabajo de luces»'), findsOneWidget);
      expect(find.text('Guardar Jornada'), findsWidgets);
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
