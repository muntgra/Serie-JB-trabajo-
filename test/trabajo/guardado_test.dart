// Guardado de archivos que elige Javier (respaldo .json y PDF): el nombre del respaldo lleva solo
// mes y año, para que al guardarlo en la misma carpeta Windows ofrezca reemplazar el del mes.
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/trabajo/datos/util.dart';
import 'package:serie_jb/trabajo/ui/acciones.dart';

void main() {
  test('el respaldo se llama por mes y año (sin el día)', () {
    final n = nombreRespaldo();
    expect(n, 'Respaldo_Agenda_Boccanera_${fechaISO().substring(0, 7)}.json');
    expect(RegExp(r'^Respaldo_Agenda_Boccanera_\d{4}-\d{2}\.json$').hasMatch(n), isTrue);
  });

}
