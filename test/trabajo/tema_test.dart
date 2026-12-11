// Tema: Automático va SEGÚN LA HORA (claro de 7:00 a 18:59, oscuro de 19:00 a 6:59), igual que
// Música JB, sin importar el tema de Windows o del celular. Claro y Oscuro son fijos.
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';

void main() {
  test('Automático: claro de día, oscuro de noche', () {
    DateTime h(int hora, [int min = 0]) => DateTime(2026, 12, 5, hora, min);
    expect(Registro.temaOscuro('auto', h(15)), isFalse); // 3 de la tarde
    expect(Registro.temaOscuro('auto', h(7)), isFalse);
    expect(Registro.temaOscuro('auto', h(18, 59)), isFalse);
    expect(Registro.temaOscuro('auto', h(19)), isTrue);
    expect(Registro.temaOscuro('auto', h(23, 30)), isTrue);
    expect(Registro.temaOscuro('auto', h(0)), isTrue);
    expect(Registro.temaOscuro('auto', h(6, 59)), isTrue);
  });

  test('Claro y Oscuro no dependen de la hora', () {
    for (final hora in [0, 6, 7, 12, 18, 19, 23]) {
      final d = DateTime(2026, 12, 5, hora);
      expect(Registro.temaOscuro('light', d), isFalse);
      expect(Registro.temaOscuro('dark', d), isTrue);
    }
  });

  test('un registro nuevo arranca en Automático', () {
    expect(Registro().modoTema, 'auto');
  });
}
