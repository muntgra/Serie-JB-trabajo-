// CAPTURAS DE PANTALLA DE SERIE JB (para revisar a ojo): la pantalla general y las cuatro secciones
// adentro del marco, en la PC y en el celular (las dos con la fila «Serie JB» arriba del menú
// ☰), en oscuro y en claro. Con datos INVENTADOS. Se guardan solo con
// --update-goldens (lo hace la revisión automática y las sube a la rama «capturas-pruebas»).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/presupuestos/ui/estilo.dart' show MarcoVentana;
import 'package:serie_jb/serie/cambiar.dart';
import 'package:serie_jb/serie/secciones.dart';

import 'ayuda_serie.dart';

void main() {
  setUpAll(cargarFuentes);
  tearDown(() => forzarCelular = null);

  final errores = <String>[];
  Future<void> foto(WidgetTester t, String nombre) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
      await t.pump(const Duration(milliseconds: 120));
    }
    await t.pump(const Duration(milliseconds: 600));
    final e = t.takeException();
    if (e != null) errores.add('$nombre: ${e.toString().split('\n').first}');
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('../capturas/$nombre.png'));
  }

  Future<void> tam(WidgetTester t, Size s, [double dpr = 1]) async {
    t.view.physicalSize = s * dpr;
    t.view.devicePixelRatio = dpr;
    addTearDown(t.view.reset);
  }

  Future<void> asentar(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  tearDownAll(() => expect(errores, isEmpty, reason: errores.join('\n')));

  // dic 2026: «Para revisar» con un aviso DESPLEGADO y la papelera general, en la PC y en el celular
  for (final pc in [true, false]) {
    testWidgets('capturas avisos desplegados y papelera ${pc ? 'PC' : 'celular'}', (t) async {
      if (!autoUpdateGoldenFiles) return;
      forzarCelular = !pc;
      await tam(t, pc ? const Size(1600, 950) : const Size(400, 860), pc ? 1 : 2);
      final r = registroInventado('light'), g = gastosInventados('light'), e = presupuestosInventados('light');
      // algo borrado en cada sección, para la papelera
      r.borrarJornada(r.jornadas.keys.first);
      if (g.entries.isNotEmpty) g.borrarMovimiento('${g.entries.first['id']}');
      if (e.lista.isNotEmpty) e.eliminar(e.lista.first);
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio, modo: 'light', registro: r, gastos: g, editor: e));
      await asentar(t);
      final para = find.text('Para revisar');
      if (para.evaluate().isNotEmpty) {
        await t.scrollUntilVisible(para, 300, scrollable: find.byType(Scrollable).first);
        await asentar(t);
      }
      final fila = find.text('Cobro sin anotar en Gastos');
      if (fila.evaluate().isEmpty) {
        errores.add('${pc ? 'PC' : 'celular'}: no hay avisos para desplegar');
      } else {
        await foto(t, 'S20-${pc ? 'pc' : 'cel'}-avisos-compactos');
        await t.tap(fila.first);
        await asentar(t);
        await t.scrollUntilVisible(find.text('QUÉ HACE CADA BOTÓN').first, 200, scrollable: find.byType(Scrollable).first);
        await asentar(t);
        await foto(t, 'S21-${pc ? 'pc' : 'cel'}-aviso-desplegado');
      }
      final pap = find.text('Papelera');
      await t.scrollUntilVisible(pap.first, -300, scrollable: find.byType(Scrollable).first);
      await asentar(t);
      await t.tap(pap.first);
      await asentar(t);
      await foto(t, 'S22-${pc ? 'pc' : 'cel'}-papelera-general');
      // Contactos y Lugares (rediseño): la lista plegada y uno desplegado
      Navigator.of(t.element(find.text('Papelera general'))).pop();
      await asentar(t);
      for (final (n, nombre) in [(23, 'Contactos'), (25, 'Lugares frecuentes')]) {
        await t.scrollUntilVisible(find.text(nombre).first, -300, scrollable: find.byType(Scrollable).first);
        await asentar(t);
        await t.tap(find.text(nombre).first);
        await asentar(t);
        await foto(t, 'S$n-${pc ? 'pc' : 'cel'}-${nombre.split(' ').first.toLowerCase()}');
        final chev = find.descendant(of: find.byType(MarcoVentana), matching: find.byWidgetPredicate((w) => w is AnimatedRotation));
        if (chev.evaluate().isNotEmpty) {
          await t.tap(chev.first);
          await asentar(t);
          await foto(t, 'S${n + 1}-${pc ? 'pc' : 'cel'}-${nombre.split(' ').first.toLowerCase()}-abierto');
        }
        await t.tapAt(const Offset(4, 4));
        await asentar(t);
      }
      // (dic 2026) Contactos: el formulario con nombre, apellido y título o puesto
      await t.scrollUntilVisible(find.text('Contactos').first, -300, scrollable: find.byType(Scrollable).first);
      await asentar(t);
      await t.tap(find.text('Contactos').first);
      await asentar(t);
      await t.tap(find.descendant(of: find.byType(MarcoVentana), matching: find.text(pc ? 'Nuevo contacto' : 'Nuevo')));
      await asentar(t);
      final cs = find.descendant(of: find.byType(MarcoVentana), matching: find.byType(TextField));
      await t.enterText(cs.at(1), 'Walter');
      await t.enterText(cs.at(2), 'Inventado');
      await t.enterText(cs.at(3), 'Encargado');
      await asentar(t);
      await foto(t, 'S27-${pc ? 'pc' : 'cel'}-contacto-nuevo');
      await t.tapAt(const Offset(4, 4));
      await asentar(t);
      // Lugares: editar uno (esquina y entornos de Trabajo)
      await t.tap(find.text('Lugares frecuentes').first);
      await asentar(t);
      final chevL = find.descendant(of: find.byType(MarcoVentana), matching: find.byWidgetPredicate((w) => w is AnimatedRotation));
      if (chevL.evaluate().isNotEmpty) {
        await t.tap(chevL.first);
        await asentar(t);
        final editar = find.descendant(of: find.byType(MarcoVentana), matching: find.text('Editar'));
        await t.ensureVisible(editar.first);
        await asentar(t);
        await t.tap(editar.first);
        await asentar(t);
        await foto(t, 'S28-${pc ? 'pc' : 'cel'}-lugar-editar');
      }
      await t.tapAt(const Offset(4, 4));
      await asentar(t);
    });
  }

  for (final modo in ['dark', 'light']) {
    final m = modo == 'dark' ? 'oscuro' : 'claro';

    testWidgets('capturas PC $modo', (t) async {
      if (!autoUpdateGoldenFiles) return; // (solo en la revisión, con --update-goldens)
      forzarCelular = false;
      await tam(t, const Size(1600, 950));
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio, modo: modo));
      await asentar(t);
      await foto(t, 'S01-$m-pc-general');
      for (final (i, s) in [Seccion.trabajo, Seccion.gastos, Seccion.presupuestos, Seccion.calendario].indexed) {
        serie!.irA(s);
        await asentar(t);
        await foto(t, 'S0${i + 2}-$m-pc-${s.clave}');
        // el menú ☰ de la sección en la PC: arriba de todo, la fila «Serie JB» (como en el celular)
        final menu = find.byTooltip(switch (s) {
          Seccion.trabajo => 'Gestión y Entornos',
          Seccion.gastos => 'Menú',
          Seccion.calendario => 'Menú (Gestión y Datos)',
          _ => 'Menú (también arrastrando desde el borde izquierdo)',
        });
        if (menu.evaluate().isEmpty) {
          errores.add('${s.clave} PC $modo: no encontré el botón ☰');
          continue;
        }
        await t.tap(menu.first);
        await asentar(t);
        await foto(t, 'S0${i + 2}b-$m-pc-${s.clave}-menu');
        final fila = find.byType(CambiarSeccion);
        if (fila.evaluate().isEmpty) {
          errores.add('${s.clave} PC $modo: el menú no tiene la fila «Serie JB»');
          continue;
        }
        final destino = s == Seccion.calendario ? Seccion.trabajo : Seccion.values[s.index + 1];
        await t.tap(find.descendant(of: fila, matching: find.text(destino.corto)));
        await asentar(t);
        if (serie!.actual != destino) errores.add('${s.clave} PC $modo: la fila del menú no llevó a ${destino.clave}');
      }
      // ventana más chica (laptop)
      await tam(t, const Size(1280, 720));
      serie!.irA(Seccion.inicio);
      await asentar(t);
      await foto(t, 'S05-$m-pc-general-1280');
      serie!.irA(Seccion.gastos);
      await asentar(t);
      await foto(t, 'S06-$m-pc-gastos-1280');
    });

    testWidgets('capturas celular $modo', (t) async {
      if (!autoUpdateGoldenFiles) return;
      forzarCelular = true;
      await tam(t, const Size(412, 915), 2);
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio, modo: modo));
      await asentar(t);
      await foto(t, 'C01-$m-celular-general');
      await t.drag(find.byType(SingleChildScrollView).first, const Offset(0, -600));
      await asentar(t);
      await foto(t, 'C02-$m-celular-general-abajo');
      for (final (i, s) in [Seccion.trabajo, Seccion.gastos, Seccion.presupuestos, Seccion.calendario].indexed) {
        serie!.irA(s);
        await asentar(t);
        await foto(t, 'C0${3 + 2 * i}-$m-celular-${s.clave}');
        // el menú ☰ de la sección (arriba a la izquierda), con la fila «Serie JB»
        if (s == Seccion.calendario) {
          await t.tap(find.byTooltip('Menú').first);
        } else {
          await t.tapAt(s == Seccion.presupuestos ? const Offset(26, 28) : const Offset(30, 46));
        }
        await asentar(t);
        await foto(t, 'C0${4 + 2 * i}-$m-celular-${s.clave}-menu');
        if (find.byType(CambiarSeccion).evaluate().isEmpty) errores.add('${s.clave} $modo: no se abrió el menú con la fila «Serie JB»');
        // saltar desde la fila del menú a la pantalla general (cierra el menú)
        if (find.byType(CambiarSeccion).evaluate().isNotEmpty) {
          await t.tap(find.descendant(of: find.byType(CambiarSeccion), matching: find.text('Inicio')));
          await asentar(t);
          if (serie!.actual != Seccion.inicio) errores.add('${s.clave} $modo: la fila del menú no llevó a la pantalla general');
        }
      }
    });

    // Presupuestos en el celular, a fondo: el editor de un presupuesto (de arriba abajo), las
    // ventanas del menú (contactos, lugares, prompt de la IA). Para la auditoría de la interfaz.
    testWidgets('capturas Presupuestos celular $modo', (t) async {
      if (!autoUpdateGoldenFiles) return;
      forzarCelular = true;
      await tam(t, const Size(412, 915), 2);
      final ed = presupuestosInventados(modo);
      await t.pumpWidget(serieInventada(inicial: Seccion.presupuestos, modo: modo, editor: ed));
      await asentar(t);
      ed.abrirPresupuesto(ed.lista.first);
      await asentar(t);
      await foto(t, 'P01-$m-presupuesto');
      for (var k = 2; k <= 6; k++) {
        await t.dragFrom(const Offset(206, 650), const Offset(0, -560));
        await asentar(t);
        await foto(t, 'P0$k-$m-presupuesto');
      }
      for (final pestana in ['Vista previa', 'Hoja', 'Ver']) {
        if (find.text(pestana).evaluate().isNotEmpty) {
          await t.tap(find.text(pestana).first);
          await asentar(t);
          await foto(t, 'P07-$m-presupuesto-vista');
          break;
        }
      }
      ed.cerrar();
      await asentar(t);
      for (final (i, item) in ['Contactos frecuentes', 'Lugares frecuentes', 'Prompt para la IA'].indexed) {
        await t.tapAt(const Offset(26, 28));
        await asentar(t);
        final f = find.text(item, skipOffstage: false);
        if (f.evaluate().isEmpty) {
          errores.add('presupuestos $modo: no está «$item» en el menú');
          continue;
        }
        await t.ensureVisible(f.first);
        await asentar(t);
        await t.tap(f.first);
        await asentar(t);
        await foto(t, 'P${(8 + i).toString().padLeft(2, '0')}-$m-${['contactos', 'lugares', 'prompt'][i]}');
        await t.binding.handlePopRoute();
        await asentar(t);
      }
    });
  }
}
