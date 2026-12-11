// LA INTRO DE SERIE JB: cuadros quietos (para mirarlos en las capturas) y que se adelanta con un
// toque o una tecla y avisa al terminar.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/serie/intro_serie.dart';

import 'ayuda_serie.dart';

Widget _app(Widget w) => MaterialApp(debugShowCheckedModeBanner: false, home: Scaffold(body: w));

void main() {
  setUpAll(cargarFuentes);

  testWidgets('dura 4 segundos y termina sola', (t) async {
    var listo = false;
    await t.pumpWidget(_app(IntroSerie(oscuro: true, alTerminar: () => listo = true)));
    // (cada cuadro avanza como mucho 1/30 s: se avanza de a 33 ms, como una pantalla de verdad)
    for (var i = 0; i < 90; i++) {
      await t.pump(const Duration(milliseconds: 33));
    }
    expect(listo, isFalse, reason: 'a los 3 s todavía no terminó');
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 33));
    }
    expect(listo, isTrue);
  });

  testWidgets('un toque la adelanta (en menos de medio segundo)', (t) async {
    var listo = false;
    await t.pumpWidget(_app(IntroSerie(oscuro: false, alTerminar: () => listo = true)));
    await t.pump(const Duration(milliseconds: 500));
    await t.tapAt(const Offset(200, 200));
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 33));
    }
    expect(listo, isTrue);
  });

  testWidgets('una tecla la adelanta', (t) async {
    var listo = false;
    await t.pumpWidget(_app(IntroSerie(oscuro: true, alTerminar: () => listo = true)));
    await t.pump(const Duration(milliseconds: 300));
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 33));
    }
    expect(listo, isTrue);
  });

  for (final (nombre, tam, dpr) in [('pc', const Size(1600, 950), 1.0), ('cel', const Size(412, 915), 2.0)]) {
    for (final oscuro in [true, false]) {
      testWidgets('intro $nombre ${oscuro ? 'oscuro' : 'claro'} cuadro por cuadro', (t) async {
        if (!autoUpdateGoldenFiles) return; // (solo en la revisión, con --update-goldens)
        t.view.physicalSize = tam * dpr;
        t.view.devicePixelRatio = dpr;
        addTearDown(t.view.reset);
        const momentos = [0.08, 0.2, 0.32, 0.44, 0.52, 0.6, 0.68, 0.76, 0.84, 0.94];
        for (final (i, f) in momentos.indexed) {
          await t.pumpWidget(_app(IntroSerie(key: ValueKey(f), oscuro: oscuro, fijo: f, alTerminar: () {})));
          await t.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
          await t.pump();
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('../capturas/intro-serie-$nombre-${oscuro ? 'oscuro' : 'claro'}-${i.toString().padLeft(2, '0')}.png'));
        }
      });
    }
  }
}
