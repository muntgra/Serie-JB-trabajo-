// PRUEBAS DE LA PANTALLA: la LISTA (buscar, filtrar, abrir, eliminar con deshacer, Esc y «atrás»
// vuelven), el EDITOR (escribir actualiza la vista previa y el total; un clic en un dato de la
// vista previa lleva a su campo; sugerencias de clientes e ítems), el PDF en la carpeta elegida,
// importar (archivos sueltos, respaldo) y el celular. Solo datos inventados.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/presupuesto.dart';
import 'package:serie_jb/presupuestos/ui/acciones.dart';
import 'package:serie_jb/presupuestos/ui/hoja_vista.dart';
import 'package:serie_jb/presupuestos/ui/estilo.dart' show MarcoVentana;
import 'package:serie_jb/presupuestos/ui/frecuentes_ui.dart';
import 'package:serie_jb/presupuestos/ui/inicio.dart';

import 'ayuda.dart';

void main() {
  Future<void> pc(WidgetTester t) async {
    t.view.physicalSize = const Size(1600, 950);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  testWidgets('primera vez → nuevo → escribir actualiza la vista previa y el total → volver', (t) async {
    await pc(t);
    final ed = Editor()..modoTema = 'light';
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(app(ed, k));
    await t.pumpAndSettle();
    expect(find.text('Todavía no hay presupuestos'), findsOneWidget);
    await t.tap(find.text('Nuevo presupuesto').first);
    await t.pumpAndSettle();
    expect(ed.actual, isNotNull);
    // nombre del cliente
    final nombre = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Ej: Marta Gómez');
    await t.enterText(nombre, 'Clienta Inventada');
    await t.pump();
    expect(find.descendant(of: find.byType(HojaVista), matching: find.textContaining('Clienta Inventada')), findsOneWidget);
    // atajo «Mano de obra» + precio
    await t.ensureVisible(find.text('+ Mano de obra'));
    await t.pumpAndSettle();
    await t.tap(find.text('+ Mano de obra'));
    await t.pumpAndSettle();
    expect(ed.p.items.first.desc, 'Mano de obra');
    final precio = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == '0');
    await t.enterText(precio.first, '50000');
    await t.pump();
    expect(ed.p.total, 50000);
    expect(find.text(r'$50.000'), findsWidgets);
    // Enter en el precio del último ítem → agrega otro
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(ed.p.items, hasLength(2));
    // al salir del precio, queda con puntos de miles
    expect(ed.p.items.first.price, '50.000');
    // ← Presupuestos: vuelve a la lista, y el presupuesto está ahí
    await t.tap(find.text('Presupuestos'));
    await t.pumpAndSettle();
    expect(ed.actual, isNull);
    expect(ed.lista, hasLength(1));
    expect(find.text('Presupuesto para Clienta Inventada'), findsOneWidget);
    expect(find.text(r'$50.000'), findsWidgets);
    // uno nuevo que se cierra sin escribirle nada no queda
    await t.tap(find.text('Nuevo presupuesto').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Presupuestos'));
    await t.pumpAndSettle();
    expect(ed.lista, hasLength(1));
    expect(t.takeException(), isNull);
    ed.dispose();
  });

  testWidgets('lista: buscar, filtrar, abrir, y Esc vuelve con el filtro intacto', (t) async {
    await pc(t);
    final ed = baseDeEjemplo();
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(app(ed, k));
    await t.pumpAndSettle();
    expect(find.text('Instalación de tira LED en la cocina'), findsOneWidget);
    expect(find.text('Esperando respuesta'), findsOneWidget);
    // buscar (sin tildes ni mayúsculas)
    final buscar = find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').startsWith('Buscar'));
    await t.enterText(buscar, 'SIEMPREVIVA');
    await t.pumpAndSettle();
    expect(find.text('Cambio de tablero y disyuntor'), findsOneWidget);
    expect(find.text('Revisión de cortocircuito'), findsOneWidget);
    expect(find.text('Iluminación del patio'), findsNothing);
    await t.enterText(buscar, 'nada que ver con nada');
    await t.pumpAndSettle();
    expect(find.textContaining('Nada coincide'), findsOneWidget);
    await t.enterText(buscar, '');
    await t.pumpAndSettle();
    // filtro por estado
    await t.tap(find.text('Terminado').first);
    await t.pumpAndSettle();
    expect(find.text('Iluminación del patio'), findsNothing);
    expect(find.text('Recableado completo del departamento'), findsOneWidget);
    // abrir uno
    await t.tap(find.text('Recableado completo del departamento'));
    await t.pumpAndSettle();
    expect(ed.actual?.job['title'], 'Recableado completo del departamento');
    expect(find.byType(HojaVista), findsOneWidget);
    // Esc vuelve a la lista, con el filtro como estaba
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(ed.actual, isNull);
    expect(find.text('Iluminación del patio'), findsNothing);
    expect(find.text('Recableado completo del departamento'), findsOneWidget);
    // cambiar el estado desde la lista
    final x = ed.lista.firstWhere((x) => x.job['title'] == 'Recableado completo del departamento');
    ed.cambiarEstado(x, 'aceptado');
    await t.pumpAndSettle();
    expect(find.text('Recableado completo del departamento'), findsNothing); // ya no es «Terminado»
    expect(t.takeException(), isNull);
    ed.dispose();
  });

  testWidgets('eliminar desde la lista va a la papelera y se puede deshacer', (t) async {
    await pc(t);
    final ed = baseDeEjemplo();
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(app(ed, k));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Más acciones').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Eliminar'));
    await t.pumpAndSettle();
    expect(ed.lista, hasLength(8));
    expect(ed.enPapelera, 1);
    expect(find.text('Deshacer'), findsOneWidget);
    await t.tap(find.text('Deshacer'));
    await t.pumpAndSettle();
    expect(ed.lista, hasLength(9));
    expect(ed.enPapelera, 0);
    await t.pump(const Duration(seconds: 8));
    ed.dispose();
  });

  testWidgets('clic en un dato de la vista previa → su campo, con foco', (t) async {
    await pc(t);
    final ed = ejemploAbierto();
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(app(ed, k));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(HojaVista), matching: find.text(r'$37.000')));
    await t.pumpAndSettle();
    final foco = FocusManager.instance.primaryFocus;
    final campo = foco?.context?.findAncestorWidgetOfExactType<TextField>();
    expect(campo?.controller?.text, '18.500');
    // dato de Mis datos (cerrado): se abre solo
    await t.tap(find.descendant(of: find.byType(HojaVista), matching: find.textContaining('ejemplo@correo.com')));
    await t.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<TextField>()?.controller?.text, 'ejemplo@correo.com');
    await t.pump(const Duration(seconds: 3));
    ed.dispose();
  });

  testWidgets('sugerencias: un cliente ya usado completa sus datos; un ítem trae su último precio', (t) async {
    await pc(t);
    final ed = baseDeEjemplo();
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(app(ed, k));
    await t.pumpAndSettle();
    await t.tap(find.text('Nuevo presupuesto').first);
    await t.pumpAndSettle();
    final nombre = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Ej: Marta Gómez');
    await t.enterText(nombre, 'clienta');
    await t.pumpAndSettle();
    expect(find.text('YA USADO'), findsOneWidget);
    await t.tap(find.text('Clienta Inventada'));
    await t.pumpAndSettle();
    expect(ed.p.client['name'], 'Clienta Inventada');
    expect(ed.p.client['address'], 'Calle Falsa 123 4B');
    expect(find.widgetWithText(TextField, 'Calle Falsa 123 4B'), findsOneWidget);
    expect(ed.p.client['phone'], '11 2222-3333');
    expect(ed.p.client['mapLink'], contains('maps.google.com'));
    // ítem: «mano» → «Mano de obra» con su último precio
    final desc = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Descripción (material, mano de obra, viático...)');
    await t.ensureVisible(desc.first);
    await t.pumpAndSettle();
    await t.enterText(desc.first, 'mano');
    await t.pumpAndSettle();
    await t.tap(find.text('Mano de obra'));
    await t.pumpAndSettle();
    expect(ed.p.items.first.desc, 'Mano de obra');
    expect(ed.p.items.first.price, '85.000');
    expect(t.takeException(), isNull);
    ed.dispose();
  });

  testWidgets('botones Atrás / Adelante del mouse: cierran lo de encima, vuelven a la lista y reabren', (t) async {
    await pc(t);
    final ed = baseDeEjemplo();
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(app(ed, k));
    await t.pumpAndSettle();
    Future<void> boton(int b) async {
      final g = await t.createGesture(kind: PointerDeviceKind.mouse, buttons: b);
      await g.down(const Offset(800, 500));
      await g.up();
      await t.pumpAndSettle();
      // (dos pulsaciones a menos de 350 ms se toman como una repetida: navegacion.dart usa la hora real)
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 400)));
    }

    await t.tap(find.text('Instalación de tira LED en la cocina'));
    await t.pumpAndSettle();
    final id = ed.actual!.id;
    // el menú ☰ abierto: Atrás primero lo cierra
    k.currentState!.abrirMenu();
    await t.pumpAndSettle();
    await boton(kBackMouseButton);
    expect(ed.actual?.id, id);
    // Atrás → la lista; Adelante → el mismo presupuesto
    await boton(kBackMouseButton);
    expect(ed.actual, isNull);
    await boton(kForwardMouseButton);
    expect(ed.actual?.id, id);
    // una ventana encima: Atrás la cierra, Adelante no hace nada
    abrirContactos(k.currentContext!, ed);
    await t.pumpAndSettle();
    await boton(kForwardMouseButton);
    expect(find.byType(MarcoVentana), findsOneWidget);
    await boton(kBackMouseButton);
    expect(find.byType(MarcoVentana), findsNothing);
    expect(ed.actual?.id, id);
    // en la lista, con un filtro puesto: Atrás lo limpia
    await boton(kBackMouseButton);
    k.currentState!.filtro.ponerEstado('pausado');
    await t.pumpAndSettle();
    expect(find.text('Cambio de luminarias del pasillo'), findsOneWidget);
    expect(find.text('Instalación de tira LED en la cocina'), findsNothing);
    await boton(kBackMouseButton);
    expect(k.currentState!.filtro.estado, 'todos');
    // Alt + ← / → hacen lo mismo
    await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await t.pumpAndSettle();
    expect(ed.actual?.id, id);
    expect(t.takeException(), isNull);
    ed.dispose();
  });

  testWidgets('dirección: los lugares frecuentes completan calle, altura y link', (t) async {
    await pc(t);
    final ed = baseDeEjemplo();
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(app(ed, k));
    await t.pumpAndSettle();
    await t.tap(find.text('Nuevo presupuesto').first);
    await t.pumpAndSettle();
    final dir = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Ej: Ecuador 1460 15G');
    await t.enterText(dir, 'siempre');
    await t.pumpAndSettle();
    await t.tap(find.text('Avenida Siempreviva 742'));
    await t.pumpAndSettle();
    expect(ed.p.client['address'], 'Avenida Siempreviva 742');
    expect(ed.p.client['mapLink'], contains('maps.google.com'));
    // con la dirección escrita, el cliente de ese lugar sale primero
    final nombre = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Ej: Marta Gómez');
    await t.enterText(nombre, 'cli');
    await t.pumpAndSettle();
    final yCliente = t.getTopLeft(find.text('Cliente de Prueba').last).dy;
    final yClienta = t.getTopLeft(find.text('Clienta Inventada').last).dy;
    expect(yCliente, lessThan(yClienta));
    expect(t.takeException(), isNull);
    ed.dispose();
  });

  testWidgets('contactos frecuentes: agregar a mano, buscar y «Ver sus presupuestos»', (t) async {
    await pc(t);
    final ed = baseDeEjemplo();
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(app(ed, k));
    await t.pumpAndSettle();
    abrirContactos(k.currentContext!, ed, alVerPresupuestos: k.currentState!.verPresupuestos);
    await t.pumpAndSettle();
    expect(find.text('Señor de Mentira'), findsOneWidget);
    await t.tap(find.text('Nuevo contacto'));
    await t.pumpAndSettle();
    // (el primero es el buscador, arriba; después el formulario del contacto nuevo)
    final campos = find.descendant(of: find.byType(MarcoVentana), matching: find.byType(TextField));
    // (nombre, apellido y título o puesto, cada uno en su campo; después el teléfono)
    await t.enterText(campos.at(1), 'Persona');
    await t.enterText(campos.at(2), 'Nueva');
    await t.enterText(campos.at(4), '11 5555-0000');
    // (cada dirección es una ficha: detalle, calle, altura, depto y link de Maps)
    await t.enterText(campos.at(8), 'Oficina');
    await t.enterText(campos.at(9), 'Calle Nueva');
    await t.enterText(campos.at(10), '50');
    await t.enterText(campos.at(11), '3C');
    await t.enterText(campos.at(12), 'https://maps.app.goo.gl/inventado');
    await t.pumpAndSettle();
    expect(find.textContaining('queda también en tus lugares frecuentes, con este link'), findsOneWidget);
    await t.ensureVisible(find.text('Guardar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    final nueva = ed.contactos.firstWhere((c) => c.nombre == 'Persona Nueva');
    expect(nueva.apellido, 'Nueva');
    expect(nueva.direcciones.single.texto, 'Calle Nueva 50 3C');
    expect(nueva.direcciones.single.detalle, 'Oficina');
    expect(ed.lugarDe('calle nueva', '50')?.link, 'https://maps.app.goo.gl/inventado', reason: 'la dirección nueva queda como lugar CON su link');
    // queda desplegado: el detalle adelante de la dirección y los botones grandes
    expect(find.text('Oficina:'), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget);
    expect(find.text('Editar'), findsOneWidget);
    // buscar
    await t.enterText(find.descendant(of: find.byType(MarcoVentana), matching: find.byType(TextField)).first, 'mentira');
    await t.pumpAndSettle();
    expect(find.text('Clienta Inventada'), findsNothing);
    // plegado muestra lo justo; tocándolo se despliega con «Ver sus presupuestos»
    expect(find.textContaining('Ver sus presupuestos'), findsNothing);
    await t.tap(find.text('Señor de Mentira'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.textContaining('Ver sus presupuestos'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Ver sus presupuestos'));
    await t.pumpAndSettle();
    expect(find.byType(MarcoVentana), findsNothing);
    expect(k.currentState!.filtro.buscar.text, 'Señor de Mentira');
    expect(find.text('Colocación de ventilador de techo'), findsOneWidget);
    expect(find.text('Instalación de tira LED en la cocina'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 4)); // (el aviso «Contacto agregado» se va solo)
    ed.dispose();
  });

  testWidgets('PDF en la carpeta elegida, con una carpeta por presupuesto, y «Marcar como enviado»', (t) async {
    await pc(t);
    final dir = Directory.systemTemp.createTempSync('presu_dest_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final ed = ejemploAbierto()
      ..carpetaDestino = dir.path
      ..subcarpeta = true;
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(app(ed, k));
    await t.pumpAndSettle();
    expect(ed.p.estado, 'borrador');
    await t.runAsync(() => descargarPdf(k.currentContext!, ed));
    await t.pump();
    final sub = Directory('${dir.path}${Platform.pathSeparator}${ed.p.nombreJson}');
    expect(sub.existsSync(), isTrue);
    expect(sub.listSync().map((f) => f.path.split(Platform.pathSeparator).last).toList(), ['${ed.p.nombrePdf}.pdf']);
    expect(ed.p.pdf, greaterThan(0));
    expect(find.text('Marcar como enviado'), findsOneWidget);
    await t.tap(find.text('Marcar como enviado'));
    await t.pump();
    expect(ed.p.estado, 'enviado');
    // carpeta elegida que ya no existe (Drive cerrado): avisa y no inventa carpetas
    ed.carpetaDestino = '${dir.path}${Platform.pathSeparator}no-existe';
    final f = descargarPdf(k.currentContext!, ed);
    await t.pumpAndSettle();
    expect(find.text('No encuentro la carpeta elegida'), findsOneWidget);
    expect(Directory(ed.carpetaDestino!).existsSync(), isFalse);
    await t.tap(find.text('Aceptar'));
    await t.pumpAndSettle();
    expect(await f, isFalse);
    await t.pump(const Duration(seconds: 8));
    ed.dispose();
  });

  testWidgets('importar: varios .json sueltos y un respaldo; un respaldo solo pregunta', (t) async {
    await pc(t);
    final dir = Directory.systemTemp.createTempSync('presu_imp_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final suelto = File('${dir.path}/suelto.json')..writeAsStringSync(File('test/presupuestos/datos/ejemplo.json').readAsStringSync());
    final otra = baseDeEjemplo();
    final resp = File('${dir.path}/respaldo.json')..writeAsStringSync(otra.respaldoTexto());
    final ed = Editor()..modoTema = 'light';
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(app(ed, k));
    await t.pumpAndSettle();
    elegirArchivos = ({List<XTypeGroup>? acceptedTypeGroups, String? confirmButtonText, String? initialDirectory}) async => [XFile(suelto.path), XFile(resp.path)];
    addTearDown(() => elegirArchivos = openFiles);
    await t.runAsync(() => importar(k.currentContext!, ed));
    await t.pumpAndSettle();
    expect(ed.lista, hasLength(10));
    // el mismo archivo otra vez: no se duplica nada
    await t.runAsync(() => importar(k.currentContext!, ed));
    await t.pumpAndSettle();
    expect(ed.lista, hasLength(10));
    await t.pump(const Duration(seconds: 4));
    // un respaldo solo: pregunta Sumar / Reemplazar
    final l = Lectura();
    leerContenido(l, (Editor()..sumar([Presupuesto.nuevo()..job['title'] = 'Del respaldo'])).respaldoTexto());
    final fut = aplicarLectura(k.currentContext!, ed, l);
    await t.pumpAndSettle();
    expect(find.text('Importar respaldo'), findsOneWidget);
    await t.tap(find.text('Sumar a lo que tengo'));
    await t.pumpAndSettle();
    await fut;
    expect(ed.lista, hasLength(11));
    await t.pump(const Duration(seconds: 4));
    otra.dispose();
    ed.dispose();
  });

  testWidgets('celular: lista con «Nuevo», abrir, barra de total y «atrás» vuelve', (t) async {
    t.view.physicalSize = const Size(412 * 2.6, 915 * 2.6);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final ed = baseDeEjemplo();
    final k = GlobalKey<InicioState>();
    await t.pumpWidget(app(ed, k));
    await t.pumpAndSettle();
    expect(find.text('Nuevo'), findsOneWidget);
    await t.tap(find.text('Instalación de tira LED en la cocina'));
    await t.pumpAndSettle();
    expect(ed.actual, isNotNull);
    expect(find.text('Ver cómo queda ↓'), findsOneWidget);
    await t.tap(find.text('Ver cómo queda ↓'));
    await t.pumpAndSettle();
    expect(find.byType(HojaVista).hitTestable(), findsOneWidget);
    // «atrás» con el menú abierto: primero cierra el menú (el presupuesto sigue abierto)
    k.currentState!.abrirMenu();
    await t.pumpAndSettle();
    expect(find.text('Presupuestos JB'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Presupuestos JB'), findsNothing);
    expect(ed.actual, isNotNull);
    // «atrás» del celular: vuelve a la lista (no cierra la app)
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(ed.actual, isNull);
    expect(find.text('Nuevo'), findsOneWidget);
    expect(t.takeException(), isNull);
    ed.dispose();
  });
}
