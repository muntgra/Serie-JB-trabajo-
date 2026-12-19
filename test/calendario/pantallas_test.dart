// Pruebas de las pantallas (datos inventados): agendar un trabajo desde el formulario, contestar
// «¿Qué pasó?», borrar un trabajo que ya pasó (pregunta antes), y el celular con sus pestañas.
import 'package:serie_jb/calendario/datos/agenda.dart';
import 'package:serie_jb/calendario/datos/modelo.dart';
import 'package:serie_jb/calendario/ui/panel.dart';
import 'package:serie_jb/calendario/ui/estilo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ayuda.dart';

void main() {
  tearDown(() => forzarCelular = null);

  Future<void> abrir(WidgetTester t, Agenda a, {bool celular = false}) async {
    forzarCelular = celular;
    t.view.physicalSize = celular ? const Size(412, 900) : const Size(1600, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(CalendarioApp(agenda: a, sincro: null, recordatorios: null, ahora: hoyPrueba, intro: false));
    await t.pumpAndSettle();
  }

  Future<void> terminar(WidgetTester t) async {
    await t.pump(const Duration(seconds: 8));
    await t.pumpAndSettle();
  }

  testWidgets('PC: agendar un trabajo nuevo con el formulario', (t) async {
    final a = agendaInventada();
    await abrir(t, a);
    expect(find.text('Diciembre'), findsWidgets);
    await t.tap(find.text('Nuevo'));
    await t.pumpAndSettle();
    expect(find.text('Nuevo en la agenda'), findsWidgets);
    await t.enterText(find.byType(TextField).first, 'Instalar ventilador de techo');
    await t.tap(find.text('Agendar'));
    await t.pumpAndSettle();
    final e = a.eventos.values.where((e) => e.titulo == 'Instalar ventilador de techo').single;
    expect(e.tipo, TipoEvento.trabajo);
    expect(e.fecha, '2026-12-18');
    expect(e.horaInicio, '09:00');
    await terminar(t);
  });

  testWidgets('PC: el formulario no guarda sin título', (t) async {
    final a = agendaInventada();
    final antes = a.eventos.length;
    await abrir(t, a);
    await t.tap(find.text('Nuevo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Agendar'));
    await t.pumpAndSettle();
    expect(find.text('Poné qué es (el título).'), findsOneWidget);
    expect(a.eventos.length, antes);
    await t.tap(find.text('Cancelar'));
    await terminar(t);
  });

  testWidgets('PC: «¿Qué pasó?» → Lo hice → Cobré', (t) async {
    final a = agendaInventada();
    await abrir(t, a);
    expect(find.text('¿Qué pasó con 2 trabajos?'), findsOneWidget);
    await t.tap(find.text('Contestar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lo hice').first);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '70000');
    await t.tap(find.text('Cobré'));
    await t.pumpAndSettle();
    expect(a.eventos.containsKey('v2'), isFalse);
    expect(a.hechos.first.cobro, 70000);
    expect(a.paraRevisar(ahora: hoyPrueba).length, 1);
    await terminar(t);
  });

  testWidgets('PC: borrar un trabajo que ya pasó pregunta qué pasó', (t) async {
    final a = agendaInventada();
    await abrir(t, a);
    // ir al día de ayer y abrir el trabajo
    await t.tap(find.text('17').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Revisión de disyuntor').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Borrar'));
    await t.pumpAndSettle();
    expect(find.text('¿Qué pasó?'), findsWidgets);
    expect(a.eventos.containsKey('v1'), isTrue, reason: 'todavía no se borró');
    await t.tap(find.text('Se canceló'));
    await t.pumpAndSettle();
    expect(a.eventos.containsKey('v1'), isFalse);
    expect(a.papelera().first.$3.id, 'v1');
    await terminar(t);
  });

  testWidgets('celular: pestañas, día elegido y el menú', (t) async {
    final a = agendaInventada();
    await abrir(t, a, celular: true);
    expect(find.text('Calendario'), findsWidgets);
    expect(find.text('Cambiar tablero principal'), findsOneWidget, reason: 'lo de hoy abajo del mes');
    await t.tap(find.text('19').first);
    await t.pumpAndSettle();
    expect(find.text('Instalar 4 tomas y 2 bocas'), findsOneWidget);
    await t.tap(find.text('Agenda del mes'));
    await t.pumpAndSettle();
    // «Agenda del mes»: todo diciembre, con UN filtro
    expect(find.text('Instalar 4 tomas y 2 bocas'), findsOneWidget);
    await t.tap(find.byTooltip('Qué mostrar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cumpleaños y fechas').last);
    await t.pumpAndSettle();
    expect(find.text('Instalar 4 tomas y 2 bocas'), findsNothing, reason: 'el filtro deja solo cumpleaños y fechas');
    await t.tap(find.byTooltip('Qué mostrar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Todo').last);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Menú'));
    await t.pumpAndSettle();
    expect(find.text('Gestión y Datos'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Contactos'), 300, scrollable: find.descendant(of: find.byType(PanelLateral), matching: find.byType(Scrollable)).first);
    await t.pumpAndSettle();
    await t.tap(find.text('Contactos'));
    await t.pumpAndSettle();
    expect(find.text('Cliente Prueba'), findsWidgets);
    await terminar(t);
  });

  testWidgets('PC: «Para recordar» guarda un cumpleaños de todos los años', (t) async {
    final a = agendaInventada();
    await abrir(t, a);
    await t.tap(find.text('Nuevo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Para recordar'));
    await t.pumpAndSettle();
    expect(find.text('Nueva fecha para recordar'), findsWidgets);
    await t.enterText(find.byType(TextField).first, 'Abuela Inventada');
    await t.enterText(find.byType(TextField).at(1), '1940');
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    final e = a.eventos.values.singleWhere((e) => e.titulo == 'Abuela Inventada');
    expect(e.tipo, TipoEvento.cumple);
    expect(e.repetir, Repetir.anual);
    expect(e.fecha, '1940-12-18');
    expect(e.permanente, isTrue);
    await terminar(t);
  });

  testWidgets('PC: «Buscar en todo» encuentra trabajos, contactos y hechos (Ctrl+F)', (t) async {
    final a = agendaInventada();
    await abrir(t, a);
    expect(find.byTooltip('Buscar en todo (Ctrl+K)'), findsOneWidget, reason: 'reemplaza al botón del tema');
    await t.tap(find.byTooltip('Buscar en todo (Ctrl+K)'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'ana ejemplo');
    await t.pumpAndSettle();
    expect(find.text('Instalar 4 tomas y 2 bocas'), findsWidgets);
    expect(find.text('Tomacorrientes del living'), findsOneWidget, reason: 'el hecho con ese contacto');
    await t.enterText(find.byType(TextField).first, 'nadaquever');
    await t.pumpAndSettle();
    expect(find.textContaining('No hay nada con'), findsOneWidget);
    await terminar(t);
  });
}
