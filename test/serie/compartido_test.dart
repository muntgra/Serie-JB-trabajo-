// PRUEBAS DE LO COMPARTIDO POR LAS TRES SECCIONES: contactos y lugares iguales en Trabajo y
// Presupuestos (lib/serie/frecuentes_serie.dart) y la sincronización única (lib/serie/
// sincro_serie.dart: un código y un QR para las tres). Datos INVENTADOS.
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/gastos/datos/red.dart' as rg;
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/frecuentes.dart';
import 'package:serie_jb/presupuestos/datos/red.dart' as rp;
import 'package:serie_jb/serie/frecuentes_serie.dart';
import 'package:serie_jb/serie/secciones.dart';
import 'package:serie_jb/serie/sincro_serie.dart';
import 'package:serie_jb/trabajo/datos/red.dart' as rt;
import 'package:serie_jb/trabajo/datos/registro.dart';

Registro _registro() => Registro()
  ..cargar({
    'type': 'boccanera_backup_v2',
    'jobs': [],
    'locations': [
      {'name': 'Calle Inventada', 'altura': '100', 'link': '', 'description': '<p>Portón <b>verde</b></p>', 'profiles': ['Tío José']},
    ],
    'contacts': [
      {'name': 'Cliente Uno', 'phone': '11 0000-0001', 'description': '', 'addresses': [{'street': 'Calle Inventada', 'altura': '100'}]},
    ],
  });

Editor _editor() {
  final e = Editor();
  e.guardarContacto(Contacto(nombre: 'Cliente Dos', telefono: '11 0000-0002', email: 'dos@ejemplo.com', direcciones: [Direccion(calle: 'Pasaje Falso', altura: '55', depto: '3B')]));
  e.guardarLugar(Lugar(calle: 'Pasaje Falso', altura: '55', notas: 'Timbre roto'));
  return e;
}

