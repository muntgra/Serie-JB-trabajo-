// CALENDARIO · «Cómo llegar» (lib/calendario/ui/evento.dart, linkMapa): el link guardado solo se
// abre si es una página web. Un link «file:» o de otro tipo (que podría llegar del celular, de un
// respaldo o de «Pegar de la IA») NUNCA se abre: se busca la dirección en Google Maps. Datos INVENTADOS.
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/calendario/ui/evento.dart';

void main() {
  test('un link web guardado se usa tal cual', () {
    expect(linkMapa('Calle Inventada', '100', link: 'https://maps.app.goo.gl/abc'), 'https://maps.app.goo.gl/abc');
    expect(linkMapa('Calle Inventada', '100', link: ' HTTP://ejemplo.com/x '), 'HTTP://ejemplo.com/x');
  });

  test('un link que no es web no se abre: se busca la dirección', () {
    for (final malo in ['file:///C:/Windows/System32/calc.exe', 'ms-settings:', 'javascript:alert(1)', 'C:\\programa.exe']) {
      final u = linkMapa('Calle Inventada', '100', link: malo);
      expect(u, startsWith('https://www.google.com/maps/search/'), reason: malo);
      expect(u, isNot(contains('calc.exe')));
    }
  });

  test('sin link, búsqueda de la dirección', () {
    expect(linkMapa('Calle Inventada', '100'), contains(Uri.encodeComponent('Calle Inventada 100')));
  });
}
