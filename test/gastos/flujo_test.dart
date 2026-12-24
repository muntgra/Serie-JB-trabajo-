// PRUEBAS CON LA PANTALLA DE VERDAD: cargar un gasto con los botones, borrarlo y «Deshacer»,
// buscar, crear una categoría desde la ventana del movimiento, ☰ → Descargar PDF → Guardar PDF
// (tiene que abrir el «Guardar como»), ☰ → Exportar respaldo (el archivo tiene todo y se llama por
// mes) e Importar (sumar sin duplicar). Todo queda guardado en el disco.
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart' show FileSaveLocation, XTypeGroup;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/almacen.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/gastos/ui/acciones.dart';
import 'package:serie_jb/gastos/ui/estilo.dart';
import 'package:serie_jb/gastos/ui/ia.dart';
import 'package:serie_jb/gastos/ui/inicio.dart';
import 'package:serie_jb/gastos/ui/movimiento.dart';

void main() {
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final w in [400, 500, 600, 700, 800]) {
      inter.addFont(rootBundle.load('assets/fuentes/Inter-$w.ttf'));
    }
    await inter.load();
  });

  Future<void> asentar(WidgetTester t, [int veces = 8]) async {
    for (var i = 0; i < veces; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
      await t.pump(const Duration(milliseconds: 120));
    }
  }

  Future<(Gastos, GlobalKey<InicioState>, Directory)> abrirApp(WidgetTester t, {double ancho = 1600, double alto = 1400}) async {
    t.view.physicalSize = Size(ancho, alto);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Directory.systemTemp.createTempSync('flujo-');
    final s = Gastos(almacen: Almacen('${dir.path}/datos'))..cargar(jsonDecode(File('test/gastos/datos/demo.json').readAsStringSync()) as Map<String, dynamic>);
    s.year = 2026;
    s.month = 12;
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true, fontFamily: fuente),
      locale: const Locale('es', 'AR'),
      supportedLocales: const [Locale('es', 'AR'), Locale('es'), Locale('en')],
      localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate, FlutterQuillLocalizations.delegate],
      home: Inicio(key: k, gastos: s),
    ));
    await asentar(t);
    return (s, k, dir);
  }

  testWidgets('cargar un gasto con los botones: queda en la lista y en el disco', (t) async {
    final (s, k, dir) = await abrirApp(t);
    final antes = s.entries.length;
    await t.tap(find.byTooltip('Nuevo gasto (G)'));
    await asentar(t);
    expect(find.text('Agregar gasto'), findsOneWidget); // (la ventana está abierta)
    await t.enterText(find.byType(TextField).last, '12500,5');
    await asentar(t);
    expect(find.text(r'= $12.500,50'), findsOneWidget); // la vista previa del monto
    await t.tap(find.text('Agregar gasto'));
    await asentar(t);
    expect(s.entries.length, antes + 1);
    final e = s.entries.last;
    expect(e['a'], 12500.5);
    expect(e['k'], 'g');
    await t.runAsync(() => s.guardarAhora());
    expect(File('${dir.path}/datos/gastos.json').readAsStringSync(), contains('12500.5'));
    // sin monto no deja guardar
    await t.tap(find.byTooltip('Nuevo ingreso (I)'));
    await asentar(t);
    await t.tap(find.text('Agregar ingreso'));
    await asentar(t);
    expect(s.entries.length, antes + 1);
    expect(find.text('Agregar ingreso'), findsOneWidget); // sigue abierta
    await t.pump(const Duration(seconds: 4)); // (que termine el aviso «Poné un monto mayor a cero»)
    dir.deleteSync(recursive: true);
  });

  testWidgets('borrar un movimiento y «Deshacer»', (t) async {
    final (s, k, dir) = await abrirApp(t);
    final e = s.inPeriod(2026, 12).firstWhere((e) => e['k'] == 'g');
    final antes = s.entries.length;
    await t.tap(find.text((e['t'] as String).split('\n').first).first);
    await asentar(t);
    // tocar la fila abre la FICHA para ver (sin editar), con su botón «Editar»
    expect(find.text('Detalle del gasto'), findsOneWidget);
    expect(find.text('Editar gasto'), findsNothing);
    await t.tap(find.text('Editar').last);
    await asentar(t);
    expect(find.text('Editar gasto'), findsOneWidget);
    await t.tap(find.byTooltip('Eliminar'));
    await asentar(t);
    expect(s.entries.length, antes - 1);
    expect(find.text('Deshacer'), findsOneWidget);
    await t.tap(find.text('Deshacer'));
    await asentar(t);
    expect(s.entries.length, antes);
    expect(s.entries.any((x) => x['id'] == e['id']), isTrue);
    dir.deleteSync(recursive: true);
  });

  testWidgets('buscar filtra las listas (sin tildes)', (t) async {
    final (s, k, dir) = await abrirApp(t);
    await t.enterText(find.byType(TextField).first, 'articulos');
    await asentar(t);
    expect(s.q, 'articulos');
    expect(find.textContaining('1 movimiento'), findsWidgets);
    dir.deleteSync(recursive: true);
  });

  testWidgets('crear una categoría desde la ventana del movimiento y quedar elegida', (t) async {
    final (s, k, dir) = await abrirApp(t);
    await t.tap(find.byTooltip('Nuevo gasto (G)'));
    await asentar(t);
    await t.tap(find.text('Gestionar'));
    await asentar(t);
    await t.tap(find.text('Nueva categoría'));
    await asentar(t);
    await t.enterText(find.byType(TextField).last, 'mascotas');
    await t.tap(find.text('Crear'));
    await asentar(t);
    expect(s.cats.any((c) => c['name'] == 'MASCOTAS'), isTrue);
    await t.enterText(find.byType(TextField).last, '800');
    await t.tap(find.text('Agregar gasto'));
    await asentar(t);
    final m = s.cats.firstWhere((c) => c['name'] == 'MASCOTAS');
    expect(s.entries.last['c'], m['id']);
    dir.deleteSync(recursive: true);
  });

  testWidgets('☰ → Descargar PDF → Guardar PDF abre el «Guardar como»', (t) async {
    final llamadas = <String>[];
    final real = pedirDondeGuardar;
    addTearDown(() => pedirDondeGuardar = real);
    pedirDondeGuardar = ({suggestedName, initialDirectory, acceptedTypeGroups = const <XTypeGroup>[], confirmButtonText}) async {
      llamadas.add(suggestedName ?? '');
      return null; // como si cancelara
    };
    final (s, k, dir) = await abrirApp(t);
    k.currentState!.abrirPanel();
    await asentar(t);
    await t.tap(find.text('Descargar PDF').last);
    await asentar(t);
    await t.tap(find.text('Guardar PDF'));
    for (var i = 0; i < 10; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
      await t.pump(const Duration(milliseconds: 200));
    }
    final textos = find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().join(' | ');
    expect(llamadas, isNotEmpty, reason: 'no se abrió el «Guardar como». En pantalla: $textos');
    expect(llamadas.single, startsWith('Gastos e Importes 2026-12 Diciembre'));
    expect(llamadas.single, endsWith('.pdf'));
    // y eligiendo dónde: el PDF queda escrito y es un PDF de verdad
    final carpeta = Directory.systemTemp.createTempSync('pdf-');
    pedirDondeGuardar = ({suggestedName, initialDirectory, acceptedTypeGroups = const <XTypeGroup>[], confirmButtonText}) async => FileSaveLocation('${carpeta.path}/$suggestedName');
    k.currentState!.abrirPanel();
    await asentar(t);
    await t.tap(find.text('Descargar PDF').last);
    await asentar(t);
    await t.tap(find.text('Guardar PDF'));
    for (var i = 0; i < 12; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
      await t.pump(const Duration(milliseconds: 200));
    }
    final pdfs = carpeta.listSync().whereType<File>().where((f) => f.path.endsWith('.pdf')).toList();
    expect(pdfs, hasLength(1));
    final bytes = pdfs.single.readAsBytesSync();
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(5000));
    await t.pump(const Duration(seconds: 8)); // (que termine el aviso)
    carpeta.deleteSync(recursive: true);
    dir.deleteSync(recursive: true);
  });

  testWidgets('☰ → Exportar respaldo (nombre por mes, con todo) e Importar sumando no duplica', (t) async {
    final carpeta = Directory.systemTemp.createTempSync('respaldo-');
    final real = pedirDondeGuardar;
    addTearDown(() => pedirDondeGuardar = real);
    String? sugerido;
    pedirDondeGuardar = ({suggestedName, initialDirectory, acceptedTypeGroups = const <XTypeGroup>[], confirmButtonText}) async {
      sugerido = suggestedName;
      return FileSaveLocation('${carpeta.path}/$suggestedName');
    };
    final (s, k, dir) = await abrirApp(t);
    k.currentState!.abrirPanel();
    await asentar(t);
    await t.tap(find.text('Exportar respaldo (.json)'));
    for (var i = 0; i < 8; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(sugerido, matches(RegExp(r'^Gastos e Importes - Respaldo \d{4}-\d{2}\.json$')));
    final archivo = File('${carpeta.path}/$sugerido');
    expect(archivo.existsSync(), isTrue);
    final texto = archivo.readAsStringSync();
    final d = jsonDecode(texto) as Map;
    expect(d['type'], 'boccanera_gastos_v1');
    expect((d['entries'] as List).length, s.entries.length);
    expect(jsonEncode(d['cats']), jsonEncode(s.cats));
    // importar el mismo archivo sumando: no duplica nada
    final antes = s.entries.length;
    final f = importarTexto(k.currentContext!, s, texto);
    await asentar(t);
    await t.tap(find.text('Sumar a lo que ya tengo'));
    await asentar(t);
    expect(await f, isTrue);
    expect(s.entries.length, antes);
    // un archivo que no es un respaldo no toca nada
    final g = importarTexto(k.currentContext!, s, '{"hola": 1}');
    await asentar(t);
    expect(find.text('Archivo no válido'), findsOneWidget);
    await t.tap(find.text('Aceptar').last);
    await asentar(t);
    expect(await g, isFalse);
    expect(s.entries.length, antes);
    // reemplazar todo con un respaldo de un solo movimiento: queda solo ese
    final uno = jsonEncode({...d, 'entries': [(d['entries'] as List).first]});
    final r = importarTexto(k.currentContext!, s, uno);
    await asentar(t);
    expect(find.text('Reemplazar todo'), findsOneWidget);
    await t.tap(find.text('Reemplazar todo'));
    await asentar(t);
    expect(await r, isTrue);
    expect(s.entries.length, 1);
    // con el registro vacío no hay que elegir: un solo botón «Importar»
    s.borrarMovimiento(s.entries.single['id'] as String);
    await asentar(t);
    expect(s.entries, isEmpty);
    final v = importarTexto(k.currentContext!, s, texto);
    await asentar(t);
    expect(find.text('Sumar a lo que ya tengo'), findsNothing);
    await t.tap(find.text('Importar'));
    await asentar(t);
    expect(await v, isTrue);
    expect(s.entries.length, antes);
    await t.pump(const Duration(seconds: 8)); // (que termine el aviso con «Deshacer»)
    carpeta.deleteSync(recursive: true);
    dir.deleteSync(recursive: true);
  });

  testWidgets('celular: saldo arriba, lista única por día con filtros, barra Movimientos / Resumen y el + con menú', (t) async {
    final (s, k, dir) = await abrirApp(t, ancho: 412, alto: 900);
    expect(find.text('Saldo de diciembre'), findsOneWidget);
    // lista única: gastos e ingresos juntos, agrupados por día
    expect(s.filtroCel, 'todos');
    final dias = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_DiaCel');
    expect(dias, findsWidgets);
    // tocar «Ingresos» en la tarjeta del saldo filtra la lista; otra vez, la deja con todos
    await t.tap(find.text('Ingresos').first);
    await asentar(t);
    expect(s.filtroCel, 'i');
    await t.tap(find.text('Ingresos').first);
    await asentar(t);
    expect(s.filtroCel, 'todos');
    // filtros y orden de la lista
    await t.tap(find.text('Gastos').last);
    await asentar(t);
    expect(s.filtroCel, 'g');
    await t.tap(find.byTooltip('Ordenado por fecha'));
    await asentar(t);
    expect(s.ordenCel, 'a');
    await t.tap(find.byTooltip('Ordenado por monto'));
    await asentar(t);
    expect(s.ordenCel, 'd');
    await t.tap(find.text('Todos'));
    await asentar(t);
    // barra de abajo: Resumen (con Gastos / Ingresos) y de vuelta a Movimientos
    await t.tap(find.text('Resumen'));
    await asentar(t);
    expect(s.vistaCel, 'resumen');
    await t.tap(find.text('Ingresos').last);
    await asentar(t);
    expect(s.tab, 'i');
    expect(find.textContaining('INGRESOS POR FUENTE'), findsOneWidget);
    await t.tap(find.text('Movimientos'));
    await asentar(t);
    expect(s.vistaCel, 'lista');
    // el + abre el menú: Nuevo gasto / Nuevo ingreso / Pegar de la IA
    await t.tap(find.byTooltip('Agregar'));
    await asentar(t);
    // (el panel de Gestión, cerrado, también tiene «Nuevo ingreso»: la hoja es la última)
    expect(find.text('Plata que entró'), findsOneWidget);
    expect(find.text('Pegar de la IA'), findsWidgets);
    await t.tap(find.text('Plata que entró'));
    await asentar(t);
    expect(find.text('Agregar ingreso'), findsOneWidget);
    // (celular angosto: sin «Cancelar» —no entraba—; se cierra con la ✕)
    expect(find.text('Cancelar'), findsNothing);
    await t.tap(find.byTooltip('Cerrar').last);
    await asentar(t);
    // ‹ Diciembre 2026 ›: la flecha pasa de mes y el centro abre la hoja de meses
    expect(find.text('Diciembre 2026'), findsOneWidget);
    await t.tap(find.byTooltip('Anterior'));
    await asentar(t);
    expect((s.year, s.month), (2026, 11));
    await t.tap(find.text('Noviembre 2026'));
    await asentar(t);
    expect(find.text('Todo el año'), findsOneWidget);
    await t.tap(find.text('Mar'));
    await asentar(t);
    expect((s.year, s.month), (2026, 3));
    await t.tap(find.text('Marzo 2026'));
    await asentar(t);
    await t.tap(find.text('Todo el año'));
    await asentar(t);
    expect((s.year, s.month), (2026, 0));
    expect(find.text('Todo 2026'), findsOneWidget);
    expect(t.takeException(), isNull);
    dir.deleteSync(recursive: true);
  });

  testWidgets('arrastrando desde el borde izquierdo se abre «Gestión y Datos» y arrastrando a la izquierda se cierra', (t) async {
    final (s, k, dir) = await abrirApp(t);
    expect(k.currentState!.panelAbierto, isFalse);
    // un arrastre en el medio de la pantalla NO abre nada
    await t.dragFrom(const Offset(500, 500), const Offset(200, 0));
    await asentar(t);
    expect(k.currentState!.panelAbierto, isFalse);
    // desde el borde, con el mouse apretado
    await t.dragFrom(const Offset(5, 500), const Offset(200, 0), kind: PointerDeviceKind.mouse);
    await asentar(t);
    expect(k.currentState!.panelAbierto, isTrue);
    // arrastrando el panel hacia la izquierda se cierra
    await t.dragFrom(const Offset(300, 500), const Offset(-200, 0), kind: PointerDeviceKind.mouse);
    await asentar(t);
    expect(k.currentState!.panelAbierto, isFalse);
    // también con el dedo
    await t.dragFrom(const Offset(5, 400), const Offset(200, 0));
    await asentar(t);
    expect(k.currentState!.panelAbierto, isTrue);
    await t.dragFrom(const Offset(700, 400), const Offset(-200, 0));
    await asentar(t);
    expect(k.currentState!.panelAbierto, isFalse);
    expect(s.entries, isNotEmpty);
    dir.deleteSync(recursive: true);
  });

  testWidgets('papelera: borrar un movimiento, verlo en ☰ → Papelera y restaurarlo', (t) async {
    final (s, k, dir) = await abrirApp(t);
    final m = s.entries.firstWhere((e) => e['k'] == 'g' && (e['t'] as String).isNotEmpty);
    s.borrarMovimiento(m['id'] as String);
    await asentar(t);
    k.currentState!.abrirPanel();
    await asentar(t);
    expect(find.text('1 movimiento borrado (se pueden restaurar)'), findsOneWidget);
    await t.tap(find.text('Papelera'));
    await asentar(t);
    expect(find.textContaining(m['t'] as String), findsWidgets);
    await t.tap(find.textContaining(m['t'] as String).last);
    await asentar(t);
    await t.tap(find.text('Restaurar'));
    await asentar(t);
    expect(s.entries.any((e) => e['id'] == m['id']), isTrue);
    expect(find.text('La papelera está vacía.'), findsOneWidget);
    await t.pump(const Duration(seconds: 8)); // (que termine el aviso)
    dir.deleteSync(recursive: true);
  });

  testWidgets('celular: la lista se arma de a poco (solo las filas que se ven), también con todo el año', (t) async {
    final (s, k, dir) = await abrirApp(t, ancho: 412, alto: 900);
    s.verMes(0);
    await asentar(t);
    final total = s.inPeriod(s.year, 0).length;
    final armadas = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_FilaCel').evaluate().length;
    expect(total, greaterThan(15));
    expect(armadas, lessThan(total), reason: 'se armaron $armadas filas de $total');
    // y al desplazar aparecen las siguientes
    await t.drag(find.byType(CustomScrollView), const Offset(0, -2500));
    await asentar(t);
    expect(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_FilaCel').evaluate(), isNotEmpty);
    expect(t.takeException(), isNull);
    dir.deleteSync(recursive: true);
  });

  testWidgets('IA: ☰ → Pegar de la IA → pegar el código → se agregan; y el botón de «Nuevo gasto» abre lo mismo', (t) async {
    final (s, k, dir) = await abrirApp(t);
    final antes = s.entries.length;
    k.currentState!.abrirPanel();
    await asentar(t);
    await t.tap(find.text('Pegar de la IA').first);
    await asentar(t);
    const codigo = '{"registro":"gastos-jb","version":1,"movimientos":[{"tipo":"gasto","fecha":"2026-12-05","hora":"15:30","monto":3500,"descripcion":"Compra IA","categoria":"COMIDA"},{"tipo":"ingreso","fecha":"2026-12-04","monto":1000,"descripcion":"Cobro IA","categoria":"SUELDO"}]}';
    await t.enterText(find.byType(TextField).last, codigo);
    await asentar(t);
    expect(find.text('Compra IA'), findsOneWidget);
    await t.tap(find.text('Agregar 2 movimientos'));
    await asentar(t);
    expect(s.entries.length, antes + 2);
    expect(s.entries.any((e) => e['t'] == 'Compra IA' && e['hr'] == '15:30'), isTrue);
    await t.pump(const Duration(seconds: 8)); // (que termine el aviso con «Deshacer»)
    // pegar el mismo código otra vez: ya están, no se repiten
    abrirPegarIA(k.currentContext!, s);
    await asentar(t);
    await t.enterText(find.byType(TextField).last, codigo);
    await asentar(t);
    expect(find.textContaining('2 YA ESTABAN CARGADOS'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await asentar(t);
    expect(s.entries.length, antes + 2);
    // desde «Nuevo gasto»
    abrirMovimiento(k.currentContext!, s);
    await asentar(t);
    await t.tap(find.text('Pegar de la IA').last);
    await asentar(t);
    expect(find.text('Pegá el código que te dio la IA (el bloque que empieza con «{»).'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await asentar(t);
    dir.deleteSync(recursive: true);
  });
}
