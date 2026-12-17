// PRUEBAS DE SERIE JB: lo que une a las tres secciones (secciones, accesos directos, links,
// carpetas, pantalla general, barra, «atrás», atajos de teclado). Con datos INVENTADOS.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/ui/inicio.dart' as gi;
import 'package:serie_jb/presupuestos/ui/inicio.dart' as pi;
import 'package:serie_jb/serie/cambiar.dart';
import 'package:serie_jb/serie/intro_serie.dart';
import 'package:serie_jb/serie/marco.dart';
import 'package:serie_jb/serie/rutas.dart';
import 'package:serie_jb/serie/secciones.dart';
import 'package:serie_jb/trabajo/ui/inicio.dart' as ti;

import 'ayuda_serie.dart';

void main() {
  setUpAll(cargarFuentes);
  tearDown(() {
    forzarCelular = null;
    linkPendiente = null;
  });

  group('secciones y accesos directos', () {
    test('«--seccion=…» y las claves se leen bien (y nada raro pasa)', () {
      expect(Seccion.deArgumentos(['--seccion=gastos']), Seccion.gastos);
      expect(Seccion.deArgumentos(['--algo', '--seccion=TRABAJO']), Seccion.trabajo);
      expect(Seccion.deArgumentos(['--seccion=presupuestos']), Seccion.presupuestos);
      expect(Seccion.deArgumentos([]), isNull);
      expect(Seccion.deArgumentos(['--seccion=reseñas']), isNull);
      expect(Seccion.deTexto('inicio'), Seccion.inicio);
      expect(Seccion.deTexto(null), isNull);
      expect(Seccion.deTexto(''), isNull);
    });

    test('abrir directo en una sección: «directo» hasta pasar por la pantalla general', () {
      final n = SerieNav(Seccion.gastos);
      expect(n.directo, isTrue);
      n.irA(Seccion.trabajo);
      expect(n.directo, isTrue);
      n.irA(Seccion.inicio);
      expect(n.directo, isFalse);
      n.irA(Seccion.presupuestos);
      expect(n.directo, isFalse);
      // el acceso directo de otra sección con la app abierta vuelve a ser «directo»
      n.abrirDirecto(Seccion.gastos);
      expect(n.actual, Seccion.gastos);
      expect(n.directo, isTrue);
      expect(SerieNav(Seccion.inicio).directo, isFalse);
    });

    test('el link del QR lleva a su sección; queda pendiente solo para esa sección', () {
      expect(seccionDeLink(Uri.parse('seriejbtrabajo://conectar?c=1')), Seccion.trabajo);
      expect(seccionDeLink(Uri.parse('seriejbgastos://conectar?c=1')), Seccion.gastos);
      expect(seccionDeLink(Uri.parse('seriejbpresupuestos://conectar?c=1')), Seccion.presupuestos);
      // los de las apps sueltas NO son de Serie JB
      expect(seccionDeLink(Uri.parse('registrotrabajo://conectar?c=1')), isNull);
      expect(seccionDeLink(Uri.parse('presupuestosjb://conectar?c=1')), isNull);
      expect(seccionDeLink(null), isNull);
      linkPendiente = Uri.parse('seriejbgastos://conectar?c=1');
      expect(tomarLinkPendiente('seriejbtrabajo'), isNull);
      expect(tomarLinkPendiente('seriejbgastos'), isNotNull);
      expect(tomarLinkPendiente('seriejbgastos'), isNull, reason: 'se toma una sola vez');
    });
  });

  group('carpetas y preferencias', () {
    test('cada sección guarda en su carpeta, adentro de la de Serie JB (nunca en la de la app suelta)', () {
      final t = carpetaDatosPC(carpetaTrabajo), g = carpetaDatosPC(carpetaGastos), p = carpetaDatosPC(carpetaPresupuestos);
      for (final c in [t, g, p]) {
        expect(c, contains('Serie JB (Trabajo)'));
        expect(c, endsWith('datos'));
      }
      expect({t, g, p}.length, 3);
      expect(t, isNot(contains('Registro de Trabajo${Platform.pathSeparator}datos${Platform.pathSeparator}..')));
    });

    test('la pantalla general recuerda su tema y la ventana', () {
      final d = Directory.systemTemp.createTempSync('serie_prefs_');
      final a = PrefsSerie(d.path);
      expect(a.tema, 'auto');
      a.tema = 'dark';
      a.escribirVentana({'x': 10, 'y': 20, 'width': 1200, 'height': 800, 'maximizada': false});
      final b = PrefsSerie(d.path);
      expect(b.tema, 'dark');
      expect(b.leerVentana()!['width'], 1200);
      File('${d.path}${Platform.pathSeparator}preferencias.json').writeAsStringSync('{roto');
      expect(PrefsSerie(d.path).tema, 'auto', reason: 'un archivo roto no traba nada');
    });

    test('tema automático según la hora (oscuro de 19 a 7)', () {
      expect(temaOscuroSerie('auto', DateTime(2026, 12, 11, 12)), isFalse);
      expect(temaOscuroSerie('auto', DateTime(2026, 12, 11, 20)), isTrue);
      expect(temaOscuroSerie('auto', DateTime(2026, 12, 11, 6, 59)), isTrue);
      expect(temaOscuroSerie('light', DateTime(2026, 12, 11, 23)), isFalse);
      expect(temaOscuroSerie('dark', DateTime(2026, 12, 11, 12)), isTrue);
    });
  });

  group('pantalla general y secciones', () {
    Future<void> tam(WidgetTester t, Size s) async {
      t.view.physicalSize = s;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    Future<void> asentar(WidgetTester t) async {
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 250));
      }
    }

    testWidgets('PC: la pantalla general muestra las tres secciones y lleva a cada una', (t) async {
      forzarCelular = false;
      await tam(t, const Size(1600, 950));
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio));
      await asentar(t);
      expect(find.text('Serie JB'), findsOneWidget);
      expect(find.text('Registro de Trabajo'), findsOneWidget);
      expect(find.text('Registro de Gastos'), findsOneWidget);
      expect(find.text('Presupuestos'), findsWidgets);
      // las secciones se arman recién cuando se muestran
      expect(find.byType(gi.Inicio, skipOffstage: false), findsNothing);
      await t.tap(find.text('Registro de Gastos'));
      await asentar(t);
      expect(serie!.actual, Seccion.gastos);
      expect(find.byType(gi.Inicio), findsOneWidget);
      // sin pestañas arriba: en la PC, igual que en el celular, el menú ☰ tiene la fila «Serie JB»
      expect(find.byType(CambiarSeccion), findsNothing);
      await t.tap(find.byTooltip('Menú').first);
      await asentar(t);
      final fila = find.byType(CambiarSeccion);
      expect(fila, findsOneWidget);
      await t.tap(find.descendant(of: fila, matching: find.text('Presupuestos')));
      await asentar(t);
      expect(serie!.actual, Seccion.presupuestos);
      expect(find.byType(pi.Inicio), findsOneWidget);
      // Gastos sigue viva (escondida), no se volvió a armar
      expect(find.byType(gi.Inicio, skipOffstage: false), findsOneWidget);
      // Ctrl + 1 / 2 / 3 / 4 (PC): Inicio / Trabajo / Gastos / Presupuestos
      Future<void> ctrl(LogicalKeyboardKey k) async {
        await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await t.sendKeyEvent(k);
        await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await asentar(t);
      }
      await ctrl(LogicalKeyboardKey.digit3);
      expect(serie!.actual, Seccion.gastos);
      await ctrl(LogicalKeyboardKey.digit1);
      expect(serie!.actual, Seccion.inicio);
    });

    testWidgets('abrir directo en una sección (acceso directo) muestra esa sección', (t) async {
      forzarCelular = false;
      await tam(t, const Size(1600, 950));
      await t.pumpWidget(serieInventada(inicial: Seccion.trabajo));
      await asentar(t);
      expect(serie!.actual, Seccion.trabajo);
      expect(find.byType(ti.Inicio), findsOneWidget);
      // el acceso directo de otra sección con la app ya abierta (canal nativo «abrir»)
      final msj = const StandardMethodCodec().encodeMethodCall(const MethodCall('abrir', 'gastos'));
      await t.binding.defaultBinaryMessenger.handlePlatformMessage('seriejb/abrir', msj, (_) {});
      await asentar(t);
      expect(serie!.actual, Seccion.gastos);
      expect(find.byType(gi.Inicio), findsOneWidget);
    });

    testWidgets('celular: «atrás» en una sección vuelve a la general; abierta directo, cierra la app', (t) async {
      forzarCelular = true;
      await tam(t, const Size(412, 900));
      final cerro = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
        if (c.method == 'SystemNavigator.pop') cerro.add('pop');
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio));
      await asentar(t);
      // en el celular no hay barra a la izquierda
      expect(find.text('Inicio'), findsNothing);
      serie!.irA(Seccion.gastos);
      await asentar(t);
      expect(find.byType(gi.Inicio), findsOneWidget);
      await t.binding.handlePopRoute();
      await asentar(t);
      expect(serie!.actual, Seccion.inicio);
      expect(cerro, isEmpty);
      await t.binding.handlePopRoute();
      await asentar(t);
      expect(cerro, ['pop'], reason: 'en la pantalla general, «atrás» cierra');

      // abierta directo en Presupuestos: «atrás» cierra (como la app suelta)
      cerro.clear();
      serie!.abrirDirecto(Seccion.presupuestos);
      await asentar(t);
      await t.binding.handlePopRoute();
      await asentar(t);
      expect(serie!.actual, Seccion.presupuestos);
      expect(cerro, ['pop']);
    });

    testWidgets('la intro de Serie JB sale al abrir la general y se corta si se pide una sección', (t) async {
      forzarCelular = false;
      await tam(t, const Size(1600, 950));
      await t.pumpWidget(SerieApp(
        registro: registroInventado(),
        gastos: gastosInventados(),
        editor: presupuestosInventados(),
        prefs: PrefsSerie(Directory.systemTemp.createTempSync('serie_prefs_').path),
        inicial: Seccion.inicio,
      ));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.byType(IntroSerie), findsOneWidget);
      serie!.abrirDirecto(Seccion.gastos);
      await asentar(t);
      expect(find.byType(IntroSerie), findsNothing);
      expect(find.byType(gi.Inicio), findsOneWidget);
    });

    testWidgets('los atajos de teclado son de la sección a la vista', (t) async {
      forzarCelular = false;
      await tam(t, const Size(1600, 950));
      final reg = registroInventado();
      await t.pumpWidget(serieInventada(inicial: Seccion.trabajo, registro: reg));
      await asentar(t);
      // Trabajo armada y después escondida: Ctrl+N en Gastos no abre una jornada en Trabajo
      serie!.irA(Seccion.gastos);
      await asentar(t);
      final inicioTrabajo = t.state<ti.InicioState>(find.byType(ti.Inicio, skipOffstage: false));
      // («Nueva Jornada» ya está escrito en el botón de arriba; si Ctrl+N abriera el formulario
      // aparecería otra vez, como título del formulario)
      final antes = find.text('Nueva Jornada', skipOffstage: false).evaluate().length;
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.keyN);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await asentar(t);
      expect(inicioTrabajo.formularioSucio, isFalse);
      expect(find.text('Nueva Jornada', skipOffstage: false).evaluate().length, antes);
      // y en Trabajo (a la vista) sí abre el formulario
      serie!.irA(Seccion.trabajo);
      await asentar(t);
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.keyN);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await asentar(t);
      expect(find.text('Nueva Jornada').evaluate().length, greaterThan(antes));
    });
  });
}
