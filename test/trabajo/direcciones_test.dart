// PRUEBAS DE LAS DIRECCIONES DE LOS CONTACTOS (calle y altura por separado, varias por contacto)
// y de su relación con los Lugares Frecuentes. Datos INVENTADOS.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/trabajo/datos/almacen.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';
import 'package:serie_jb/trabajo/datos/respaldo.dart';
import 'package:serie_jb/trabajo/datos/util.dart';
import 'package:serie_jb/trabajo/ui/acciones.dart' show decodificarTexto;

void main() {
  Map<String, dynamic> datos() => {
        'type': 'boccanera_backup_v2',
        'jobs': [],
        'locations': [
          {'name': 'Av. Siempreviva', 'name2': '', 'altura': '742', 'link': 'https://maps.app.goo.gl/x', 'description': '', 'profiles': []},
          {'name': 'Rivadavia', 'name2': '', 'altura': '1200', 'link': '', 'description': '', 'profiles': []},
        ],
        'contacts': [
          {'name': '(ENCARGADO) Homero', 'phone': '11 1111-1111', 'description': '', 'place': 'Av. Siempreviva 742'},
          {'name': '(ADMINISTRADOR) Burns', 'phone': '', 'description': '', 'addresses': [{'street': 'Rivadavia', 'altura': '1200'}, {'street': 'Siempreviva', 'altura': '742'}]},
          {'name': 'Edificio sin número', 'phone': '', 'description': '', 'place': 'Torre Norte'},
          {'name': 'Compañero', 'phone': '', 'description': ''},
        ],
      };
  Registro abrir() => Registro()..cargar(datos());

  test('los contactos de antes («Av. Siempreviva 742») quedan con la calle y la altura separadas', () {
    final r = abrir();
    expect(r.direccionesContacto(r.contactoPorNombre('(ENCARGADO) Homero')!), [
      {'street': 'Av. Siempreviva', 'altura': '742'},
    ]);
    expect(r.direccionesContacto(r.contactoPorNombre('Edificio sin número')!), [
      {'street': 'Torre Norte', 'altura': ''},
    ]);
    expect(r.direccionesContacto(r.contactoPorNombre('Compañero')!), isEmpty);
    // 'place' sigue (para una versión vieja de la app), igual que antes
    expect(r.contactoPorNombre('(ENCARGADO) Homero')!['place'], 'Av. Siempreviva 742');
    // sin número al final y sin lugar frecuente: se corta igual
    expect(direccionesDe({'place': 'Uriburu 1517'}), [
      {'street': 'Uriburu', 'altura': '1517'},
    ]);
  });

  test('un lugar sabe sus contactos (sin importar «Av.», mayúsculas ni tildes); varios por contacto', () {
    final r = abrir();
    final aca = r.contactosEn('Av. Siempreviva', '742').map((c) => c['name']).toList();
    expect(aca, ['(ENCARGADO) Homero', '(ADMINISTRADOR) Burns']);
    expect(r.contactosEn('RIVADAVIA', '1200').map((c) => c['name']), ['(ADMINISTRADOR) Burns']);
    expect(r.contactosEn('Rivadavia', '1201'), isEmpty, reason: 'otra altura es otro lugar');
    expect(r.lugarDe('siempreviva', '742')?['link'], 'https://maps.app.goo.gl/x');
  });

  test('guardar un contacto con varias direcciones; corregir la altura de un lugar arrastra a sus contactos', () {
    final r = abrir();
    final i = r.contactos.indexWhere((c) => c['name'] == 'Compañero');
    expect(r.guardarContacto(i, nombre: 'Compañero', telefono: '', descripcion: '', direcciones: [
      {'street': ' Rivadavia ', 'altura': '1200'},
      {'street': '', 'altura': ''},
      {'street': 'rivadavia', 'altura': '1200'}, // repetida: queda una
      {'street': 'Corrientes', 'altura': '348'},
    ]), isNull);
    expect(r.direccionesContacto(r.contactos[i]), [
      {'street': 'Rivadavia', 'altura': '1200'},
      {'street': 'Corrientes', 'altura': '348'},
    ]);
    expect(r.contactos[i]['place'], 'Rivadavia 1200');
    // el lugar Rivadavia 1200 pasa a ser 1250: sus dos contactos lo siguen
    final li = r.lugares.indexWhere((l) => l['name'] == 'Rivadavia');
    r.guardarLugar(li, {...r.lugares[li], 'altura': '1250'});
    expect(r.contactosEn('Rivadavia', '1250').map((c) => c['name']), ['(ADMINISTRADOR) Burns', 'Compañero']);
    expect(r.contactosEn('Rivadavia', '1200'), isEmpty);
  });

  test('crear un contacto desde una parada lo deja con la dirección de la parada', () {
    final r = abrir();
    r.crearContactoRapido('Portero nuevo', calle: 'Rivadavia', altura: '1200');
    r.crearContactoRapido('Sin lugar');
    expect(r.contactosEn('Rivadavia', '1200').map((c) => c['name']), contains('Portero nuevo'));
    expect(r.direccionesContacto(r.contactoPorNombre('Sin lugar')!), isEmpty);
  });

  test('las direcciones viajan en el respaldo y vuelven iguales', () {
    final r = abrir();
    final otra = Registro()..aplicarRespaldo(parsearRespaldo(jsonDecode(r.respaldoTexto())), 'replace');
    for (final c in r.contactos) {
      expect(otra.direccionesContacto(otra.contactoPorNombre(c['name'].toString())!), r.direccionesContacto(c), reason: c['name'].toString());
    }
  });

  test('respaldo guardado como «Unicode» (UTF-16) o con BOM: se lee igual', () {
    final r = abrir();
    final txt = r.respaldoTexto();
    final u16 = <int>[0xFF, 0xFE];
    for (final c in txt.codeUnits) {
      u16..add(c & 0xFF)..add(c >> 8);
    }
    expect(decodificarTexto(u16), txt);
    expect(decodificarTexto([0xEF, 0xBB, 0xBF, ...utf8.encode(txt)]), txt);
    expect(parsearRespaldo(jsonDecode(decodificarTexto(u16))).contacts!.length, 4);
  });

  test('antes de importar queda una copia de lo que había', () async {
    final dir = Directory.systemTemp.createTempSync('imp-');
    final a = Almacen(dir.path);
    final r = Registro(almacen: a)..cargar(datos());
    r.marcarCambio();
    await r.guardarAhora();
    final ruta = a.copiaAntesDeImportar();
    expect(ruta, isNotNull);
    expect(File(ruta!).readAsStringSync(), contains('Homero'));
    dir.deleteSync(recursive: true);
  });
}
