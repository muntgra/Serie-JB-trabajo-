// PRUEBAS DE LA SINCRONIZACIÓN DE PUNTA A PUNTA (lib/datos/red.dart), en esta misma máquina:
// una «PC» (servidor) y un «celular» (cliente) hablando por 127.0.0.1, cada uno con su carpeta
// de datos temporal. Prueba el emparejamiento (código y link del QR), la firma, que se
// sincronice solo y al instante en los dos sentidos, el celular recién instalado, el freno de
// mano y que desconectar no borra nada. Solo datos inventados.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/presupuestos/datos/almacen.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/presupuesto.dart';
import 'package:serie_jb/presupuestos/datos/red.dart';

import 'ayuda.dart';

void main() {
  late Directory dir;
  late Editor regPc, regCel;
  late Sincronizador pc, cel;
  const total = 9;
  var armado = false;

  Future<Editor> nuevoReg(String nombre, {bool vacio = false}) async {
    final r = Editor(almacen: Almacen('${dir.path}/$nombre'))..abrir();
    if (!vacio) {
      final b = baseDeEjemplo();
      r.sumar(b.lista);
      r.misDatos = Map.of(b.misDatos);
      r.marcaDatos = 1;
      await r.guardarAhora();
    }
    return r;
  }

  Future<void> esperarLibre() async {
    for (var i = 0; i < 200 && cel.ocupado; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<void> emparejar() async {
    final encontrada = await cel.saludar('127.0.0.1');
    expect(encontrada, isNotNull);
    expect(await cel.emparejar(encontrada!, pc.asegurarCodigo()), isNull);
    await esperarLibre();
  }

  Future<void> armar({bool celularVacio = false}) async {
    // un puerto libre de esta máquina (el 47354 puede estar prestado a otra conexión en Linux)
    final libre = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    puertoSincro = libre.port;
    await libre.close();
    regPc = await nuevoReg('pc');
    regCel = await nuevoReg('cel', vacio: celularVacio);
    pc = Sincronizador(regPc, esServidor: true);
    cel = Sincronizador(regCel, esServidor: false);
    await pc.iniciar();
    await cel.iniciar();
    cel.miNombre = 'Celular';
    expect(pc.activa, isFalse, reason: 'viene apagada de fábrica');
    await pc.activar(true);
    expect(pc.servidorAndando, isTrue);
    armado = true;
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('red-');
  });

  tearDown(() async {
    if (!armado) return dir.deleteSync(recursive: true);
    armado = false;
    await pc.activar(false);
    await cel.activar(false);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    regPc.dispose();
    regCel.dispose();
    dir.deleteSync(recursive: true);
  });

  Future<bool> llega(bool Function() cond, {int segundos = 8}) async {
    for (var i = 0; i < segundos * 10; i++) {
      if (cond()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return cond();
  }

  bool tiene(Editor r, String id) => r.lista.any((p) => p.id == id);
  String agregar(Editor r, String titulo) {
    final x = Presupuesto.nuevo()..job['title'] = titulo;
    r.sumar([x]);
    return x.id;
  }

  test('emparejar: código equivocado no, código bueno sí, y no se puede usar dos veces', () async {
    await armar();
    final encontrada = (await cel.saludar('127.0.0.1'))!;
    expect(encontrada.protocolo, protocoloSincro);
    final codigo = pc.asegurarCodigo();
    expect(await cel.emparejar(encontrada, codigo == '123456' ? '654321' : '123456'), contains('no coincide'));
    expect(await cel.emparejar(encontrada, codigo), isNull);
    await esperarLibre();
    expect(pc.pares.single.nombre, 'Celular');
    expect(cel.pares.single.id, pc.miId);
    expect(await cel.emparejar(encontrada, codigo), contains('ya venció'));
    // la clave secreta queda en sincronizacion.json, nunca en el respaldo ni en presupuestos.json
    final secreto = pc.pares.single.secreto;
    expect(File('${dir.path}/pc/sincronizacion.json').readAsStringSync(), contains(secreto));
    expect(regPc.respaldoTexto(), isNot(contains(secreto)));
    await regPc.guardarAhora();
    expect(File('${dir.path}/pc/presupuestos.json').readAsStringSync(), isNot(contains(secreto)));
  });

  test('ida y vuelta: lo nuevo de cada lado llega al otro y quedan iguales (también en el disco)', () async {
    await armar();
    await emparejar();
    final idCel = agregar(regCel, 'Hecho en el celular');
    final idPc = agregar(regPc, 'Hecho en la PC');
    final borrado = regPc.lista.firstWhere((p) => p.id.startsWith('ejemplo-'));
    regPc.eliminar(borrado);
    // ni hace falta tocar «Sincronizar ahora»: se juntan solos
    expect(await llega(() => tiene(regCel, idPc) && tiene(regPc, idCel) && !tiene(regCel, borrado.id)), isTrue);
    await Future<void>.delayed(const Duration(seconds: 2));
    await esperarLibre();
    expect(regPc.lista.length, total + 1);
    expect(regCel.lista.length, total + 1);
    expect(regCel.enPapelera, 1);
    expect(pc.aviso, contains('presupuesto nuevo'));
    // quedó grabado en el disco de los dos, con su copia «antes de sincronizar»
    await regPc.guardarAhora();
    await regCel.guardarAhora();
    expect(File('${dir.path}/pc/presupuestos.json').readAsStringSync(), contains(idCel));
    expect(File('${dir.path}/cel/presupuestos.json').readAsStringSync(), contains(idPc));
    bool copia(Editor r) => r.almacen!.dirCopias.listSync().any((f) => f.path.contains('antes-de-sincronizar'));
    expect(copia(regPc), isTrue);
    expect(copia(regCel), isTrue);
    // otra vez: nada que hacer
    expect(await cel.sincronizar(), 'Todo al día.');
  });

  test('un celular recién instalado se conecta y queda igual a la PC', () async {
    await armar(celularVacio: true);
    expect(regCel.virgen, isTrue);
    await emparejar();
    expect(await llega(() => regCel.lista.length == total), isTrue);
    await esperarLibre();
    expect(regPc.lista.length, total);
    expect(regCel.misDatos['name'], 'Electricista de Ejemplo');
  });

  test('un aparato no emparejado (o con otra clave) no puede pedir nada', () async {
    await armar();
    await emparejar();
    final intruso = Sincronizador(baseDeEjemplo(), esServidor: false);
    intruso.activa = true;
    intruso.miId = cel.miId; // se hace pasar por el celular, pero no tiene la clave
    intruso.pares.add(ParSincro(id: pc.miId, nombre: 'PC', secreto: 'otra-clave', ip: '127.0.0.1'));
    expect(await intruso.sincronizar(), contains('no reconoce'));
  });

  test('un aparato desconocido del Wi-Fi: no puede adivinar el código ni mandar datos', () async {
    await armar();
    final antes = regPc.lista.length;
    final encontrada = (await cel.saludar('127.0.0.1'))!;
    final codigo = pc.asegurarCodigo();
    // 5 intentos equivocados y el código se anula (aunque después pruebe el bueno)
    for (var i = 0; i < 5; i++) {
      final malo = ((int.parse(codigo) + 1 + i) % 900000 + 100000).toString();
      expect(await cel.emparejar(encontrada, malo), isNotNull);
    }
    expect(await cel.emparejar(encontrada, codigo), isNotNull);
    expect(pc.pares, isEmpty);
    // pedidos directos, sin firma, de un aparato que no está conectado: se rechazan sin leerlos
    final http = HttpClient();
    for (final ruta in ['/estado', '/aplicar', '/esperar']) {
      final q = await http.post('127.0.0.1', puertoSincro, ruta);
      q.headers.set('x-aparato', 'intruso');
      q.add(List.filled(1024 * 1024, 65)); // 1 MB de basura
      try {
        final r = await q.close();
        expect(r.statusCode, 401, reason: ruta);
        await r.drain<void>();
      } on SocketException {
        // (la PC puede cortar la conexión antes de que termine de mandar: también es un rechazo)
      } on HttpException {
        // idem
      }
    }
    http.close(force: true);
    expect(regPc.lista.length, antes);
  });

  test('instantáneo: lo que se carga en el celular llega solo a la PC', () async {
    await armar();
    await emparejar();
    final id = agregar(regCel, 'Llega solo');
    expect(await llega(() => tiene(regPc, id), segundos: 15), isTrue, reason: 'celular: ${cel.problema} / ${cel.ultimo?.texto} / ocupado ${cel.ocupado}');
    expect(await llega(() => (pc.aviso ?? '').contains('presupuesto nuevo')), isTrue, reason: 'PC: ${pc.aviso}');
  });

  test('instantáneo: lo que se carga en la PC llega solo al celular (llamada en espera), y lo eliminado también', () async {
    await armar();
    await emparejar();
    await Future<void>.delayed(const Duration(milliseconds: 800)); // que el celular quede esperando
    expect(pc.estado, EstadoSincro.alDia);
    final id = agregar(regPc, 'Desde la PC');
    expect(await llega(() => tiene(regCel, id)), isTrue);
    regPc.eliminar(regPc.lista.firstWhere((p) => p.id == id));
    expect(await llega(() => !tiene(regCel, id)), isTrue);
  });

  test('editar el presupuesto abierto en el celular mientras llega algo de la PC no pierde nada', () async {
    await armar();
    await emparejar();
    final x = regCel.lista.first;
    regCel.abrirPresupuesto(x);
    x.job['description'] = 'Escrito en el celular';
    regCel.cambio();
    final id = agregar(regPc, 'Mientras tanto en la PC');
    expect(await llega(() => tiene(regCel, id) && regPc.lista.any((p) => p.id == x.id && p.job['description'] == 'Escrito en el celular')), isTrue);
    // el abierto sigue siendo el mismo objeto (el formulario no se pierde)
    expect(identical(regCel.actual, x), isTrue);
  });

  test('freno de mano: muchos eliminados no se hacen solos; con confirmación sí', () async {
    await armar();
    await emparejar();
    for (final p in regCel.lista.take(7).toList()) {
      regCel.eliminar(p);
    }
    // sola (sin nadie que confirme) no lo hace
    expect(await llega(() => (cel.problema ?? '').contains('borrar de golpe')), isTrue);
    await esperarLibre();
    expect(regPc.lista.length, total);
    // le pregunta al usuario y dice que no
    cel.preguntar = (_) async => false;
    await esperarLibre();
    expect(await cel.sincronizar(auto: true), contains('Cancelaste'));
    await esperarLibre();
    expect(regPc.lista.length, total);
    // «Sincronizar ahora» vuelve a preguntar, y ahora dice que sí
    await esperarLibre();
    await cel.sincronizar(confirmar: (r) async => r.enB.movBorrados == 7);
    expect(regPc.lista.length, total - 7);
    expect(regPc.enPapelera, 7, reason: 'lo eliminado queda en la papelera de la PC');
  });

  test('desconectar no borra ningún dato', () async {
    await armar();
    await emparejar();
    cel.olvidar(cel.pares.single);
    pc.olvidar(pc.pares.single);
    expect(regCel.lista.length, total);
    expect(regPc.lista.length, total);
    expect(cel.estado, EstadoSincro.sinConectar);
  });

  test('el link del QR se lee bien y conecta (y no acepta el QR de otra app JB)', () async {
    await armar();
    final link = pc.linkConexion(['127.0.0.1']);
    expect(link, startsWith('seriejbpresupuestos://conectar?'));
    final l = Sincronizador.leerLink(Uri.parse(link))!;
    expect(l.codigo, pc.codigo);
    expect(l.ips, ['127.0.0.1']);
    expect(await cel.conectarConLink(Uri.parse(link)), isNull);
    await esperarLibre();
    expect(cel.pares.single.id, pc.miId);
    expect(Sincronizador.leerLink(Uri.parse('https://ejemplo.com')), isNull);
    expect(Sincronizador.leerLink(Uri.parse(link.replaceFirst('seriejbpresupuestos', 'seriejbgastos'))), isNull);
  });

  test('los puertos son propios (ni los de una app JB suelta ni los de otra sección de Serie JB)', () {
    final otros = {47321, 47322, 47323, 47333, 47334, 47335, 47343, 47344, 47345, 47353, 47354, 47355, 47360, 47361, 47362, 47364, 47365};
    expect(otros.contains(47367), isFalse);
    expect(otros.contains(puertoBuscar), isFalse);
    expect(puertoBuscar, 47368);
  });

  test('la PC solo le contesta a la red de la casa', () {
    for (final ip in ['192.168.0.10', '10.0.0.5', '172.16.3.4', '172.31.255.1', '127.0.0.1', '169.254.1.1']) {
      expect(esDeLaCasa(InternetAddress(ip)), isTrue, reason: ip);
    }
    for (final ip in ['8.8.8.8', '181.45.10.2', '172.32.0.1', '100.64.0.1', '200.1.1.1']) {
      expect(esDeLaCasa(InternetAddress(ip)), isFalse, reason: ip);
    }
    expect(esDeLaCasa(null), isFalse);
  });
}
