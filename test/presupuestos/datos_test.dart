// PRUEBAS DE DATOS: montos, cantidades, nombres de archivo, lectura SEGURA de un .json (del HTML
// o de la app), LA BASE DE DATOS (guardado, migración, papelera, importar, respaldo, sugerencias,
// sincronización) y el PDF. Solo datos inventados (test/datos/ejemplo.json).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/presupuestos/datos/almacen.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/frecuentes.dart';
import 'package:serie_jb/presupuestos/datos/hoja.dart';
import 'package:serie_jb/presupuestos/datos/ia.dart';
import 'package:serie_jb/presupuestos/ui/acciones.dart' show resumenRespaldo;
import 'package:serie_jb/presupuestos/datos/pdf.dart';
import 'package:serie_jb/presupuestos/datos/presupuesto.dart';

import 'ayuda.dart' show baseDeEjemplo;

Map<String, dynamic> _ejemplo() => jsonDecode(File('test/presupuestos/datos/ejemplo.json').readAsStringSync()) as Map<String, dynamic>;
Presupuesto ejemplo() => leerPresupuesto(_ejemplo())!.p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('montos como en el HTML (parseMoney / fmtMoney)', () {
    expect(parseMoney('10.000'), 10000);
    expect(parseMoney('10000'), 10000);
    expect(parseMoney(r'$ 10.000,50'), 10000.5);
    expect(parseMoney('1.234.567'), 1234567);
    expect(parseMoney('1.5'), 1.5);
    expect(parseMoney('1,5'), 1.5);
    expect(parseMoney(''), isNull);
    expect(parseMoney('abc'), isNull);
    expect(fmtMoney(1234567), r'$1.234.567');
    expect(fmtMoney(1234.5), r'$1.234,50');
    expect(fmtMoney(0), r'$0');
    expect(fmtMoney(null), '');
    expect(fmtNumero(50000), '50.000');
  });

  test('cantidades: vacía o 0 = 1; con coma', () {
    expect(parseQty(''), isNull);
    expect(parseQty('0'), isNull);
    expect(parseQty('2'), 2);
    expect(parseQty('1,5'), 1.5);
    expect(fmtQty(null), '-');
    expect(fmtQty(1.5), '1,5');
    expect(fmtQty(3), '3');
    expect(Item(price: '1.000').total, 1000);
    expect(Item(qty: '3', price: '9.990,50').total, closeTo(29971.5, 0.001));
    expect(Item(desc: 'algo').total, isNull);
  });

  test('un .json del HTML se lee entero, con total y nombres de archivo', () {
    final l = leerPresupuesto(_ejemplo())!;
    final p = l.p;
    expect(l.themeMode, 'dark');
    expect(p.client['name'], 'Clienta Inventada');
    expect(p.items, hasLength(4));
    expect(p.total, closeTo(85000 + 37000 + 29971.5 + 8000, 0.001));
    expect(p.nombrePdf, 'Presupuesto - Instalación de tira LED en la cocina');
    expect(p.nombreJson, '05_12_2026 - Calle Falsa 123 4B - Clienta Inventada - Instalación de tira LED en la cocina');
    // ida y vuelta: lo que se descarga se vuelve a abrir igual
    final otra = leerPresupuesto(jsonDecode(p.toJsonTexto()))!.p;
    expect(jsonEncode(otra.toJson(ahora: DateTime(2026))), jsonEncode(p.toJson(ahora: DateTime(2026))));
  });

  test('nombres de archivo sin caracteres prohibidos y con un trabajo vacío', () {
    final p = Presupuesto.nuevo(hoy: DateTime(2026, 3, 9));
    expect(p.nombrePdf, 'Presupuesto');
    expect(p.nombreJson, '09_03_2026');
    p.client['name'] = 'Ana: "la del 4°" / B';
    expect(p.nombrePdf, 'Presupuesto - Ana la del 4° B');
    p.job['title'] = 'Tablero <nuevo>?';
    expect(p.nombrePdf, 'Presupuesto - Tablero nuevo');
    expect(p.nombreJson.contains(RegExp(r'[\\/:*?"<>|]')), isFalse);
  });

  test('un .json raro o malicioso no rompe nada', () {
    expect(leerPresupuesto(null), isNull);
    expect(leerPresupuesto({'type': 'otra_cosa'}), isNull);
    expect(leerPresupuesto([1, 2]), isNull);
    final l = leerPresupuesto({
      'type': formatoPresupuesto,
      'client': {'name': 'x' * 50000, 'phone': 1234, 'email': {'a': 1}},
      'job': {'date': '2026-02-31', 'title': null},
      'items': [7, 'texto', {'desc': 'ok', 'price': 10}, for (var i = 0; i < 1000; i++) {'desc': 'i$i'}],
      'extras': 'no es lista',
      'themeMode': 'violeta',
    })!;
    expect(l.p.client['name']!.length, maxTexto);
    expect(l.p.client['phone'], '1234');
    expect(l.p.client['email'], '');
    expect(fechaValida(l.p.job['date']!), isTrue);
    expect(l.p.job['date'], isNot('2026-02-31'));
    expect(l.p.items.length, maxItems);
    expect(l.p.items.first.price, '10');
    expect(l.p.extras, isEmpty);
    expect(l.themeMode, isNull);
    // sin ítems: queda uno vacío para empezar
    expect(leerPresupuesto({'type': formatoPresupuesto})!.p.items, hasLength(1));
  });

  test('links: solo http(s), mailto y tel', () {
    expect(linkSeguro('maps.google.com/x'), 'https://maps.google.com/x');
    expect(linkSeguro('javascript:alert(1)'), 'https://alert(1)');
    expect(linkSeguro('file:///C:/x'), startsWith('https://'));
    expect(linkSeguro('mailto:a@b.c'), 'mailto:a@b.c');
    expect(linkSeguro(''), '');
  });

  test('el .json se lee en UTF-8 (con y sin BOM) y en UTF-16', () {
    const t = '{"type":"boccanera_presupuesto_v1","x":"Ñandú – café"}';
    expect(decodificarTexto(utf8.encode(t)), t);
    expect(decodificarTexto([0xEF, 0xBB, 0xBF, ...utf8.encode(t)]), t);
    final le = <int>[0xFF, 0xFE];
    for (final u in t.codeUnits) {
      le.addAll([u & 0xFF, u >> 8]);
    }
    expect(decodificarTexto(le), t);
  });

  test('la hoja: solo ítems y aclaraciones usados, con su posición real', () {
    final p = leerPresupuesto(_ejemplo())!.p;
    p.items.insert(1, Item());
    p.extras.insert(0, Extra());
    final h = Hoja(p);
    expect(h.items.map((i) => i.numero), [1, 2, 3, 4]);
    expect(h.items[1].pos, 2);
    expect(h.items[1].link, startsWith('https://'));
    expect(h.extras.first.pos, 1);
    expect(h.derecha.lineas[1].link, startsWith('https://maps.google.com'));
    expect(h.derecha.lineas[2].valor, '-');
  });

  test('base de datos: se guarda sola y se vuelve a abrir igual; un nuevo vacío no queda', () async {
    final dir = Directory.systemTemp.createTempSync('presu_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final a = Almacen(dir.path);
    final ed = Editor(almacen: a)..abrir();
    expect(ed.lista, isEmpty);
    expect(ed.actual, isNull);
    // uno nuevo que se cierra sin escribirle nada: no queda
    ed.nuevo();
    expect(ed.lista, hasLength(1));
    ed.cerrar();
    expect(ed.lista, isEmpty);
    // uno nuevo con datos
    final p1 = ed.nuevo();
    expect(p1.items, hasLength(1));
    expect(p1.extras.map((e) => e.text), extrasDeSiempre);
    expect(p1.estado, 'borrador');
    p1.me['name'] = 'Electricista de Ejemplo';
    ed.cambioMisDatos();
    p1.client['name'] = 'Cliente A';
    ed.agregarItem('Mano de obra').price = '1.000';
    ed.cambio();
    ed.cerrar();
    expect(ed.lista, hasLength(1));
    // el segundo arranca con Mis datos y las aclaraciones de siempre
    final p2 = ed.nuevo();
    expect(p2.me['name'], 'Electricista de Ejemplo');
    expect(p2.client['name'], '');
    p2.job['title'] = 'Trabajo B';
    ed.cambio();
    ed.cambiarEstado(p2, 'enviado');
    await ed.guardarAhora();
    expect(a.archivo.existsSync(), isTrue);
    await ed.guardarAhora(); // (la copia del día se hace al pisar un archivo que ya existía)
    final ed2 = Editor(almacen: a)..abrir();
    expect(ed2.lista, hasLength(2));
    final b2 = ed2.lista.firstWhere((x) => x.job['title'] == 'Trabajo B');
    expect(b2.estado, 'enviado');
    expect(b2.id, p2.id);
    expect(ed2.lista.firstWhere((x) => x.id == p1.id).items.first.desc, 'Mano de obra');
    expect(ed2.misDatos['name'], 'Electricista de Ejemplo');
    // copia del día
    expect(a.dirCopias.listSync().where((f) => f.path.contains('dia-')), hasLength(1));
    ed.dispose();
    ed2.dispose();
  });

  test('el archivo dañado se aparta y se abre la última copia', () async {
    final dir = Directory.systemTemp.createTempSync('presu_danado_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final a = Almacen(dir.path);
    final ed = Editor(almacen: a)..abrir();
    ed.sumar([ejemplo()]);
    await ed.guardarAhora();
    a.copiaAntesDe('importar');
    a.archivo.writeAsStringSync('{roto');
    final ed2 = Editor(almacen: a)..abrir();
    expect(ed2.lista, hasLength(1));
    expect(dir.listSync().where((f) => f.path.contains('presupuestos-dañado')), hasLength(1));
    ed.dispose();
    ed2.dispose();
  });

  test('migración: el borrador de la versión anterior pasa a la lista una sola vez', () async {
    final dir = Directory.systemTemp.createTempSync('presu_migra_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final a = Almacen(dir.path);
    final viejo = _ejemplo()..['app'] = {'sinDescargar': true, 'estado': 'Cambios sin descargar'};
    a.archivoViejo
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(viejo));
    final ed = Editor(almacen: a)..abrir();
    expect(ed.lista, hasLength(1));
    expect(ed.lista.first.client['name'], 'Clienta Inventada');
    expect(ed.misDatos['name'], 'Electricista de Ejemplo');
    expect(ed.aclaraciones, hasLength(3));
    expect(ed.modoTema, 'dark');
    expect(a.archivo.existsSync(), isTrue);
    // la segunda vez ya no se vuelve a sumar
    final ed2 = Editor(almacen: a)..abrir();
    expect(ed2.lista, hasLength(1));
    // un borrador viejo VACÍO no agrega un presupuesto vacío
    final dir2 = Directory.systemTemp.createTempSync('presu_migra2_');
    addTearDown(() => dir2.deleteSync(recursive: true));
    final a2 = Almacen(dir2.path);
    a2.archivoViejo
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(Presupuesto.nuevo().toJsonTexto());
    expect((Editor(almacen: a2)..abrir()).lista, isEmpty);
    ed.dispose();
    ed2.dispose();
  });

  test('papelera: eliminar, recuperar, eliminar para siempre y vaciar', () {
    final ed = Editor();
    ed.sumar([ejemplo(), Presupuesto.nuevo()..job['title'] = 'Otro']);
    expect(ed.lista, hasLength(2));
    final x = ed.lista.first;
    ed.abrirPresupuesto(x);
    ed.eliminar(x);
    expect(ed.actual, isNull); // estaba abierto: se vuelve a la lista
    expect(ed.lista, hasLength(1));
    expect(ed.enPapelera, 1);
    expect(ed.papelera.first.p.id, x.id);
    ed.restaurar(x.id);
    expect(ed.lista, hasLength(2));
    expect(ed.enPapelera, 0);
    ed.eliminar(ed.lista.first);
    ed.eliminar(ed.lista.first);
    expect(ed.enPapelera, 2);
    ed.eliminarDefinitivo(ed.papelera.first.p.id);
    expect(ed.enPapelera, 1);
    expect(ed.borrados, hasLength(2)); // queda la marca (para la sincronización)
    ed.vaciarPapelera();
    expect(ed.enPapelera, 0);
    expect(ed.papelera, isEmpty);
    ed.dispose();
  });

  test('importar: .json sueltos (también del HTML) sin duplicar; mismo id → queda el más nuevo', () {
    final ed = Editor();
    final html = _ejemplo(); // sin id: del HTML
    var r = ed.sumar([leerPresupuesto(html)!.p]);
    expect(r.nuevos, 1);
    // la primera vez, Mis datos salen del importado (así los nuevos ya los tienen)
    expect(ed.misDatos['name'], 'Electricista de Ejemplo');
    // el mismo .json otra vez (sin id → otro id, pero mismo contenido): ya estaba
    r = ed.sumar([leerPresupuesto(html)!.p]);
    expect(r.repetidos, 1);
    expect(ed.lista, hasLength(1));
    // el mismo id, más nuevo y cambiado: se actualiza
    final copia = leerPresupuesto(jsonDecode(ed.lista.first.toJsonTexto()))!.p;
    copia.client['name'] = 'Cambiada';
    copia.modificado += 1000;
    r = ed.sumar([copia]);
    expect(r.actualizados, 1);
    expect(ed.lista.single.client['name'], 'Cambiada');
    // el mismo id pero más VIEJO: no pisa
    final vieja = leerPresupuesto(jsonDecode(ed.lista.first.toJsonTexto()))!.p
      ..client['name'] = 'Vieja'
      ..modificado = 1;
    r = ed.sumar([vieja]);
    expect(r.repetidos, 1);
    expect(ed.lista.single.client['name'], 'Cambiada');
    expect(r.texto(), contains('ya estaba'));
    ed.dispose();
  });

  test('respaldo: ida y vuelta, sumar o reemplazar, y uno malicioso no rompe nada', () async {
    final dir = Directory.systemTemp.createTempSync('presu_resp_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final ed = Editor(almacen: Almacen(dir.path))..abrir();
    ed.sumar([ejemplo(), Presupuesto.nuevo()..job['title'] = 'Segundo']);
    ed.misDatos['name'] = 'Electricista de Ejemplo';
    ed.eliminar(ed.lista.last);
    final texto = ed.respaldoTexto();
    final b = leerBase(jsonDecode(texto))!;
    expect(b.lista, hasLength(1));
    expect(b.borrados, hasLength(1));
    expect(b.misDatos['name'], 'Electricista de Ejemplo');
    // otro aparato vacío: sumar trae todo (y Mis datos, porque no tenía)
    final otro = Editor(almacen: Almacen('${dir.path}/otro'))..abrir();
    otro.sumar([Presupuesto.nuevo()..job['title'] = 'Propio']);
    final s = otro.importarBase(b, reemplazar: false);
    expect(s.nuevos, 1);
    expect(otro.lista, hasLength(2));
    expect(otro.misDatos['name'], 'Electricista de Ejemplo');
    expect(otro.enPapelera, 1);
    // reemplazar: queda igual al respaldo
    otro.importarBase(b, reemplazar: true);
    expect(otro.lista.map((x) => x.id), [ed.lista.first.id]);
    expect(Directory('${dir.path}/otro/copias').listSync().where((f) => f.path.contains('antes-de-importar')), isNotEmpty);
    // nombre del respaldo: solo año y mes
    expect(jsonDecode(texto)['type'], formatoBase);
    // malicioso: tipos raros, ids peligrosos, textos gigantes, miles de ítems
    final malo = {
      'type': formatoBase,
      'presupuestos': [
        {'id': '../../etc/passwd', 'client': 5, 'job': {'title': 'x' * 50000}, 'items': List.generate(1000, (i) => {'desc': 'a'})},
        'no soy un mapa',
        {'id': 'bueno', 'estado': 'inventado', 'creado': -5, 'modificado': 'mañana'},
        {'id': 'bueno', 'job': {'title': 'repetido'}},
      ],
      'borrados': {'p:../x': {'t': 1}, 'otra': 2, 'p:ok': {'t': 'x'}},
      'misDatos': 'nada',
      'aclaraciones': 7,
      'historial': 'x',
    };
    final bm = leerBase(malo)!;
    expect(bm.lista, hasLength(3));
    expect(bm.lista.every((x) => idValido.hasMatch(x.id)), isTrue);
    expect(bm.lista.map((x) => x.id).toSet(), hasLength(3)); // el id repetido recibió otro
    expect(bm.lista.first.job['title']!.length, maxTexto);
    expect(bm.lista.first.items, hasLength(maxItems));
    expect(bm.lista[1].estado, 'borrador');
    expect(bm.borrados, isEmpty);
    expect(leerBase({'type': 'otra_cosa'}), isNull);
    expect(leerBase('texto'), isNull);
    ed.dispose();
    otro.dispose();
  });

  test('sugerencias: clientes con sus datos e ítems con el último precio', () {
    final ed = Editor();
    final a = ejemplo()..modificado = 1000;
    final b = ejemplo()
      ..id = 'b'
      ..job['title'] = 'Otro trabajo'
      ..modificado = 2000;
    b.items.first.price = '95.000'; // «Mano de obra» más nueva
    ed.lista.addAll([a, b]);
    final cs = ed.clientes();
    expect(cs, hasLength(1));
    expect(cs.first.nombre, 'Clienta Inventada');
    expect(cs.first.veces, 2);
    expect(cs.first.datos['address'], 'Calle Falsa 123 4B');
    final its = ed.itemsConocidos();
    expect(its.firstWhere((i) => i.desc == 'Mano de obra').precio, '95.000');
    expect(its.firstWhere((i) => i.desc == 'Mano de obra').veces, 2);
    // el abierto no se sugiere a sí mismo
    ed.abrirPresupuesto(b);
    expect(ed.itemsConocidos().firstWhere((i) => i.desc == 'Mano de obra').precio, '85.000');
    expect(normal('  Instalación  ELÉCTRICA '), 'instalacion electrica');
    ed.dispose();
  });

  test('sincronización: el estado va y vuelve; el abierto sigue abierto', () {
    final a = Editor();
    a.sumar([ejemplo()]);
    final x = a.lista.first;
    a.abrirPresupuesto(x);
    final est = jsonDecode(jsonEncode(a.estadoSincro())) as Map<String, dynamic>;
    expect((est['items'] as Map).keys, containsAll(['p:${x.id}', 'd:datos']));
    final b = Editor();
    expect(b.virgen, isTrue);
    b.aplicarEstadoSincro(est);
    expect(b.lista.single.id, x.id);
    expect(b.lista.single.total, x.total);
    // del otro lado se cambió el abierto: se rearma el formulario (sube version)
    final v = a.version;
    (est['items'] as Map)['p:${x.id}']['v']['client']['name'] = 'Cambiada';
    a.aplicarEstadoSincro(est);
    expect(a.actual?.client['name'], 'Cambiada');
    expect(a.version, v + 1);
    // del otro lado se eliminó: vuelve a la lista
    (est['items'] as Map).remove('p:${x.id}');
    (est['borrados'] as Map)['p:${x.id}'] = {'t': DateTime.now().millisecondsSinceEpoch, 'purgado': true};
    a.aplicarEstadoSincro(est);
    expect(a.actual, isNull);
    expect(a.lista, isEmpty);
    a.dispose();
    b.dispose();
  });

  test('estados: los seis (con «En pausa»), y uno desconocido queda en Borrador', () {
    expect(estados.map((e) => e.$1), ['borrador', 'enviado', 'pausado', 'aceptado', 'terminado', 'rechazado']);
    expect(nombreEstado('aceptado'), 'Aceptado');
    expect(nombreEstado('pausado'), 'En pausa');
    expect(leerPresupuesto({..._ejemplo(), 'estado': 'pausado'})!.p.estado, 'pausado');
    final p = leerPresupuesto({..._ejemplo(), 'estado': 'cualquiera'})!.p;
    expect(p.estado, 'borrador');
    final ed = Editor(inicial: p);
    ed.cambiarEstado(p, 'terminado');
    expect(p.estado, 'terminado');
    ed.cambiarEstado(p, 'inventado');
    expect(p.estado, 'terminado');
    ed.marcarPdf(p);
    expect(p.pdf, greaterThan(0));
    expect(leerPresupuesto(jsonDecode(p.toJsonTexto()))!.p.pdf, p.pdf);
    ed.dispose();
  });

  test('nombres reservados de Windows no rompen el archivo', () {
    final p = Presupuesto.nuevo(hoy: DateTime(2026, 1, 1));
    p.job['date'] = '';
    p.client['address'] = 'CON';
    expect(p.nombreJson, '_CON');
    p.client['address'] = 'nul.txt';
    expect(p.nombreJson, '_nul.txt');
  });

  test('«Nuevo a partir de este»: queda el trabajo y los ítems, se vacía el cliente', () {
    final ed = Editor(inicial: leerPresupuesto(_ejemplo())!.p);
    final antes = ed.p.items.first;
    ed.nuevoDesdeEste();
    expect(ed.p.client['name'], '');
    expect(ed.p.job['title'], 'Instalación de tira LED en la cocina');
    expect(ed.p.items, hasLength(4));
    expect(identical(ed.p.items.first, antes), isFalse); // copia, no los mismos
    expect(ed.p.job['date'], isoDia(DateTime.now()));
    expect(ed.p.me['name'], 'Electricista de Ejemplo');
    ed.dispose();
  });

  test('la carpeta de destino elegida queda guardada en esta PC (no en el .json)', () {
    final dir = Directory.systemTemp.createTempSync('presu_pref_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final a = Almacen(dir.path);
    final ed = Editor(almacen: a)..abrir();
    expect(ed.carpetaDestino, isNull);
    ed.cambiarDestino(carpeta: '/algun/lado/Presupuestos', sub: true);
    final ed2 = Editor(almacen: a)..abrir();
    expect(ed2.carpetaDestino, '/algun/lado/Presupuestos');
    expect(ed2.subcarpeta, isTrue);
    expect(ed2.respaldoTexto().contains('algun/lado'), isFalse);
    ed2.cambiarDestino(volverADescargas: true);
    expect((Editor(almacen: a)..abrir()).carpetaDestino, isNull);
    ed.dispose();
    ed2.dispose();
  });

  test('agregar ítem reutiliza el último vacío; mover y quitar', () {
    final ed = Editor()..nuevo();
    final a = ed.agregarItem('Viático');
    expect(ed.p.items, hasLength(1));
    expect(identical(a, ed.p.items.first), isTrue);
    final b = ed.agregarItem('Materiales');
    expect(ed.p.items, hasLength(2));
    ed.moverItem(b, -1);
    expect(ed.p.items.first.desc, 'Materiales');
    ed.quitarItem(a);
    ed.quitarItem(b);
    expect(ed.p.items, hasLength(1));
    expect(ed.p.items.first.vacio, isTrue);
  });

  test('PDF: se arma, y uno larguísimo sigue en varias hojas', () async {
    final p = leerPresupuesto(_ejemplo())!.p;
    final b = await pdfPresupuesto(p, autor: 'Electricista de Ejemplo');
    expect(String.fromCharCodes(b.take(5)), '%PDF-');
    final largo = leerPresupuesto(_ejemplo())!.p;
    for (var i = 0; i < 90; i++) {
      largo.items.add(Item(desc: 'Material inventado número $i con una descripción bastante larga para que ocupe dos renglones en la tabla', qty: '${i % 4 + 1}', price: '${(i + 1) * 1234}'));
    }
    final b2 = await pdfPresupuesto(largo);
    expect(b2.length, greaterThan(b.length));
    final vacio = await pdfPresupuesto(Presupuesto.nuevo(hoy: DateTime(2026, 1, 1)));
    expect(String.fromCharCodes(vacio.take(5)), '%PDF-');
    Directory('test/capturas').createSync(recursive: true);
    File('test/capturas/presupuesto.pdf').writeAsBytesSync(b);
    File('test/capturas/presupuesto-largo.pdf').writeAsBytesSync(b2);
    File('test/capturas/presupuesto-vacio.pdf').writeAsBytesSync(vacio);
  });

  test('direcciones: calle, altura y piso/depto por separado', () {
    final a = partirDireccion('Ecuador 1460 15G');
    expect((a.calle, a.altura, a.depto), ('Ecuador', '1460', '15G'));
    final b = partirDireccion('Rodríguez Peña 1588 2-6');
    expect((b.calle, b.altura, b.depto), ('Rodríguez Peña', '1588', '2-6'));
    final c = partirDireccion('av corriente 2344 local 22');
    expect((c.calle, c.altura, c.depto), ('av corriente', '2344', 'local 22'));
    final d = partirDireccion('Av. 25 de Mayo 300 PB');
    expect((d.calle, d.altura, d.depto), ('Av. 25 de Mayo', '300', 'PB'));
    expect(partirDireccion('Sin número').altura, '');
    expect(textoDireccion('Ecuador', '1460', '15G'), 'Ecuador 1460 15G');
    expect(claveLugar('Rodríguez  PEÑA', '1588'), claveLugar('rodriguez peña', '1588'));
    expect(digitosTelefono('+54 9 11 4049-5618'), digitosTelefono('11 4049-5618'));
  });

  test('contactos y lugares frecuentes se arman solos, sin duplicar, y se corrigen a mano', () {
    final ed = baseDeEjemplo();
    // 9 presupuestos → 6 clientes y 6 lugares (dos «Clienta Inventada» en la misma casa = una)
    expect(ed.contactos.map((c) => c.nombre).toSet(), {'Clienta Inventada', 'Cliente de Prueba', 'Vecina del Ejemplo', 'Consorcio Ficticio', 'Señor de Mentira', 'Empresa Imaginaria SRL'});
    expect(ed.contactos, hasLength(6));
    expect(ed.lugares, hasLength(6));
    final clienta = ed.contactos.firstWhere((c) => c.nombre == 'Clienta Inventada');
    expect(clienta.telefono, '11 2222-3333');
    expect(clienta.direcciones.single.texto, 'Calle Falsa 123 4B');
    expect(ed.presupuestosDe(clienta), hasLength(2));
    // el consorcio: el mismo edificio, con y sin depto
    final consorcio = ed.contactos.firstWhere((c) => c.nombre == 'Consorcio Ficticio');
    expect(consorcio.direcciones.map((d) => d.texto).toSet(), {'Calle Inventada 1000 2A', 'Calle Inventada 1000'});
    final falsa = ed.lugarDe('calle falsa', '123')!;
    expect(falsa.link, contains('maps.google.com'));
    expect(ed.contactosEn(falsa).map((c) => c.nombre), ['Clienta Inventada']);
    expect(ed.presupuestosEn(falsa), hasLength(2));
    // aprender otra vez no duplica nada
    expect(ed.aprenderTodo(), isFalse);
    // el mismo nombre con OTRO teléfono y otra dirección: sigue siendo UN contacto (dic 2026,
    // Javier: «tiene que haber un solo contacto»): suma la dirección y el otro teléfono va a sus
    // notas, sin pisar el suyo
    final otra = Presupuesto.nuevo()
      ..client['name'] = 'Clienta Inventada'
      ..client['phone'] = '11 9999-8888'
      ..client['address'] = 'Otra Calle 99';
    expect(ed.aprender(otra), isTrue);
    expect(ed.contactos.where((c) => c.nombre == 'Clienta Inventada'), hasLength(1));
    final unica = ed.contactos.firstWhere((c) => c.nombre == 'Clienta Inventada');
    expect(unica.telefono, '11 2222-3333');
    expect(unica.notas, contains('Otro teléfono: 11 9999-8888'));
    expect(unica.direcciones.map((d) => d.texto), containsAll(['Calle Falsa 123 4B', 'Otra Calle 99']));
    // la misma persona con un dato nuevo: se completa (sin pisar)
    final misma = Presupuesto.nuevo()
      ..client['name'] = 'clienta inventada'
      ..client['phone'] = '+54 9 11 2222-3333'
      ..client['email'] = 'clienta@ejemplo.com';
    ed.aprender(misma);
    expect(unica.email, 'clienta@ejemplo.com');
    expect(unica.nombre, 'Clienta Inventada');
    // eliminado a mano: no se vuelve a aprender
    final vecina = ed.contactos.firstWhere((c) => c.nombre == 'Vecina del Ejemplo');
    ed.eliminarContacto(vecina);
    ed.aprenderTodo();
    expect(ed.contactos.any((c) => c.nombre == 'Vecina del Ejemplo'), isFalse);
    expect(ed.enPapelera, 0, reason: 'la papelera es solo de presupuestos');
    expect(ed.papelera, isEmpty);
    // corregir la calle de un lugar corrige las direcciones de sus contactos
    final vieja = falsa.clave;
    falsa.calle = 'Calle Falsa Corregida';
    ed.guardarLugar(falsa, claveVieja: vieja);
    expect(unica.direcciones.map((d) => d.texto), contains('Calle Falsa Corregida 123 4B'));
    ed.dispose();
  });

  test('la PC y el celular aprenden el mismo cliente por su cuenta: el mismo id (no se duplica al sincronizar)', () {
    final a = baseDeEjemplo(), b = baseDeEjemplo();
    expect(a.contactos.map((c) => c.id).toSet(), b.contactos.map((c) => c.id).toSet());
    expect(a.lugares.map((l) => l.id).toSet(), b.lugares.map((l) => l.id).toSet());
    expect(a.contactos.every((c) => idValido.hasMatch(c.id)), isTrue);
  });

  test('respaldo y archivo: contactos y lugares van y vuelven; un archivo de antes los arma solo', () async {
    final dir = Directory.systemTemp.createTempSync('presu_frec_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final ed = baseDeEjemplo();
    ed.contactos.first.notas = 'Nota a mano';
    final b = leerBase(jsonDecode(ed.respaldoTexto()))!;
    expect(b.contactos, hasLength(6));
    expect(b.lugares, hasLength(6));
    expect(b.contactos.first.notas, 'Nota a mano');
    // un archivo de la versión anterior (sin contactos ni lugares): al abrir se arman
    final viejo = jsonDecode(ed.respaldoTexto()) as Map<String, dynamic>
      ..remove('contactos')
      ..remove('lugares');
    final a = Almacen(dir.path);
    a.escribir(jsonEncode(viejo));
    final ed2 = Editor(almacen: a)..abrir();
    expect(ed2.contactos, hasLength(6));
    expect(ed2.lugares, hasLength(6));
    // y quedan guardados
    final ed3 = Editor(almacen: a)..abrir();
    expect(ed3.contactos, hasLength(6));
    // datos raros no rompen nada
    final raro = leerBase({'type': formatoBase, 'contactos': [5, {'nombre': ''}, {'nombre': 'Ok', 'direcciones': 'x', 'id': '../x'}], 'lugares': [{'calle': 'Sola'}, 'x']})!;
    expect(raro.contactos.single.nombre, 'Ok');
    expect(idValido.hasMatch(raro.contactos.single.id), isTrue);
    expect(raro.lugares.single.calle, 'Sola');
    ed.dispose();
    ed2.dispose();
    ed3.dispose();
  });

  test('auditoría: horas del futuro, historial raro y cambios que siempre ganan', () {
    final ahora = DateTime.now().millisecondsSinceEpoch;
    // un presupuesto con la hora del año 2090 (archivo tocado a mano o reloj mal puesto) → «ahora»
    final futuro = DateTime(2090).millisecondsSinceEpoch;
    final l = leerPresupuesto({...ejemploJsonDe(), 'modificado': futuro, 'creado': futuro})!.p;
    expect(l.modificado, lessThan(ahora + 60000));
    expect(horaValida(ahora + 3600000), ahora + 3600000, reason: 'una hora de diferencia entre aparatos se respeta');
    expect(horaValida(-5), isNull);
    expect(horaValida('123'), isNull);
    expect(horaValida(double.nan), isNull);
    // un cambio siempre queda DESPUÉS del anterior, aunque la hora del aparato haya ido para atrás
    final ed = Editor(inicial: l);
    l.modificado = ahora + 3600000;
    final antes = l.modificado;
    ed.cambiarEstado(l, 'pausado');
    expect(l.modificado, greaterThan(antes));
    // eliminar y restaurar: restaurado queda después de la marca de borrado
    ed.eliminar(l);
    final t = (ed.borrados['p:${l.id}']!['t'] as num).toInt();
    expect(t, greaterThan(antes));
    ed.restaurar(l.id);
    expect(ed.lista.single.modificado, greaterThan(t));
    // historial: lo raro se descarta, lo bueno se valida y queda con su forma
    final b = leerBase({
      'type': formatoBase,
      'historial': [
        5,
        {'clave': 7, 'v': {}},
        {1: 2},
        {'clave': 'p:abc', 'm': 'x', 'cuando': futuro, 'v': {...ejemploJsonDe(), 'job': 'no', 'items': 'no'}},
        {'clave': 'c:abc', 'v': {'nombre': 'Ok', 'telefono': List.filled(50000, 'x').join()}},
        {'clave': 'd:datos', 'v': {'misDatos': {'name': 'Yo', 'raro': [[[[['muy hondo']]]]]}}},
        {'clave': 'zz', 'v': {'a': 1}},
      ],
      'borrados': {'p:xyz': {'t': futuro}, 'p:abc': {'t': 'mañana'}},
      'marcaDatos': futuro,
    })!;
    expect(b.historial.map((h) => h['clave']), ['p:abc', 'c:abc', 'd:datos']);
    expect(b.historial.first['cuando'], lessThan(ahora + 60000));
    expect(b.historial.first['m'], 0);
    expect(((b.historial[1]['v'] as Map)['telefono'] as String).length, lessThanOrEqualTo(maxTexto));
    expect(jsonEncode(b.historial), isNot(contains('muy hondo')));
    expect(b.borrados.keys, ['p:xyz']);
    expect(b.borrados['p:xyz']!['t'], lessThan(ahora + 60000));
    expect(b.marcaDatos, lessThan(ahora + 60000));
    ed.dispose();
  });

  test('matrícula: solo sale en la hoja con la casilla marcada y si está cargada', () {
    final p = leerPresupuesto(ejemploJsonDe())!.p;
    p.me['license'] = 'COPIME (credencial de prueba)';
    p.me['licenseLink'] = 'copime.org.ar/verificacion';
    expect(Hoja(p).izquierda.lineas.any((l) => l.etiqueta == 'Matrícula'), isFalse);
    final ed = Editor(inicial: p);
    ed.ponerMatricula(true);
    final linea = Hoja(p).izquierda.lineas.firstWhere((l) => l.etiqueta == 'Matrícula');
    expect(linea.valor, 'COPIME (credencial de prueba)');
    expect(linea.link, 'https://copime.org.ar/verificacion');
    // va y vuelve en el .json
    final otra = leerPresupuesto(jsonDecode(p.toJsonTexto()))!.p;
    expect(otra.conMatricula, isTrue);
    expect(otra.me['license'], 'COPIME (credencial de prueba)');
    // sin la matrícula cargada, la casilla no agrega nada
    p.me['license'] = '';
    expect(Hoja(p).izquierda.lineas.any((l) => l.etiqueta == 'Matrícula'), isFalse);
    ed.dispose();
  });

  test('prompt para la IA: la tabla AAIERIC y los datos de hoy en su lugar', () {
    final ed = baseDeEjemplo();
    ed.misDatos['license'] = 'COPIME (de prueba)';
    final base = File('assets/presupuestos/prompt_ia.txt').readAsStringSync();
    final tabla = File('assets/presupuestos/tabla_aaieric.txt').readAsStringSync();
    final t = armarPromptIA(base, tabla, ed, ahora: DateTime(2026, 12, 11));
    expect(t, isNot(contains('{{')));
    expect(t, contains('NOVIEMBRE 2025'));
    expect(t, contains('Toma doble ...'));
    expect(t, contains('viernes 11 de diciembre de 2026 (2026-12-11)'));
    expect(t, contains('• Clienta Inventada — Calle Falsa 123 4B'));
    expect(t, contains('Instalación de tira LED en la cocina'));
    expect(t, contains('Matrícula: COPIME (de prueba)'));
    expect(t, contains('Se acepta cualquier método de pago.'));
    // las PARTES en orden
    final orden = [for (final n in ['PARTE 1.', 'PARTE 8.', 'PARTE 9.', 'PARTE 10.', 'PARTE 11.']) t.indexOf('\n$n')];
    expect(orden.every((x) => x > 0), isTrue);
    expect([...orden]..sort(), orden);
    ed.dispose();
  });

  test('pegar de la IA: tolera lo que agregan los chats, completa con los contactos y actualiza el mismo', () {
    final ed = baseDeEjemplo();
    const codigo = r"""Acá va el presupuesto:
```json
{
  “registro”: “presupuestos-jb”,
  "version": 1,
  "presupuesto": {
    "codigo": "ia-k7m2q9",
    "titulo": "Instalación de 4 tomacorrientes en el living",
    "fecha": "2026-12-11",
    "descripcion": "Se instalarán cuatro tomacorrientes.\nNo incluye materiales.",
    "cliente": {"nombre": "clienta inventada", "direccion": "", "telefono": ""},
    "items": [
      {"descripcion": "Instalación de tomacorriente doble", "cantidad": 4, "precio": 89000},
      {"descripcion": "Visita y diagnóstico", "cantidad": 1, "precio": "$43.000"},
      {"descripcion": "Caja de luz", "cantidad": 2, "precio": 0},
    ],
    "aclaraciones": ["Presupuesto válido por 15 días", "Se acepta cualquier método de pago."],
    "matricula": true,
  }
}
```
Cualquier cosa me decís.""";
    final l = leerCodigoIA(codigo, ed);
    expect(l, isA<LecturaIA>());
    l as LecturaIA;
    final p = l.presupuesto;
    expect(l.existente, isNull);
    expect(p.id, 'ia-k7m2q9');
    expect(p.estado, 'borrador');
    expect(p.job['title'], 'Instalación de 4 tomacorrientes en el living');
    expect(p.job['description'], contains('\n'));
    // el cliente de siempre: el nombre como está guardado, su teléfono y su dirección con el link
    expect(p.client['name'], 'Clienta Inventada');
    expect(p.client['phone'], '11 2222-3333');
    expect(p.client['address'], 'Calle Falsa 123 4B');
    expect(p.client['mapLink'], contains('maps.google.com'));
    expect(p.items.map((i) => (i.qty, i.price)).toList(), [('4', '89.000'), ('', '43.000'), ('2', '')]);
    expect(p.total, 4 * 89000 + 43000);
    expect(l.avisos.where((a) => a.contains('Caja de luz')), hasLength(1));
    expect(l.avisos.where((a) => a.contains('matrícula')), hasLength(1), reason: 'la IA la marcó y no está cargada');
    // las aclaraciones de siempre + la nueva, sin repetir
    expect(p.extras.map((e) => e.text), [...ed.aclaraciones.map((e) => e.text), 'Presupuesto válido por 15 días']);
    expect(p.conMatricula, isTrue);
    expect(p.me['name'], ed.misDatos['name']);
    // se agrega y se abre
    ed.agregarDeIA(p);
    expect(ed.actual, same(p));
    expect(ed.lista.first, same(p));
    ed.cambiarEstado(p, 'enviado');
    // la IA lo corrigió: el mismo "codigo" ACTUALIZA ese (con su estado), no crea otro
    final l2 = leerCodigoIA(codigo.replaceAll('89000', '95000'), ed) as LecturaIA;
    expect(l2.existente, same(p));
    expect(l2.presupuesto.estado, 'enviado');
    final n = ed.lista.length;
    ed.agregarDeIA(l2.presupuesto);
    expect(ed.lista.length, n);
    expect(ed.lista.where((x) => x.id == 'ia-k7m2q9').single.total, 4 * 95000 + 43000);
    expect(ed.actual!.total, 4 * 95000 + 43000);
    // eliminado y pegado otra vez: va como uno nuevo (no revive lo de la papelera)
    ed.eliminar(ed.actual!);
    ed.agregarDeIA((leerCodigoIA(codigo, ed) as LecturaIA).presupuesto);
    expect(ed.actual!.id, isNot('ia-k7m2q9'));
    // lo que no es un código
    expect(leerCodigoIA('hola', ed), isA<String>());
    expect(leerCodigoIA('{"registro": "gastos-jb", "movimientos": []}', ed), contains('otra app'));
    expect(leerCodigoIA('{"registro": "presupuestos-jb"}', ed), isA<String>());
    expect(leerCodigoIA('x' * (iaMaxTexto + 1), ed), isA<String>());
    // un "codigo" raro no se usa como id
    final raro = leerCodigoIA('{"registro":"presupuestos-jb","presupuesto":{"codigo":"../../x","items":[{"descripcion":"A","precio":1000}]}}', ed) as LecturaIA;
    expect(idValido.hasMatch(raro.presupuesto.id), isTrue);
    expect(raro.presupuesto.id, isNot(contains('/')));
    ed.dispose();
  });

  group('auditoría final: guardar, exportar e importar sin perder nada', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('presu_audit_'));
    tearDown(() {
      try {
        Process.runSync('chmod', ['-R', 'u+rw', dir.path]);
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });

    /// Una base con de todo: papelera, contactos con notas, matrícula, En pausa, historial.
    Editor completa() {
      final ed = baseDeEjemplo();
      ed.misDatos['license'] = 'COPIME (de prueba)';
      ed.misDatos['licenseLink'] = 'copime.org.ar/verificacion';
      ed.lista.first.conMatricula = true;
      ed.cambiarEstado(ed.lista[1], 'pausado');
      ed.eliminar(ed.lista.last);
      ed.contactos.first.notas = 'Llamar antes de ir';
      ed.lugares.first.notas = 'Portero 4B';
      ed.historial.add({'clave': 'p:${ed.lista.first.id}', 'm': 1, 'cuando': 2, 'v': ed.lista.first.toJsonBase()});
      return ed;
    }

    String sinHora(Map<String, dynamic> b) => jsonEncode({...b}..remove('savedAt'));

    test('respaldo → importar «Reemplazar todo» en una app vacía: queda EXACTAMENTE igual', () {
      final ed = completa();
      final texto = ed.respaldoTexto();
      final otra = Editor();
      otra.importarBase(leerBase(jsonDecode(texto))!, reemplazar: true);
      expect(sinHora(otra.base()), sinHora(ed.base()));
      expect(resumenRespaldo(leerBase(jsonDecode(texto))), resumenRespaldo(leerBase(otra.base())));
      expect(resumenRespaldo(leerBase(ed.base())), contains('1 en la papelera'));
      // y el archivo de datos, igual: guardar y volver a abrir
      final a = Almacen(dir.path);
      final e1 = Editor(almacen: a)..importarBase(leerBase(jsonDecode(texto))!, reemplazar: true);
      e1.guardarAhora();
      final e2 = Editor(almacen: Almacen(dir.path))..abrir();
      expect(sinHora(e2.base()), sinHora(ed.base()));
      for (final e in [ed, otra, e1, e2]) {
        e.dispose();
      }
    });

    test('un .json que no es de la app NO se toma como vacío (no se pisa): se aparta y se abre la copia', () {
      final a = Almacen(dir.path);
      final ed = completa();
      a.escribir(jsonEncode(ed.base()));
      final buena = a.copiaAntesDe('prueba');
      expect(buena, isNotNull);
      // el archivo pasa a ser un .json válido pero de otra cosa
      a.archivo.writeAsStringSync('{"type": "otra_cosa", "datos": [1, 2, 3]}');
      final e2 = Editor(almacen: Almacen(dir.path))..abrir();
      expect(e2.lista.length, ed.lista.length, reason: 'abrió la copia');
      final apartados = dir.listSync().where((f) => f.path.contains('dañado')).toList();
      expect(apartados, hasLength(1));
      expect(File(apartados.single.path).readAsStringSync(), contains('otra_cosa'), reason: 'nunca se borra nada');
      ed.dispose();
      e2.dispose();
    });

    test('archivo trabado por otro programa: la app no lo aparta ni lo pisa', () {
      final a = Almacen(dir.path);
      final ed = completa();
      a.escribir(jsonEncode(ed.base()));
      final antes = a.archivo.readAsStringSync();
      Process.runSync('chmod', ['000', a.archivo.path]);
      var trabado = true;
      try {
        a.archivo.readAsStringSync();
        trabado = false; // (como root se puede leer igual: no hay cómo probarlo)
      } catch (_) {}
      if (!trabado) return;
      final e2 = Editor(almacen: Almacen(dir.path))..abrir();
      expect(e2.trabado, isNotNull);
      expect(e2.errorAlGuardar, isTrue);
      e2.nuevo();
      e2.guardarAhora();
      Process.runSync('chmod', ['644', a.archivo.path]);
      expect(a.archivo.readAsStringSync(), antes, reason: 'no se pisó');
      expect(dir.listSync().any((f) => f.path.contains('dañado')), isFalse, reason: 'trabado no es dañado');
      ed.dispose();
      e2.dispose();
    });

    test('«Reemplazar todo»: lo de ahora que no está en el respaldo va a la papelera', () {
      final ed = baseDeEjemplo();
      final viejo = leerBase(jsonDecode(ed.respaldoTexto()))!;
      final extra = Presupuesto.nuevo()..job['title'] = 'Hecho después del respaldo';
      ed.sumar([extra]);
      ed.importarBase(viejo, reemplazar: true);
      expect(ed.lista.any((x) => x.id == extra.id), isFalse);
      expect(ed.papelera.map((x) => x.p.job['title']), contains('Hecho después del respaldo'));
      ed.restaurar(extra.id);
      expect(ed.lista.any((x) => x.id == extra.id), isTrue);
      ed.dispose();
    });

    test('«Sumar» un respaldo viejo no revive lo que se eliminó después', () {
      final ed = baseDeEjemplo();
      final viejo = leerBase(jsonDecode(ed.respaldoTexto()))!;
      final x = ed.lista.first;
      ed.eliminar(x);
      final r = ed.importarBase(viejo, reemplazar: false);
      expect(ed.lista.any((y) => y.id == x.id), isFalse);
      expect(ed.papelera.any((y) => y.p.id == x.id), isTrue);
      expect(r.nuevos, 0);
      // pero un .json SUELTO de ese presupuesto, elegido a propósito, sí lo trae
      final s = ed.sumar([leerPresupuesto(jsonDecode(x.toJsonTexto()))!.p]);
      expect(s.nuevos, 1);
      expect(ed.lista.any((y) => y.id == x.id), isTrue);
      ed.dispose();
    });

    test('lo raro nunca rompe la lectura', () {
      for (final raro in <Object?>[
        null, 5, 'x', [], {'type': formatoBase, 'presupuestos': 'no'}, {'type': formatoBase, 'presupuestos': [5, null, {'client': 3}]},
        {'type': formatoBase, 'misDatos': [1], 'aclaraciones': {'a': 1}, 'borrados': [1], 'historial': 'x', 'contactos': {}, 'lugares': 3},
        {'type': formatoBase, 'presupuestos': [{'items': [{'price': {'a': 1}, 'qty': [1]}], 'extras': 'x', 'me': 'x', 'job': 7}]},
      ]) {
        expect(() => leerBase(raro), returnsNormally);
        expect(() => leerPresupuesto(raro), returnsNormally);
      }
    });
  });
}

Map<String, dynamic> ejemploJsonDe() => jsonDecode(File('test/presupuestos/datos/ejemplo.json').readAsStringSync()) as Map<String, dynamic>;