void main() {
  group('contactos y lugares compartidos', () {
    test('al arrancar se unen (sin borrar nada) y las notas con formato pasan como texto', () {
      final r = _registro(), e = _editor();
      final f = FrecuentesSerie(registro: r, editor: e)..iniciar();
      addTearDown(f.dispose);
      final n = contarFrecuentes(r, e);
      expect(n.cT, 2);
      expect(n.cP, 2);
      expect(n.lT, 2);
      expect(n.lP, 2);
      final l = e.lugares.firstWhere((x) => x.calle == 'Calle Inventada');
      expect(l.notas, 'Portón verde');
      final c = e.contactos.firstWhere((x) => x.nombre == 'Cliente Uno');
      expect(c.telefono, '11 0000-0001');
      expect(c.direcciones.single.altura, '100');
      expect(r.contactoPorNombre('Cliente Dos')?['phone'], '11 0000-0002');
      // en Trabajo el lugar conserva su nota con formato y su entorno
      final lt = r.lugares.firstWhere((x) => x['name'] == 'Calle Inventada');
      expect('${lt['description']}', contains('<b>'));
      expect(lt['profiles'], ['Tío José']);
    });

    test('lo que se agrega, cambia, renombra o borra en una aparece en la otra', () {
      final r = _registro(), e = _editor();
      final f = FrecuentesSerie(registro: r, editor: e)..iniciar();
      addTearDown(f.dispose);
      // nuevo en Trabajo
      r.guardarContacto(-1, nombre: 'Cliente Tres', telefono: '11 0000-0003', descripcion: '', direcciones: const []);
      expect(e.contactos.any((x) => x.nombre == 'Cliente Tres'), isTrue);
      // cambio en Presupuestos (el email, que solo tiene Presupuestos, se conserva)
      final dos = e.contactos.firstWhere((x) => x.nombre == 'Cliente Dos');
      dos.telefono = '11 9999-9999';
      e.guardarContacto(dos);
      expect(r.contactoPorNombre('Cliente Dos')?['phone'], '11 9999-9999');
      expect(e.contactos.firstWhere((x) => x.nombre == 'Cliente Dos').email, 'dos@ejemplo.com');
      expect(e.contactos.firstWhere((x) => x.nombre == 'Cliente Dos').direcciones.single.depto, '3B', reason: 'el piso/depto queda');
      // cambio de nombre en Trabajo: en Presupuestos es el MISMO contacto, renombrado
      final idTres = e.contactos.firstWhere((x) => x.nombre == 'Cliente Tres').id;
      final i = r.contactos.indexWhere((x) => x['name'] == 'Cliente Tres');
      r.guardarContacto(i, nombre: 'Cliente Tres Bis', telefono: '11 0000-0003', descripcion: '', direcciones: const []);
      expect(e.contactos.where((x) => x.nombre == 'Cliente Tres'), isEmpty);
      expect(e.contactos.firstWhere((x) => x.nombre == 'Cliente Tres Bis').id, idTres);
      // borrado en Presupuestos
      e.eliminarContacto(e.contactos.firstWhere((x) => x.nombre == 'Cliente Uno'));
      expect(r.contactoPorNombre('Cliente Uno'), isNull);
      // lugar nuevo en Presupuestos
      e.guardarLugar(Lugar(calle: 'Diagonal Falsa', altura: '77', link: 'https://maps.example/x'));
      final lt = r.lugares.firstWhere((x) => x['name'] == 'Diagonal Falsa');
      expect(lt['altura'], '77');
      expect(lt['link'], 'https://maps.example/x');
      // corrección de altura en Trabajo: el mismo lugar en Presupuestos
      final j = r.lugares.indexWhere((x) => x['name'] == 'Diagonal Falsa');
      r.guardarLugar(j, {...r.lugares[j], 'altura': '78'});
      expect(e.lugares.where((x) => x.calle == 'Diagonal Falsa').single.altura, '78');
    });

    test('lo borrado en Presupuestos no vuelve desde Trabajo al arrancar', () {
      final r = _registro(), e = _editor();
      final c = Contacto(nombre: 'Cliente Uno');
      e.guardarContacto(c);
      e.eliminarContacto(c);
      final f = FrecuentesSerie(registro: r, editor: e)..iniciar();
      addTearDown(f.dispose);
      expect(e.contactos.any((x) => x.nombre == 'Cliente Uno'), isFalse);
      expect(r.contactoPorNombre('Cliente Uno'), isNotNull, reason: 'en Trabajo no se borra nada al arrancar');
    });
  });

  group('sincronización única', () {
    test('un código y un QR para las tres secciones', () {
      final s = SincroSerie(
        trabajo: rt.Sincronizador(Registro(), esServidor: true),
        gastos: rg.Sincronizador(Gastos(), esServidor: true),
        presupuestos: rp.Sincronizador(Editor(), esServidor: true),
      );
      addTearDown(s.dispose);
      expect(s.disponible, isTrue);
      final c = s.codigoComun();
      expect(RegExp(r'^\d{6}$').hasMatch(c), isTrue);
      expect(s.trabajo!.codigo, c);
      expect(s.gastos!.codigo, c);
      expect(s.presupuestos!.codigo, c);
      expect(s.codigoComun(), c, reason: 'mientras no vence, el mismo');
      final u = Uri.parse(s.linkComun(['192.168.0.10']));
      expect(esLinkSerie(u), isTrue);
      expect(u.queryParameters['c'], c);
      expect(u.queryParameters['ip'], '192.168.0.10');
      expect(u.queryParameters['t'], s.trabajo!.miId);
      expect(u.queryParameters['g'], s.gastos!.miId);
      expect(u.queryParameters['p'], s.presupuestos!.miId);
      // el link abre la pantalla general (no una sección)
      expect(seccionDeLink(u), Seccion.inicio);
      expect(seccionDeLink(Uri.parse('seriejbgastos://conectar?c=123456')), Seccion.gastos);
      expect(s.estado, EstadoSerie.apagada);
    });
  });
}
