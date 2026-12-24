// PRUEBAS DE LOS VÍNCULOS ENTRE SECCIONES (lib/serie/vinculos.dart): el bloque «Relacionado» que
// lleva del ingreso de Gastos a su jornada, de la jornada a su presupuesto y al hecho del
// Calendario, y al revés; que los vínculos se guarden al editar y viajen en la sincronización y en
// los respaldos .json. Datos INVENTADOS.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/calendario/datos/agenda.dart' as ca;
import 'package:serie_jb/calendario/datos/modelo.dart' as cm;
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/serie/avisos_serie.dart';
import 'package:serie_jb/serie/calendario_serie.dart';
import 'package:serie_jb/serie/marco.dart' show PrefsSerie;
import 'package:serie_jb/serie/respaldo_serie.dart';
import 'package:serie_jb/serie/secciones.dart';
import 'package:serie_jb/serie/vinculos.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';
import 'package:serie_jb/trabajo/datos/respaldo.dart' show parsearRespaldo;
import 'package:serie_jb/trabajo/datos/sincro.dart' as st;

import '../calendario/ayuda.dart' show agendaInventada;
import 'ayuda_serie.dart';

/// Las cuatro secciones unidas: la jornada job_inv_3 tiene su presupuesto, su ingreso en Gastos
/// y su hecho del Calendario.
({Registro r, Gastos g, Editor e, ca.Agenda a, String pid, String mid, String hid}) unidas() {
  final r = registroInventado(), g = gastosInventados(), e = presupuestosInventados(), a = agendaInventada();
  final pid = e.lista.first.id;
  a.hechos.insert(0, cm.Hecho(titulo: 'Trabajo inventado', fecha: '2026-12-01', cobro: 61000));
  final hid = a.hechos.first.id;
  r.jornadas['job_inv_3']!['presupuesto'] = pid;
  r.jornadas['job_inv_3']!['hecho'] = hid;
  final mid = g.guardarMovimiento({'k': 'i', 'd': '${r.jornadas['job_inv_3']!['date']}', 'a': 61000, 't': 'Cobro por trabajo propio', 'c': '${g.srcs.first['id']}', 'jr': 'job_inv_3'});
  return (r: r, g: g, e: e, a: a, pid: pid, mid: mid, hid: hid);
}

