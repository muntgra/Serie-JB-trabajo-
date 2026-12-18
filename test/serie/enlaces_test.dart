// CONTACTOS Y LUGARES: WhatsApp, Google Maps (lib/serie/enlaces.dart), las ventanas de la pantalla
// general (teléfono y direcciones que se tocan, «Ver sus trabajos») y la IA de Trabajo que agenda
// contactos y lugares con su número, su dirección, su link y su nota. Datos INVENTADOS.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/presupuestos/datos/frecuentes.dart';
import 'package:serie_jb/serie/enlaces.dart';
import 'package:serie_jb/serie/secciones.dart';
import 'package:serie_jb/trabajo/datos/ia.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';

import 'ayuda_serie.dart';

Registro _registro() => Registro()
  ..cargar({
    'type': 'boccanera_backup_v2',
    'jobs': [],
    'locations': [
      {'name': 'Calle Inventada', 'altura': '100', 'link': '', 'description': '', 'profiles': []},
    ],
    'contacts': [
      {'name': 'Cliente Uno', 'phone': '11 0000-0001', 'description': '', 'addresses': [{'street': 'Calle Inventada', 'altura': '100'}]},
    ],
  });

Future<void> asentar(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  group('enlaces', () {
    test('el número de WhatsApp sale bien escrito como se anota en Argentina', () {
      expect(numeroWhatsApp('11 5555-1234'), '5491155551234');
      expect(numeroWhatsApp('15 5555-1234'), '5491155551234');
      expect(numeroWhatsApp('5555-1234'), '5491155551234');
      expect(numeroWhatsApp('011 15 5555-1234'), '5491155551234');
      expect(numeroWhatsApp('+54 9 11 5555-1234'), '5491155551234');
      expect(numeroWhatsApp('+54 11 5555-1234'), '5491155551234');
      expect(numeroWhatsApp('0221 15 555-1234'), '5492215551234');
      expect(numeroWhatsApp('+598 99 123 456'), '59899123456', reason: 'otro país: tal cual');
      expect(numeroWhatsApp('abc'), isNull);
      expect(numeroWhatsApp(''), isNull);
    });

    test('el mapa: el link guardado, o Google Maps buscando la dirección', () {
      expect(linkMapa('Ecuador', '1460', link: 'https://maps.app.goo.gl/abc').toString(), 'https://maps.app.goo.gl/abc');
      final u = linkMapa('Calle Inventada', '100');
      expect(u.host, 'www.google.com');
      expect(u.queryParameters['query'], 'Calle Inventada 100, Buenos Aires, Argentina');
      expect(direccionDeLinkMapa('https://www.google.com/maps/place/Calle+Inventada+1460,+C1425+CABA/@-34.6,-58.4,17z'), ('Calle Inventada', '1460'));
      expect(direccionDeLinkMapa('https://maps.app.goo.gl/abc'), isNull, reason: 'los cortos no traen la dirección');
    });
  });

  group('la IA de Trabajo agenda contactos y lugares', () {
    test('un código solo con contactos y lugares (sin jornada) se entiende, con todo', () {
      final r = _registro();
      final l = parsearCodigoIA(r, '''{"registro":"jornadas-boccanera","version":1,"jornadas":[],
        "contactos":[{"nombre":"(ADMINISTRADOR) Persona Inventada","telefono":"11 4444-5555","lugar":"Av. Falsa","altura":"5200","nota":"Administra el edificio."},
                     {"nombre":"Cliente Uno","telefono":"11 9999-9999"}],
        "lugares":[{"lugar":"Av. Falsa","altura":"5200","mapa":"https://maps.app.goo.gl/inventado","entorno":"Tío José","nota":"Portero 3B."}]}''');
      expect(l.jornadas, isEmpty);
      expect(l.contactosNuevos.map((c) => c['name']), ['(ADMINISTRADOR) Persona Inventada'], reason: '«Cliente Uno» ya está');
      final c = l.contactosNuevos.single;
      expect(c['phone'], '11 4444-5555');
      expect(c['description'], contains('Administra el edificio.'));
      expect(c['addresses'], [{'street': 'Av. Falsa', 'altura': '5200'}]);
      final lu = l.lugaresNuevos.single;
      expect(lu['name'], 'Av. Falsa');
      expect(lu['altura'], '5200');
      expect(lu['link'], 'https://maps.app.goo.gl/inventado');
      expect(lu['description'], contains('Portero 3B.'));
      expect(lu['profiles'], ['Tío José']);
    });

    test('en una jornada, el contacto nuevo trae su nota y el lugar nuevo su link y su nota', () {
      final r = _registro();
      final l = parsearCodigoIA(r, '''{"registro":"jornadas-boccanera","version":1,"jornadas":[{"entorno":"Tío José","fecha":"2026-03-10","inicio":"09:00","fin":"12:00","cobro":"a cobrar",
        "destinos":[{"lugar":"Pasaje Nuevo","altura":"77","mapa":"https://maps.app.goo.gl/otro","nota_lugar":"Tablero en el sótano.","inicio":"09:00","fin":"12:00",
        "contactos":[{"nombre":"(DUEÑO) Otro Inventado","telefono":"11 1111-2222","nota":"Llamar antes."}],"tareas":["Algo."],"nota":""}],"notas":""}]}''');
      expect(l.jornadas, hasLength(1));
      expect(l.contactosNuevos.single['description'], contains('Llamar antes.'));
      expect(l.lugaresNuevos.single['link'], 'https://maps.app.goo.gl/otro');
      expect(l.lugaresNuevos.single['description'], contains('Tablero en el sótano.'));
    });

    test('un código sin jornadas ni contactos sigue dando el error de siempre', () {
      expect(() => parsearCodigoIA(_registro(), '{"jornadas":[]}'), throwsFormatException);
    });
  });

  group('ventanas de la pantalla general', () {
    testWidgets('Contactos: teléfono y dirección se tocan; «Ver sus trabajos» lleva a Trabajo', (t) async {
      forzarCelular = false;
      t.view.physicalSize = const Size(1500, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = registroInventado();
      final e = presupuestosInventados();
      // un contacto que estuvo en una jornada de Trabajo (y está en los contactos compartidos)
      const conTrabajos = 'Persona Probada';
      final j = r.jornadas.values.first;
      ((j['destinations'] as List).first as Map)['contact'] = conTrabajos;
      e.guardarContacto(Contacto(nombre: conTrabajos, telefono: '11 0000-0003', direcciones: [Direccion(calle: 'Calle Probada', altura: '321')]));
      expect(r.trabajosDeContacto(conTrabajos), 1);
      await t.pumpWidget(serieInventada(inicial: Seccion.inicio, registro: r, editor: e));
      await asentar(t);
      await t.tap(find.text('Contactos').first);
      await asentar(t);
      await t.enterText(find.byType(TextField).first, conTrabajos);
      await asentar(t);
      // plegado: lo justo; tocándolo se despliega con todo
      await t.tap(find.text(conTrabajos).last);
      await asentar(t);
      // teléfono → menú con WhatsApp / copiar
      await t.tap(find.text('Copiar teléfono'));
      await asentar(t);
      expect(find.text('Abrir en WhatsApp'), findsOneWidget);
      expect(find.text('Copiar el número'), findsOneWidget);
      await t.tapAt(const Offset(5, 5));
      await asentar(t);
      // dirección → menú con Google Maps (el lugar no tiene link: Maps la busca)
      await t.tap(find.text('Calle Probada').last);
      await asentar(t);
      expect(find.text('Buscar en Google Maps'), findsOneWidget);
      await t.tapAt(const Offset(5, 5));
      await asentar(t);
      expect(find.textContaining('trabajo'), findsWidgets);
      await t.tap(find.textContaining('Ver sus trabajos'));
      await asentar(t);
      expect(serie!.actual, Seccion.trabajo);
      expect(r.filtroContacto, conTrabajos);
      await t.pump(const Duration(seconds: 8));
    });
  });
}
