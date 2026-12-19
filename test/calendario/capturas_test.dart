// CAPTURAS DE PANTALLA DE CALENDARIO JB (para revisar a ojo), con datos INVENTADOS: la PC y el
// celular, claro y oscuro, el formulario, la ficha de un evento, «¿Qué pasó?», Hechos,
// Contactos, Ajustes y la tarjeta del widget de Android. Se guardan solo con --update-goldens
// (lo hace la revisión automática y las sube a la rama «capturas-pruebas»).
@Tags(['capturas'])
library;

import 'package:serie_jb/calendario/datos/agenda.dart';
import 'package:serie_jb/calendario/datos/recordatorios.dart';
import 'package:serie_jb/calendario/datos/sistema.dart';
import 'package:serie_jb/calendario/ui/alerta.dart';
import 'package:serie_jb/calendario/ui/estilo.dart';
import 'package:serie_jb/calendario/ui/intro.dart';
import 'package:serie_jb/calendario/ui/panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ayuda.dart';

void main() {
  setUpAll(cargarFuentes);

  tearDown(() => forzarCelular = null);

  final errores = <String>[];
  tearDownAll(() => expect(errores, isEmpty, reason: errores.join('\n')));

  Future<void> asentar(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> foto(WidgetTester t, String nombre, [Finder? que]) async {
    await asentar(t);
    final e = t.takeException();
    if (e != null) errores.add('$nombre: ${e.toString().split('\n').first}');
    await expectLater(que ?? find.byType(MaterialApp).first, matchesGoldenFile('capturas/K$nombre.png'));
  }

  Future<Agenda> abrir(WidgetTester t, {required bool pc, String tema = 'light', Size? tam}) async {
    forzarCelular = !pc;
    final s = tam ?? (pc ? const Size(1600, 900) : const Size(412, 900));
    final dpr = pc ? 1.0 : 2.0;
    t.view.physicalSize = s * dpr;
    t.view.devicePixelRatio = dpr;
    addTearDown(t.view.reset);
    final a = agendaInventada(tema: tema);
    // (sombras de verdad en las fotos: por defecto las pruebas las dibujan como un borde negro;
    // se vuelve a dejar como estaba en terminar())
    debugDisableShadows = false;
    await t.pumpWidget(CalendarioApp(agenda: a, sincro: null, recordatorios: null, ahora: hoyPrueba, intro: false));
    await asentar(t);
    return a;
  }

  Future<void> cerrarVentana(WidgetTester t) async {
    for (final n in find.byType(Navigator).evaluate().toList().reversed) {
      final nav = (n as StatefulElement).state;
      if (nav is NavigatorState) nav.popUntil((r) => r.isFirst);
    }
    await asentar(t);
  }

  /// Abre el panel «Gestión y Datos» y toca una de sus tarjetas.
  Future<void> delPanel(WidgetTester t, String tarjeta, {bool cel = false}) async {
    await t.tap(find.byTooltip(cel ? 'Menú' : 'Menú (Gestión y Datos)'));
    await asentar(t);
    final f = find.text(tarjeta);
    final lista = find.descendant(of: find.byType(PanelLateral), matching: find.byType(Scrollable)).first;
    // (el panel recuerda dónde quedó: primero arriba de todo)
    t.state<ScrollableState>(lista).position.jumpTo(0);
    await asentar(t);
    await t.scrollUntilVisible(f, 300, scrollable: lista);
    await asentar(t);
    await t.tap(f);
    await asentar(t);
  }

  Future<void> terminar(WidgetTester t) async {
    await t.pump(const Duration(seconds: 10));
    debugDisableShadows = true;
  }

  for (final tema in ['light', 'dark']) {
    testWidgets('PC $tema', (t) async {
      if (!autoUpdateGoldenFiles) return;
      await abrir(t, pc: true, tema: tema);
      await foto(t, 'C01-pc-$tema');
      if (tema == 'light') {
        // la ficha de un trabajo
        await t.tap(find.text('Cambiar tablero principal').last);
        await foto(t, 'C02-pc-ver-trabajo');
        await cerrarVentana(t);
        // el formulario (trabajo)
        await t.tap(find.text('Nuevo'));
        await asentar(t);
        await t.enterText(find.byType(TextField).first, 'Instalar ventilador de techo');
        await foto(t, 'C03-pc-nuevo-trabajo');
        await t.tap(find.text('Para recordar'));
        await asentar(t);
        await t.enterText(find.byType(TextField).first, 'Mamá');
        await foto(t, 'C04-pc-nuevo-cumple');
        await t.tap(find.text('Cancelar'));
        await asentar(t);
        // ¿Qué pasó?
        await t.tap(find.text('Contestar'));
        await asentar(t);
        await t.tap(find.text('Lo hice').first);
        await foto(t, 'C05-pc-que-paso');
        await cerrarVentana(t);
        // el panel «Gestión y Datos»
        await t.tap(find.byTooltip('Menú (Gestión y Datos)'));
        await foto(t, 'C06a-pc-panel');
        await t.tap(find.byTooltip('Cerrar el menú'));
        await asentar(t);
        // Hechos, contactos, ajustes
        await delPanel(t, 'Hechos');
        await foto(t, 'C06-pc-hechos');
        await cerrarVentana(t);
        await delPanel(t, 'Contactos');
        await t.tap(find.text('Cliente Prueba').last);
        await foto(t, 'C07-pc-contactos');
        await cerrarVentana(t);
        await delPanel(t, 'Lugares');
        await foto(t, 'C07b-pc-lugares');
        await cerrarVentana(t);
        await delPanel(t, 'Avisos y preferencias');
        await foto(t, 'C08-pc-ajustes');
        await cerrarVentana(t);
        await delPanel(t, 'Prompt para la IA');
        await foto(t, 'C08e-pc-prompt');
        await cerrarVentana(t);
        await delPanel(t, 'Pegar de la IA');
        await t.enterText(find.byType(TextField).first, '```json\n{"calendario_jb": 1, "cosas": [{"tipo": "trabajo", "titulo": "Cambiar disyuntor", "fecha": "2026-12-21", "horaInicio": "09:00", "contacto": "Cliente Prueba", "importe": 80000}, {"tipo": "cumple", "titulo": "Primo Lucas", "fecha": "1995-03-03", "anioNacimiento": 1995}]}\n```');
        await foto(t, 'C08d-pc-ia');
        await cerrarVentana(t);
        await delPanel(t, 'Cómo funciona');
        await foto(t, 'C08b-pc-como-funciona');
        await cerrarVentana(t);
        // buscar en todo
        await t.tap(find.byTooltip('Buscar en todo (Ctrl+K)'));
        await asentar(t);
        await t.enterText(find.byType(TextField).first, 'calle falsa');
        await foto(t, 'C08c-pc-buscar');
        await cerrarVentana(t);
        // otro mes (con feriados y fechas especiales)
        await t.tap(find.byTooltip('Mes siguiente'));
        await asentar(t);
        await t.tap(find.text('1').first);
        await foto(t, 'C09-pc-enero');
      }
      await terminar(t);
    });

    testWidgets('celular $tema', (t) async {
      if (!autoUpdateGoldenFiles) return;
      await abrir(t, pc: false, tema: tema);
      await foto(t, 'C10-cel-$tema');
      if (tema == 'light') {
        await t.tap(find.text('Agenda del mes'));
        await foto(t, 'C11-cel-el-mes');
        await t.tap(find.byTooltip('Qué mostrar'));
        await foto(t, 'C11a-cel-el-mes-filtro');
        await t.tap(find.text('Trabajos').last);
        await foto(t, 'C11b-cel-el-mes-trabajos');
        await t.tap(find.byTooltip('Menú'));
        await foto(t, 'C12-cel-panel');
        await t.tap(find.byTooltip('Cerrar el menú'));
        await asentar(t);
        await t.tap(find.text('Calendario').last);
        await asentar(t);
        await t.tap(find.byTooltip('Nuevo'));
        await asentar(t);
        await t.enterText(find.byType(TextField).first, 'Cambiar disyuntor del tablero del primer piso y revisar la térmica');
        await foto(t, 'C13-cel-nuevo');
        await cerrarVentana(t);
        await t.tap(find.text('Cambiar tablero principal').last);
        await foto(t, 'C14-cel-ver-trabajo');
      }
      await terminar(t);
    });
  }

  // El celular de Javier tiene la LETRA GRANDE (accesibilidad): todas las ventanas del celular,
  // en oscuro y con la letra al 130 %, para ver que nada se corte («Agend a»).
  testWidgets('celular con letra grande (todas las ventanas)', (t) async {
    if (!autoUpdateGoldenFiles) return;
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final a = await abrir(t, pc: false, tema: 'dark');
    await foto(t, 'L01-calendario');
    await t.tap(find.byTooltip('Nuevo'));
    await foto(t, 'L02-nuevo');
    await t.tap(find.text('Para recordar').first);
    await foto(t, 'L03-para-recordar');
    await t.tap(find.text('Agenda').first);
    await asentar(t);
    await t.tap(find.byTooltip('Pegar de la IA'));
    await foto(t, 'L04-pegar-ia');
    await cerrarVentana(t);
    await t.tap(find.text('Agenda del mes'));
    await foto(t, 'L05-agenda-del-mes');
    await t.tap(find.text('Calendario').last);
    await asentar(t);
    await delPanel(t, 'Prompt para la IA', cel: true);
    await foto(t, 'L06-prompt');
    await t.ensureVisible(find.text('Editar las instrucciones'));
    await asentar(t);
    await t.tap(find.text('Editar las instrucciones'));
    await foto(t, 'L06b-prompt-editar');
    await cerrarVentana(t);
    await delPanel(t, 'Avisos y preferencias', cel: true);
    await foto(t, 'L07-ajustes');
    final fecha = find.text('Agregar una fecha');
    await t.scrollUntilVisible(fecha, 300, scrollable: find.byType(Scrollable).last);
    await asentar(t);
    await t.tap(fecha);
    await foto(t, 'L08-agregar-feriado');
    await cerrarVentana(t);
    await t.tap(find.byTooltip('Buscar en todo'));
    await asentar(t);
    await t.enterText(find.byType(TextField).first, 'cliente');
    await foto(t, 'L09-buscar');
    await cerrarVentana(t);
    await delPanel(t, 'Contactos', cel: true);
    await foto(t, 'L10-contactos');
    await cerrarVentana(t);
    await delPanel(t, 'Cómo funciona', cel: true);
    await foto(t, 'L11-como-funciona');
    await cerrarVentana(t);
    await t.tap(find.text('Cambiar tablero principal').last);
    await foto(t, 'L12-ver-trabajo');
    await cerrarVentana(t);
    expect(a.eventos, isNotEmpty);
    await terminar(t);
  });

  testWidgets('el aviso grande (PC y celular) y el cartelito', (t) async {
    if (!autoUpdateGoldenFiles) return;
    for (final (nombre, tam, dpr) in [('C16a-aviso-pc', const Size(1600, 900), 1.0), ('C16b-aviso-cel', const Size(412, 900), 2.0)]) {
      forzarCelular = tam.width < 1000;
      t.view.physicalSize = tam * dpr;
      t.view.devicePixelRatio = dpr;
      debugDisableShadows = false;
      final avisos = ValueNotifier([
        Aviso(hoyPrueba, '¡Ahora! 🔧 Cambiar tablero principal', 'Ahora · 18 dic · 14:00 a 18:00 · Av. Siempreviva 742 · Cliente Prueba', 'x|1'),
        Aviso(hoyPrueba, '🔔 Pagar la luz', 'En 1 h · 21 dic · 10:00', 'x|2'),
      ]);
      await t.pumpWidget(MaterialApp(
        key: ValueKey(nombre),
        debugShowCheckedModeBanner: false,
        theme: temaDe(true),
        home: Scaffold(body: Builder(builder: (c) {
          return Stack(children: [
            Center(child: TextButton(onPressed: () => aviso(c, '«Instalar ventilador» borrado', deshacer: () {}), child: const Text('cartel'))),
            Alertas(avisos: avisos),
          ]);
        })),
      ));
      await t.tap(find.text('cartel'));
      await foto(t, nombre);
    }
    t.view.reset();
    await terminar(t);
  });

  testWidgets('PC ventana chica', (t) async {
    if (!autoUpdateGoldenFiles) return;
    await abrir(t, pc: true, tam: const Size(1100, 720));
    await foto(t, 'C15-pc-chica');
    await terminar(t);
  });

  testWidgets('animación de inicio', (t) async {
    if (!autoUpdateGoldenFiles) return;
    for (final (nombre, punto, tam) in [
      ('C00a-intro-pc-mes', 0.24, const Size(1600, 900)),
      ('C00b-intro-pc-junta', 0.44, const Size(1600, 900)),
      ('C00c-intro-pc-logo', 0.62, const Size(1600, 900)),
      ('C00d-intro-pc-final', 0.85, const Size(1600, 900)),
      ('C00e-intro-cel', 0.85, const Size(412, 900)),
    ]) {
      final dpr = tam.width > 1000 ? 1.0 : 2.0;
      t.view.physicalSize = tam * dpr;
      t.view.devicePixelRatio = dpr;
      debugDisableShadows = false;
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, home: IntroCalendario(key: ValueKey(nombre), alTerminar: () {}, hoy: hoyPrueba, detenerEn: punto)));
      await foto(t, nombre);
    }
    t.view.reset();
    await terminar(t);
  });

  testWidgets('celular: ajustes (siempre activa, Gemini)', (t) async {
    if (!autoUpdateGoldenFiles) return;
    forzarCelular = true;
    t.view.physicalSize = const Size(412, 900) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final a = agendaInventada();
    debugDisableShadows = false;
    await t.pumpWidget(CalendarioApp(agenda: a, sincro: null, recordatorios: null, sistema: Sistema(a), ahora: hoyPrueba, intro: false));
    await asentar(t);
    await delPanel(t, 'Avisos y preferencias', cel: true);
    await t.drag(find.byType(SingleChildScrollView).last, const Offset(0, -520));
    await foto(t, 'C17-cel-ajustes-celular');
    await terminar(t);
  });
}
