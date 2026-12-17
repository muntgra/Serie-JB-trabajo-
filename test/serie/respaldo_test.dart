// PRUEBAS DEL RESPALDO ÚNICO, LOS BOTONES ATRÁS / ADELANTE DEL MOUSE Y LAS PREFERENCIAS NUEVAS DE
// SERIE JB. Todo con datos INVENTADOS (nada real).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/serie/inicio_serie.dart';
import 'package:serie_jb/serie/marco.dart';
import 'package:serie_jb/serie/respaldo_serie.dart';
import 'package:serie_jb/serie/secciones.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';

import 'ayuda_serie.dart';

PrefsSerie _prefs() => PrefsSerie(Directory.systemTemp.createTempSync('serie_resp_').path);

RespaldoSerie _respaldo(Registro r, Gastos g, Editor e, [PrefsSerie? p]) =>
    RespaldoSerie(registro: r, gastos: g, editor: e, prefs: p ?? _prefs(), contextoDe: (_) async => null);

Future<void> _tam(WidgetTester t, Size s) async {
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> _asentar(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

/// Espera tiempo de verdad (los botones del mouse descartan una pulsación repetida en 350 ms).
Future<void> _pausa(WidgetTester t) => t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 420)));

void main() {
  setUpAll(cargarFuentes);
  tearDown(() {
    forzarCelular = null;
    pedirDondeGuardarSerie = getSaveLocation;
  });

  group('respaldo único', () {
    test('nombre con año y mes, sin día ni hora', () {
      expect(nombreRespaldoSerie(DateTime(2026, 3, 9, 17, 45)), 'Serie JB - Respaldo 2026-03.json');
      expect(nombreRespaldoSerie(DateTime(2027, 12, 31)), 'Serie JB - Respaldo 2027-12.json');
    });

    test('UN archivo con las tres secciones, que se vuelve a leer entero', () {
      final rs = _respaldo(registroInventado(), gastosInventados(), presupuestosInventados());
      final d = jsonDecode(rs.texto()) as Map<String, dynamic>;
      expect(d['type'], tipoRespaldoSerie);
      expect((d['trabajo'] as Map)['type'], 'boccanera_backup_v2');
      expect((d['gastos'] as Map)['type'], 'boccanera_gastos_v1');
      expect((d['presupuestos'] as Map)['type'], 'boccanera_presupuestos_v1');
      final p = leerRespaldoSerie(d)!;
      expect(p.trabajo!.jobs.length, 4);
      expect(p.gastos!.entries.length, gastosInventados().entries.length);
      expect(p.presupuestos!.lista.length, presupuestosInventados().lista.length);
      expect(p.resumen(), rs.resumenActual());
      // un archivo que no es de Serie JB no se toma como tal
      expect(leerRespaldoSerie({'type': 'boccanera_gastos_v1', 'entries': []}), isNull);
      expect(leerRespaldoSerie('cualquier cosa'), isNull);
    });

    test('una parte rota no hace fallar a las otras', () {
      final rs = _respaldo(registroInventado(), gastosInventados(), presupuestosInventados());
      final d = jsonDecode(rs.texto()) as Map<String, dynamic>;
      d['trabajo'] = 'roto';
      final p = leerRespaldoSerie(d)!;
      expect(p.trabajo, isNull);
      expect(p.gastos, isNotNull);
      expect(p.presupuestos, isNotNull);
      expect(p.fallidas, ['Registro de Trabajo'], reason: 'se avisa qué parte no se pudo leer');
    });

    testWidgets('importar en la app vacía: entran las tres secciones de una', (t) async {
      final origen = _respaldo(registroInventado(), gastosInventados(), presupuestosInventados());
      final texto = origen.texto();
      final r = Registro(), g = Gastos(), e = Editor();
      final rs = _respaldo(r, g, e);
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold();
      })));
      final hecho = rs.importarTextos(ctx, [texto]);
      await t.pumpAndSettle();
      expect(find.text('Importación exitosa'), findsOneWidget);
      await t.tap(find.text('Entendido'));
      await t.pumpAndSettle();
      await hecho;
      expect(r.jornadas.length, 4);
      expect(g.entries.length, gastosInventados().entries.length);
      expect(e.lista.length, presupuestosInventados().lista.length);
      // (los guardados programados de los editores inventados)
      await t.pump(const Duration(seconds: 2));
    });

    testWidgets('importar con datos: pregunta UNA vez; «Reemplazar todo» deja las tres como el respaldo', (t) async {
      // el respaldo no tiene jornadas; la app sí (inventadas)
      final texto = _respaldo(Registro(), gastosInventados(), presupuestosInventados()).texto();
      final r = registroInventado();
      expect(r.jornadas.length, 4);
      final g = Gastos(), e = Editor();
      final rs = _respaldo(r, g, e);
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold();
      })));
      final hecho = rs.importarTextos(ctx, [texto]);
      await t.pumpAndSettle();
      expect(find.text('Importar respaldo de Serie JB'), findsOneWidget);
      await t.tap(find.text('Reemplazar todo'));
      await t.pumpAndSettle();
      await t.tap(find.text('Entendido'));
      await t.pumpAndSettle();
      await hecho;
      // (dic 2026) un respaldo SIN jornadas no te deja sin las tuyas: esa sección suma
      expect(r.jornadas.length, 4, reason: 'una parte vacía del respaldo nunca borra lo que hay');
      expect(g.entries, isNotEmpty);
      expect(e.lista, isNotEmpty);
    });

    testWidgets('exportar (PC): sugiere el nombre del mes, guarda, se acuerda de la carpeta', (t) async {
      final prefs = _prefs();
      final rs = _respaldo(registroInventado(), gastosInventados(), presupuestosInventados(), prefs);
      final carpeta = Directory.systemTemp.createTempSync('serie_destino_');
      final pedidos = <(String?, String?)>[];
      pedirDondeGuardarSerie = ({String? suggestedName, String? initialDirectory, List<XTypeGroup> acceptedTypeGroups = const [], String? confirmButtonText}) async {
        pedidos.add((suggestedName, initialDirectory));
        return FileSaveLocation('${carpeta.path}${Platform.pathSeparator}$suggestedName');
      };
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold();
      })));
      final avisos = <String>[];
      await t.runAsync(() => rs.exportar(ctx, avisar: avisos.add));
      expect(pedidos.single.$1, nombreRespaldoSerie());
      final f = File('${carpeta.path}${Platform.pathSeparator}${nombreRespaldoSerie()}');
      expect(f.existsSync(), isTrue);
      expect(leerRespaldoSerie(jsonDecode(f.readAsStringSync())), isNotNull);
      expect(prefs.carpetaRespaldo, carpeta.path);
      expect(avisos.single, contains('comprobado'));
      // la vez siguiente abre ahí, con el mismo nombre (Windows pregunta «reemplazar»)
      await t.runAsync(() => rs.exportar(ctx, avisar: avisos.add));
      expect(pedidos.last, (nombreRespaldoSerie(), carpeta.path));
    });

    testWidgets('el respaldo de todo está en la pantalla general (botón «Respaldo»); el de cada sección sigue siendo el suyo', (t) async {
      forzarCelular = false;
      await _tam(t, const Size(1600, 950));
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio));
      await _asentar(t);
      await t.tap(find.text('Respaldo'));
      await _asentar(t);
      expect(find.text('Exportar todo'), findsOneWidget);
      expect(find.text('Importar respaldo'), findsOneWidget);
      await t.tapAt(const Offset(5, 940));
      await _asentar(t);
      expect(respaldoSerie, isNotNull);
    });

    testWidgets('un respaldo VIEJO de una app suelta va a su sección', (t) async {
      forzarCelular = false;
      await _tam(t, const Size(1600, 950));
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio));
      await _asentar(t);
      final demo = File('test/gastos/datos/demo.json').readAsStringSync();
      unawaited(respaldoSerie!.importarTextos(t.element(find.byType(InicioSerie)), [demo]));
      await _asentar(t);
      expect(serie!.actual, Seccion.gastos);
    });
  });

  group('botones Atrás / Adelante del mouse', () {
    Future<void> boton(WidgetTester t, String cual) async {
      final msj = const StandardMethodCodec().encodeMethodCall(MethodCall('nav', cual));
      await t.binding.defaultBinaryMessenger.handlePlatformMessage('seriejb/nav', msj, (_) {});
      await _asentar(t);
      await _pausa(t);
    }

    testWidgets('vuelven por donde pasaste (y Adelante rehace)', (t) async {
      forzarCelular = false;
      await _tam(t, const Size(1600, 950));
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio));
      await _asentar(t);
      serie!.irA(Seccion.gastos);
      await _asentar(t);
      serie!.irA(Seccion.presupuestos);
      await _asentar(t);
      await boton(t, 'atras');
      expect(serie!.actual, Seccion.gastos);
      await boton(t, 'atras');
      expect(serie!.actual, Seccion.inicio);
      await boton(t, 'atras');
      expect(serie!.actual, Seccion.inicio, reason: 'en la general sin historial no hace nada');
      await boton(t, 'adelante');
      expect(serie!.actual, Seccion.gastos);
      await boton(t, 'adelante');
      expect(serie!.actual, Seccion.presupuestos);
    });

    testWidgets('el botón lateral del mouse (como botón) también, y sin historial lleva a la general', (t) async {
      forzarCelular = false;
      await _tam(t, const Size(1600, 950));
      await t.pumpWidget(serieInventada(inicial: Seccion.trabajo));
      await _asentar(t);
      expect(serie!.actual, Seccion.trabajo);
      final g = await t.createGesture(kind: PointerDeviceKind.mouse, buttons: kBackMouseButton);
      await g.down(const Offset(800, 500));
      await g.up();
      await _asentar(t);
      expect(serie!.actual, Seccion.inicio);
      await _pausa(t);
      final g2 = await t.createGesture(kind: PointerDeviceKind.mouse, buttons: kForwardMouseButton);
      await g2.down(const Offset(800, 500));
      await g2.up();
      await _asentar(t);
      expect(serie!.actual, Seccion.trabajo);
    });

    testWidgets('en Presupuestos, Atrás primero cierra el presupuesto abierto', (t) async {
      forzarCelular = false;
      await _tam(t, const Size(1600, 950));
      final ed = presupuestosInventados();
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio, editor: ed));
      await _asentar(t);
      serie!.irA(Seccion.presupuestos);
      await _asentar(t);
      ed.abrirPresupuesto(ed.lista.first);
      await _asentar(t);
      expect(ed.actual, isNotNull);
      await boton(t, 'atras');
      expect(ed.actual, isNull);
      expect(serie!.actual, Seccion.presupuestos);
      await boton(t, 'atras');
      expect(serie!.actual, Seccion.inicio);
    });
  });

  test('preferencias nuevas: aviso de la bandeja y carpeta del respaldo', () {
    final p = _prefs();
    expect(p.avisoBandeja, isFalse);
    expect(p.carpetaRespaldo, isNull);
    p.avisoBandeja = true;
    p.carpetaRespaldo = r'C:\Respaldos';
    p.ultimoRespaldoAndroid = {'uri': 'content://x', 'nombre': 'Serie JB - Respaldo 2026-12.json', 'mes': '2026-12'};
    final q = PrefsSerie(p.carpeta);
    expect(q.avisoBandeja, isTrue);
    expect(q.carpetaRespaldo, r'C:\Respaldos');
    expect(q.ultimoRespaldoAndroid!['mes'], '2026-12');
    expect(q.tema, 'auto', reason: 'no pisa las otras preferencias');
  });
}
