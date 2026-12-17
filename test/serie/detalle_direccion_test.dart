// PRUEBAS DEL DETALLE DE CADA DIRECCIÓN DE UN CONTACTO («Oficina», «Casa») y de que viaja igual
// entre Registro de Trabajo ('label') y Presupuestos (Direccion.detalle). Datos INVENTADOS.
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/frecuentes.dart';
import 'package:serie_jb/serie/frecuentes_serie.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';

Registro _registro() => Registro()
  ..cargar({
    'type': 'boccanera_backup_v2',
    'jobs': [],
    'locations': [],
    'contacts': [
      {
        'name': 'Administración Inventada',
        'phone': '11 0000-0010',
        'description': '',
        'addresses': [
          {'street': 'Calle Ficticia', 'altura': '10', 'label': 'Oficina'},
          {'street': 'Avenida Imaginaria', 'altura': '20'},
        ],
      },
    ],
  });

void main() {
  test('Direccion guarda y lee su detalle (y no lo escribe si está vacío)', () {
    final d = Direccion(calle: 'Calle Ficticia', altura: '10', depto: '2A', detalle: 'Casa');
    final j = d.toJson();
    expect(j['detalle'], 'Casa');
    expect(Direccion(calle: 'X', altura: '1').toJson().containsKey('detalle'), isFalse);
    final c = Contacto.leer(Contacto(nombre: 'Alguien', direcciones: [d]).toJson())!;
    expect(c.direcciones.single.detalle, 'Casa');
    expect(c.direcciones.single.depto, '2A');
  });

  test('Trabajo conserva el label al leer', () {
    final r = _registro();
    final ds = r.direccionesContacto(r.contactos.first);
    expect(ds.first['label'], 'Oficina');
    expect(ds.last.containsKey('label'), isFalse);
  });

  test('el detalle pasa de Trabajo a Presupuestos y vuelve', () {
    final r = _registro(), e = Editor();
    final f = FrecuentesSerie(registro: r, editor: e)..iniciar();
    addTearDown(f.dispose);
    final c = e.contactos.firstWhere((x) => x.nombre == 'Administración Inventada');
    expect(c.direcciones.firstWhere((d) => d.calle == 'Calle Ficticia').detalle, 'Oficina');
    // se agrega «Casa» en Presupuestos → aparece en Trabajo
    c.direcciones.firstWhere((d) => d.calle == 'Avenida Imaginaria').detalle = 'Casa';
    e.guardarContacto(c);
    final t = r.direccionesContacto(r.contactoPorNombre('Administración Inventada')!);
    expect(t.firstWhere((d) => d['street'] == 'Avenida Imaginaria')['label'], 'Casa');
    expect(t.firstWhere((d) => d['street'] == 'Calle Ficticia')['label'], 'Oficina');
  });
}