void main() {
  group('qué está relacionado con qué', () {
    test('cada punta muestra las otras (y nada si no hay vínculo)', () {
      final u = unidas();
      final v = VinculosSerie(registro: u.r, gastos: u.g, editor: u.e, agenda: u.a, ir: (_) {});
      expect(v.deJornada('job_inv_3').map((x) => x.tipo), [TipoVinculo.presupuesto, TipoVinculo.movimiento, TipoVinculo.hecho]);
      expect(v.deMovimiento(u.mid).map((x) => (x.tipo, x.id)), [(TipoVinculo.jornada, 'job_inv_3'), (TipoVinculo.presupuesto, u.pid)]);
      expect(v.dePresupuesto(u.pid).map((x) => (x.tipo, x.id)), [(TipoVinculo.jornada, 'job_inv_3'), (TipoVinculo.movimiento, u.mid)]);
      expect(v.deHecho(u.hid).map((x) => x.id), ['job_inv_3']);
      // la jornada sin vínculos, y un movimiento cualquiera: nada
      expect(v.deJornada('job_inv_1'), isEmpty);
      expect(v.deMovimiento('${u.g.entries.first['id']}'), isEmpty);
      // el texto: «Jornada del dd/mm/aaaa» con el entorno, el lugar y lo cobrado
      final j = v.deMovimiento(u.mid).first;
      expect(j.titulo, startsWith('Jornada del '));
      expect(j.detalle, contains('Trabajos Propios'));
    });

    test('si se borra la otra punta, el vínculo desaparece (sin errores)', () {
      final u = unidas();
      final v = VinculosSerie(registro: u.r, gastos: u.g, editor: u.e, agenda: u.a, ir: (_) {});
      u.r.borrarJornada('job_inv_3');
      expect(v.deMovimiento(u.mid), isEmpty);
      expect(v.dePresupuesto(u.pid).where((x) => x.tipo == TipoVinculo.jornada), isEmpty);
      expect(v.deHecho(u.hid), isEmpty);
    });

    test('lo arma la app al unirlas: presupuesto aceptado → jornada, Lo hice del Calendario → jornada', () {
      final u = unidas();
      final av = AvisosSerie(registro: u.r, gastos: u.g, editor: u.e, prefs: PrefsSerie(Directory.systemTemp.createTempSync('vinc_').path));
      final x = u.e.lista.last;
      expect(av.jornadaDesdePresupuesto(x)['presupuesto'], x.id);
      final ev = cm.Evento(id: 'ev1', tipo: cm.TipoEvento.trabajo, titulo: 'Inventado', fecha: '2026-12-10');
      expect(jornadaDesdeEvento(ev, cobro: 1, cobrado: true, entorno: 'Trabajos Propios', hecho: 'h123')['hecho'], 'h123');
      // con el vínculo, el presupuesto ya «tiene jornada» y la jornada «tiene presupuesto» (sin adivinar)
      final otro = u.e.lista.last;
      u.r.jornadas['job_inv_1']!['presupuesto'] = otro.id;
      expect(av.tieneJornada(otro), isTrue);
      expect(av.presupuestoDe(u.r.jornadas['job_inv_1']!)?.id, otro.id);
    });
  });

  group('los vínculos se guardan y viajan', () {
    test('respaldo de Trabajo: quedan; un valor que no es un id se saca', () {
      final u = unidas();
      final d = jsonDecode(u.r.respaldoTexto()) as Map<String, dynamic>;
      final r2 = Registro()..cargar(d);
      expect(r2.jornadas['job_inv_3']!['presupuesto'], u.pid);
      expect(r2.jornadas['job_inv_3']!['hecho'], u.hid);
      final malo = jsonDecode(u.r.respaldoTexto()) as Map<String, dynamic>;
      ((malo['jobs'] as List).firstWhere((j) => j['id'] == 'job_inv_3') as Map)['presupuesto'] = '<script>';
      // (al IMPORTAR un .json se revisa —parsearRespaldo—; el archivo propio se lee tal cual)
      final leido = parsearRespaldo(malo).jobs.firstWhere((j) => j['id'] == 'job_inv_3');
      expect(leido.containsKey('presupuesto'), isFalse);
      expect(leido['hecho'], u.hid);
    });

    test('sincronización de Trabajo: la jornada llega con sus vínculos', () {
      final u = unidas();
      final otro = registroInventado();
      final res = st.fusionar(u.r.estadoSincro(), otro.estadoSincro());
      otro.aplicarEstadoSincro(res.estado);
      expect(otro.jornadas['job_inv_3']!['presupuesto'], u.pid);
      expect(otro.jornadas['job_inv_3']!['hecho'], u.hid);
    });

    testWidgets('respaldo único de Serie JB: exportar e importar conserva los vínculos de las cuatro', (t) async {
      final u = unidas();
      RespaldoSerie rs(Registro r, Gastos g, Editor e, ca.Agenda a) => RespaldoSerie(registro: r, gastos: g, editor: e, agenda: a, prefs: PrefsSerie(Directory.systemTemp.createTempSync('vinc_').path), contextoDe: (_) async => null);
      final texto = rs(u.r, u.g, u.e, u.a).texto();
      final r = Registro(), g = Gastos(), e = Editor(), a = ca.Agenda()..cargar(null);
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold();
      })));
      final hecho = rs(r, g, e, a).importarTextos(ctx, [texto]);
      await t.pumpAndSettle();
      await t.tap(find.text('Entendido'));
      await t.pumpAndSettle();
      await hecho;
      final v = VinculosSerie(registro: r, gastos: g, editor: e, agenda: a, ir: (_) {});
      expect(v.deJornada('job_inv_3').map((x) => x.tipo), [TipoVinculo.presupuesto, TipoVinculo.movimiento, TipoVinculo.hecho]);
      expect(v.deMovimiento(u.mid).first.id, 'job_inv_3');
      await t.pump(const Duration(seconds: 2));
    });
  });

  group('en la app', () {
    setUpAll(cargarFuentes);
    tearDown(() => forzarCelular = null);

    Future<void> asentar(WidgetTester t) async {
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 250));
      }
    }

    // (capturas para revisar a ojo: solo en la revisión, con --update-goldens)
    Future<void> foto(WidgetTester t, String nombre) async {
      if (!autoUpdateGoldenFiles) return;
      for (var i = 0; i < 4; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
        await t.pump(const Duration(milliseconds: 150));
      }
      await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('../capturas/$nombre.png'));
    }

    testWidgets('del ingreso en Gastos a la jornada, de la jornada al presupuesto (y se guarda al editar)', (t) async {
      forzarCelular = false;
      t.view.physicalSize = const Size(1600, 950);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final u = unidas();
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio, registro: u.r, gastos: u.g, editor: u.e, agenda: u.a));
      await asentar(t);
      expect(vinculosSerie, isNotNull);
      // el ingreso, en Gastos: el bloque con su jornada y su presupuesto
      vinculosSerie!.ir(vinculosSerie!.dePresupuesto(u.pid).firstWhere((x) => x.tipo == TipoVinculo.movimiento));
      await asentar(t);
      expect(find.text('Detalle del ingreso'), findsOneWidget); // (la ficha para ver, con «Editar»)
      expect(find.text('RELACIONADO'), findsOneWidget);
      expect(find.textContaining('Jornada del '), findsOneWidget);
      await foto(t, 'V1-pc-ingreso-con-su-jornada');
      await t.tap(find.text('Ver en Trabajo'));
      await asentar(t);
      // la jornada, en Trabajo: su presupuesto, su ingreso y su hecho
      expect(find.text('Editar Jornada'), findsOneWidget);
      expect(find.text('Ver presupuesto'), findsOneWidget);
      expect(find.text('Ver en Gastos'), findsOneWidget);
      expect(find.text('Ver en Calendario'), findsOneWidget);
      await foto(t, 'V2-pc-jornada-relacionada');
      // al guardarla, los vínculos siguen
      await t.tap(find.text('Guardar Jornada'));
      await asentar(t);
      expect(u.r.jornadas['job_inv_3']!['presupuesto'], u.pid);
      expect(u.r.jornadas['job_inv_3']!['hecho'], u.hid);
      // y el presupuesto muestra su jornada
      vinculosSerie!.ir(vinculosSerie!.deJornada('job_inv_3').firstWhere((x) => x.tipo == TipoVinculo.presupuesto));
      await asentar(t);
      expect(find.text('RELACIONADO'), findsOneWidget);
      expect(find.text('Ver en Trabajo'), findsOneWidget);
      await foto(t, 'V3-pc-presupuesto-con-su-jornada');
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('en el celular: la jornada y el ingreso muestran lo relacionado', (t) async {
      forzarCelular = true;
      t.view.physicalSize = const Size(412 * 2, 915 * 2);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final u = unidas();
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio, registro: u.r, gastos: u.g, editor: u.e, agenda: u.a, modo: 'light'));
      await asentar(t);
      vinculosSerie!.ir(vinculosSerie!.deMovimiento(u.mid).first);
      await asentar(t);
      expect(find.text('Editar Jornada'), findsOneWidget);
      expect(find.text('RELACIONADO'), findsOneWidget);
      await foto(t, 'V4-celular-jornada-relacionada');
      vinculosSerie!.ir(vinculosSerie!.deJornada('job_inv_3').firstWhere((x) => x.tipo == TipoVinculo.movimiento));
      await asentar(t);
      expect(find.text('Detalle del ingreso'), findsOneWidget); // (la ficha para ver, con «Editar»)
      await foto(t, 'V5-celular-ingreso-con-su-jornada');
      await t.pump(const Duration(seconds: 8));
    });
  });
}
