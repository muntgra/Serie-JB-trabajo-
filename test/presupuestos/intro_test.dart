// LA INTRO ANIMADA, CUADRO POR CUADRO (para mirarla a ojo y armar la vista previa animada): PC
// y celular, en oscuro y en claro. Solo con --update-goldens (la revisión automática). Además, en
// cualquier corrida: que dure lo que tiene que durar y que un toque la adelante.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/presupuestos/app.dart' show temaPresupuestos;
import 'package:serie_jb/presupuestos/ui/intro.dart';

Future<void> _fuentes() async {
  final inter = FontLoader('Inter');
  for (final w in [400, 500, 600, 700, 800]) {
    inter.addFont(rootBundle.load('assets/fuentes/Inter-$w.ttf'));
  }
  await inter.load();
}

Widget _app(Widget w, bool oscuro) => MaterialApp(debugShowCheckedModeBanner: false, theme: temaPresupuestos(oscuro ? Brightness.dark : Brightness.light), home: Scaffold(body: w));

void main() {
  setUpAll(_fuentes);

  testWidgets('la intro termina sola (PC) y un toque la adelanta (celular)', (t) async {
    var fin = 0;
    await t.pumpWidget(_app(IntroVista(celular: false, alTerminar: () => fin++), true));
    for (var i = 0; i < 120; i++) {
      await t.pump(const Duration(milliseconds: 33));
    }
    expect(fin, 1);
    var fin2 = 0;
    await t.pumpWidget(_app(IntroVista(key: UniqueKey(), celular: true, alTerminar: () => fin2++), false));
    await t.pump(const Duration(milliseconds: 33));
    await t.pump(const Duration(milliseconds: 300));
    await t.tapAt(const Offset(200, 300));
    for (var i = 0; i < 14; i++) {
      await t.pump(const Duration(milliseconds: 33));
    }
    expect(fin2, 1);
  });

  for (final (nombre, cel, ancho, alto, dpr, oscuro, cuadros) in [
    ('pc-oscuro', false, 1600.0, 900.0, 1.0, true, 30),
    ('cel-oscuro', true, 412.0, 915.0, 2.0, true, 28),
    ('pc-claro', false, 1600.0, 900.0, 1.0, false, 6),
    ('cel-claro', true, 412.0, 915.0, 2.0, false, 6),
  ]) {
    testWidgets('intro $nombre cuadro por cuadro', (t) async {
      if (!autoUpdateGoldenFiles) return; // (solo en la revisión, con --update-goldens)
      t.view.physicalSize = Size(ancho * dpr, alto * dpr);
      t.view.devicePixelRatio = dpr;
      addTearDown(t.view.reset);
      for (var i = 0; i < cuadros; i++) {
        final f = i / (cuadros - 1) * 0.9;
        await t.pumpWidget(_app(IntroVista(key: ValueKey('$nombre$i'), celular: cel, fijo: f, alTerminar: () {}), oscuro));
        await t.pump();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('capturas/intro-$nombre-${i.toString().padLeft(2, '0')}.png'));
      }
    });
  }
}
