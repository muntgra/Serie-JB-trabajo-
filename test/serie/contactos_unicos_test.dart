// PRUEBAS (dic 2026) DE:
//  · el nombre de los contactos en partes: título o puesto, nombre y apellido;
//  · la esquina y los entornos de Trabajo desde la ventana única de Lugares;
//  · las carpetas que recuerda cada sección.
// Todo con datos INVENTADOS.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/presupuestos/datos/frecuentes.dart';
import 'package:serie_jb/serie/carpetas.dart';
import 'package:serie_jb/serie/ventanas_frecuentes.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';

void main() {
  group('título, nombre y apellido', () {
    test('se separa «(Título) Nombre Apellido»', () {
      final a = partesNombre('(Encargado) Walter Inventado', apellido: 'Inventado');
      expect(a.titulo, 'Encargado');
      expect(a.nombre, 'Walter');
      expect(a.apellido, 'Inventado');
      // sin apellido guardado, todo es nombre
      final b = partesNombre('(Administrador) Persona Probada');
      expect(b.titulo, 'Administrador');
      expect(b.nombre, 'Persona Probada');
      expect(b.apellido, '');
      // el título escrito al final también se reconoce
      expect(partesNombre('Walter (Portero)').titulo, 'Portero');
      // un apellido que ya no coincide (lo renombraron en otra sección) no se inventa
      expect(partesNombre('Walter Otro', apellido: 'Inventado').apellido, '');
      // sin título
      expect(partesNombre('Clienta Inventada').titulo, '');
    });

    test('se arma el nombre completo como lo escribe Javier', () {
      expect(componerNombre('Encargado', 'Walter', 'Inventado'), '(Encargado) Walter Inventado');
      expect(componerNombre('', 'Walter', ''), 'Walter');
      expect(componerNombre('(Encargado)', ' Walter ', ''), '(Encargado) Walter');
      expect(nombreSinTitulo('(Encargado) Walter'), 'Walter');
      expect(tituloDe('(Encargado) Walter'), 'Encargado');
    });

    test('el apellido viaja en el respaldo / la sincronización', () {
      final c = Contacto(nombre: '(Encargado) Walter Inventado', apellido: 'Inventado', telefono: '11 0000-0000');
      final l = Contacto.leer(jsonDecode(jsonEncode(c.toJson())))!;
      expect(l.apellido, 'Inventado');
      expect(l.titulo, 'Encargado');
      expect(l.sinTitulo, 'Walter Inventado');
      // sin apellido no se escribe la clave (respaldos iguales a los de antes)
      expect(Contacto(nombre: 'Walter').toJson().containsKey('apellido'), isFalse);
    });
  });

  group('lugares: esquina y entornos de Trabajo', () {
    Registro armar() => Registro()
      ..cargar({
        'type': 'boccanera_backup_v2',
        'jobs': [],
        'profiles': {'Tío José': '#eab308', 'Papá (Luis)': '#10b981'},
        'locations': [
          {'name': 'Calle Inventada', 'name2': 'Esquina Falsa', 'altura': '100', 'link': '', 'description': '', 'profiles': ['Tío José']},
        ],
      });

    test('lee la calle, la esquina y los entornos', () {
      final r = armar();
      final lt = VentanasFrecuentes.lugaresTrabajo(r);
      final d = lt.de('Calle Inventada y Esquina Falsa', '100')!;
      expect(d.calle, 'Calle Inventada');
      expect(d.esquina, 'Esquina Falsa');
      expect(d.entornos, ['Tío José']);
      expect(lt.entornos().map((e) => e.$1), containsAll(['Tío José', 'Papá (Luis)']));
    });

    test('guarda la esquina y los entornos, y el punto de color los alterna', () {
      final r = armar();
      final lt = VentanasFrecuentes.lugaresTrabajo(r);
      lt.guardar(calleCompleta: 'Calle Inventada y Esquina Falsa', altura: '100', calle: 'Calle Inventada', esquina: 'Esquina Falsa', entornos: ['Papá (Luis)', 'Tío José']);
      expect(r.lugares.single['profiles'], ['Tío José', 'Papá (Luis)'], reason: 'en el orden de los entornos');
      lt.alternar('Calle Inventada y Esquina Falsa', '100', 'Tío José');
      expect(r.lugares.single['profiles'], ['Papá (Luis)']);
      // uno que Trabajo no tenía se crea
      lt.guardar(calleCompleta: 'Otra Calle', altura: '5', calle: 'Otra Calle', esquina: '', entornos: ['Tío José']);
      expect(r.lugares, hasLength(2));
      expect(lt.de('Otra Calle', '5')!.entornos, ['Tío José']);
    });
  });

  group('carpetas recordadas', () {
    test('cada sección recuerda la suya, y si la carpeta ya no existe se olvida', () {
      final base = Directory.systemTemp.createTempSync('serie_carpetas_');
      final trabajo = Directory('${base.path}${Platform.pathSeparator}Registro de trabajo')..createSync();
      final general = Directory('${base.path}${Platform.pathSeparator}Serie JB respaldo')..createSync();
      CarpetasRecordadas.archivo = '${base.path}${Platform.pathSeparator}preferencias.json';
      // lo que ya tenía preferencias.json (el tema) no se pierde
      File(CarpetasRecordadas.archivo!).writeAsStringSync(jsonEncode({'tema': 'dark', 'carpetaRespaldo': general.path}));
      expect(CarpetasRecordadas.de('trabajo.json'), isNull);
      expect(CarpetasRecordadas.deO('trabajo.json', 'Descargas'), 'Descargas');
      CarpetasRecordadas.recordar('trabajo.json', '${trabajo.path}${Platform.pathSeparator}registro.json');
      expect(CarpetasRecordadas.de('trabajo.json'), trabajo.path);
      expect(CarpetasRecordadas.de('gastos.json'), isNull, reason: 'cada sección por separado');
      final todo = jsonDecode(File(CarpetasRecordadas.archivo!).readAsStringSync()) as Map;
      expect(todo['tema'], 'dark');
      expect(todo['carpetaRespaldo'], general.path, reason: 'la del respaldo general sigue igual');
      trabajo.deleteSync();
      expect(CarpetasRecordadas.de('trabajo.json'), isNull);
      CarpetasRecordadas.archivo = null;
      base.deleteSync(recursive: true);
    });
  });
}
