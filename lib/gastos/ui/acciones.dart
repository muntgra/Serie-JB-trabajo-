// =====================================================================================
//  ACCIONES — respaldo .json, importar y PDF (las usa el panel ☰)
// =====================================================================================
//  · exportarRespaldo(): pregunta DÓNDE guardarlo («Guardar como» de Windows o de Android, donde
//    también aparece Google Drive). El nombre lleva solo el MES y el año
//    («Gastos e Importes - Respaldo 2026-12.json»): así, en la PC, al guardarlo en la misma carpeta
//    de respaldo Windows ofrece REEMPLAZAR el de ese mes en vez de ir juntando archivos.
//  · importarRespaldo(): valida el archivo (parsearRespaldo) y pregunta Sumar / Reemplazar /
//    Cancelar; después avisa con «Deshacer». Queda guardado al instante.
//  · abrirPdf(): ventana de opciones (año, mes o año completo, qué incluir) → «Guardar PDF»
//    pregunta dónde guardarlo; «Imprimir» abre el cuadro de impresión.
//  (Las copias internas por día y por mes las sigue haciendo el Almacen, en silencio, pero NO hay
//  botón para restaurarlas: el dueño no quiere arriesgarse a pisar sus datos por un toque.
//  Solo se usan solas si el archivo principal aparece dañado al abrir.)
// =====================================================================================

import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../datos/gastos.dart';
import '../datos/reporte.dart';
import '../datos/respaldo.dart';
import '../datos/util.dart';
import 'estilo.dart';
import 'iconos.dart';
import '../../serie/carpetas.dart';

/// Carpeta Descargas de Windows (o la que se indique en GASTOS_DESCARGAS, para las pruebas).
String carpetaDescargas() {
  final o = Platform.environment['GASTOS_DESCARGAS'];
  if (o != null && o.isNotEmpty) return o;
  final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '.';
  return '$home${Platform.pathSeparator}Downloads';
}

/// Nombre del respaldo: solo mes y año (para poder reemplazar el del mes en la carpeta de respaldo).
String nombreRespaldo([DateTime? d]) => 'Gastos e Importes - Respaldo ${iso(d ?? DateTime.now()).substring(0, 7)}.json';

/// «Guardar como…» de Android (ACTION_CREATE_DOCUMENT, hecho en MainActivity.kt). Devuelve el
/// nombre con el que quedó, o null si se canceló. Android no pisa archivos: agrega « (1)».
const _canalGuardar = MethodChannel('gastos/guardar_como');
Future<String?> _guardarComoAndroid(String nombre, String tipo, List<int> bytes) =>
    _canalGuardar.invokeMethod<String>('guardar', {'nombre': nombre, 'tipo': tipo, 'bytes': Uint8List.fromList(bytes)});

/// El cuadro «Guardar como» de Windows. En una variable solo para que las pruebas comprueben que
/// se abre al tocar «Guardar PDF» / «Exportar respaldo».
Future<FileSaveLocation?> Function({String? suggestedName, String? initialDirectory, List<XTypeGroup> acceptedTypeGroups, String? confirmButtonText}) pedirDondeGuardar = getSaveLocation;

/// Escribe en la ruta elegida en la PC. Si falla (casi siempre: el archivo está abierto en otro
/// programa, como el lector de PDF), lo dice claro.
Future<bool> _escribirEnPc(BuildContext context, String ruta, List<int> bytes) async {
  try {
    File(ruta).writeAsBytesSync(bytes, flush: true);
    return true;
  } catch (e) {
    if (context.mounted) await dialogo(context, 'No se pudo guardar', 'Si ese archivo está abierto en otro programa (por ejemplo, el lector de PDF), cerralo y probá de nuevo, o guardalo con otro nombre.\n\nDetalle: $e');
    return false;
  }
}

/// Guarda un archivo donde el usuario elija (PC o celular). Devuelve el nombre o null.
Future<String?> guardarComo(BuildContext context, {required String nombre, required String extension, required String tipo, required String etiqueta, required List<int> bytes}) async {
  if (Platform.isAndroid) {
    try {
      return await _guardarComoAndroid(nombre, tipo, bytes);
    } catch (e) {
      if (context.mounted) await dialogo(context, 'No se pudo guardar', 'Detalle: $e');
      return null;
    }
  }
  // (cada tipo de archivo de Gastos recuerda su última carpeta: lib/serie/carpetas.dart)
  final clave = 'gastos.$extension';
  final loc = await pedirDondeGuardar(
    suggestedName: nombre,
    initialDirectory: CarpetasRecordadas.deO(clave, carpetaDescargas()),
    acceptedTypeGroups: [XTypeGroup(label: etiqueta, extensions: [extension])],
    confirmButtonText: 'Guardar',
  );
  if (loc == null || !context.mounted) return null;
  var ruta = loc.path;
  if (!ruta.toLowerCase().endsWith('.$extension')) ruta += '.$extension';
  if (!await _escribirEnPc(context, ruta, bytes)) return null;
  CarpetasRecordadas.recordar(clave, ruta);
  return ruta.split(Platform.pathSeparator).last;
}

// ── Respaldo ────────────────────────────────────────────────────────────────────────

Future<void> exportarRespaldo(BuildContext context, Gastos s) async {
  await s.guardarAhora();
  if (!context.mounted) return;
  final n = await guardarComo(context, nombre: nombreRespaldo(), extension: 'json', tipo: 'application/json', etiqueta: 'Respaldo de gastos (.json)', bytes: utf8.encode(s.respaldoTexto()));
  if (n != null && context.mounted) aviso(context, 'Respaldo guardado: $n');
}

/// Para las pruebas: lo que devuelve el selector de archivos.
Future<XFile?> Function({List<XTypeGroup> acceptedTypeGroups, String? confirmButtonText, String? initialDirectory}) elegirArchivo = openFile;

Future<void> importarRespaldo(BuildContext context, Gastos s) async {
  final f = await elegirArchivo(
    acceptedTypeGroups: Platform.isAndroid
        ? const [XTypeGroup(label: 'Respaldo (.json)', mimeTypes: ['application/json', 'text/json', 'text/plain'], extensions: ['json'])]
        : const [XTypeGroup(label: 'Respaldo de gastos (.json)', extensions: ['json'])],
    confirmButtonText: 'Importar',
    initialDirectory: Platform.isAndroid ? null : CarpetasRecordadas.deO('gastos.json', carpetaDescargas()),
  );
  if (f == null || !context.mounted) return;
  CarpetasRecordadas.recordar('gastos.json', f.path);
  if (await f.length() > maxRespaldoBytes) {
    if (context.mounted) await dialogo(context, 'Archivo no válido', 'El archivo es demasiado grande para ser un respaldo de este registro.');
    return;
  }
  // (se lee en bytes y se decodifica a mano: un .json guardado con el Bloc de notas como «Unicode»
  // viene en UTF-16 y readAsString() lo rompía con un error en vez de leerlo)
  String texto;
  try {
    texto = decodificarTexto(await f.readAsBytes());
  } catch (_) {
    if (context.mounted) await dialogo(context, 'No se pudo leer el archivo', 'Probá copiándolo a otra carpeta (por ejemplo, Descargas) y volvé a importarlo.');
    return;
  }
  if (!context.mounted) return;
  await importarTexto(context, s, texto);
}

/// Texto de un archivo, venga en UTF-8 (con o sin BOM) o en UTF-16 (el «Unicode» del Bloc de notas).
String decodificarTexto(List<int> b) {
  if (b.length >= 2 && b[0] == 0xFF && b[1] == 0xFE) {
    return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) b[i] | (b[i + 1] << 8)]);
  }
  if (b.length >= 2 && b[0] == 0xFE && b[1] == 0xFF) {
    return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) (b[i] << 8) | b[i + 1]]);
  }
  return utf8.decode(b, allowMalformed: true).replaceFirst('\uFEFF', '');
}

/// Importa el contenido de un respaldo (separado para poder probarlo sin el cuadro de archivos).
Future<bool> importarTexto(BuildContext context, Gastos s, String texto) async {
  Future<bool> malo([String? msg]) async {
    await dialogo(context, 'Archivo no válido', msg ?? 'Ese archivo no es un respaldo de Gastos e Importes (.json).');
    return false;
  }

  LecturaRespaldo r;
  try {
    r = parsearRespaldo(jsonDecode(texto.replaceFirst('﻿', '')));
  } catch (_) {
    r = LecturaRespaldo.invalido();
  }
  if (r.otroTipo) return malo('Ese archivo es un respaldo de otro registro (no de Gastos e Importes). No se importó nada.');
  final b = r.respaldo;
  if (b == null) return malo();
  if (b.entries.isEmpty) {
    return malo(b.descartados > 0 ? 'El respaldo no tiene ningún movimiento válido (${b.descartados} descartados por datos incompletos). No se importó nada.' : 'El respaldo no tiene movimientos. No se importó nada.');
  }
  final tengo = {for (final e in s.entries) e['id'] as String: e};
  bool igual(Mov e) {
    final x = tengo[e['id']]!;
    return x['k'] == e['k'] && x['d'] == e['d'] && Gastos.monto(x) == Gastos.monto(e) && x['t'] == e['t'] && (x['hr'] ?? '') == (e['hr'] ?? '');
  }

  final nuevos = b.entries.where((e) => !tengo.containsKey(e['id'])).length;
  final iguales = b.entries.where((e) => tengo.containsKey(e['id']) && igual(e)).length;
  final distintos = b.entries.length - nuevos - iguales;
  if (!context.mounted) return false;
  final modo = await abrirVentana<String>(context, cerrarAfuera: true, builder: (c) => _Importar(total: b.entries.length, descartados: b.descartados, tengo: s.entries.length, nuevos: nuevos, iguales: iguales, distintos: distintos));
  if (modo == null || modo == 'cancel' || !context.mounted) return false;
  final antes = s.foto();
  final estabaVacio = s.entries.isEmpty;
  // copia del archivo tal como estaba (por si el «Deshacer» ya se fue cuando te das cuenta)
  if (!estabaVacio) {
    try {
      await s.guardarAhora();
      s.almacen?.copiaAntesDeImportar();
    } catch (_) {}
  }
  final entraron = s.importar(b, modo);
  await s.guardarAhora();
  if (!context.mounted) return true;
  avisoAccion(
    context,
    estabaVacio ? 'Respaldo importado: $entraron movimientos' : modo == 'replace' ? 'Respaldo importado: $entraron movimientos (reemplazó todo)' : 'Respaldo importado: $entraron nuevos${b.entries.length - entraron > 0 ? ', ${b.entries.length - entraron} ya estaban' : ''}',
    'Deshacer',
    () {
      s.volverAFoto(antes);
      aviso(context, 'Importación deshecha');
    },
  );
  return true;
}

/// Ventana «Importar respaldo»: dos opciones grandes y claras (Sumar / Reemplazar todo), cada una
/// con lo que va a pasar, y «Cancelar» abajo. Si el registro está vacío no hay nada que elegir: un
/// solo botón «Importar» (= reemplazar, para que entren también las categorías del respaldo tal cual).
/// Devuelve 'merge', 'replace' o null.
class _Importar extends StatelessWidget {
  const _Importar({required this.total, required this.descartados, required this.tengo, required this.nuevos, required this.iguales, required this.distintos});
  final int total, descartados, tengo, nuevos, iguales, distintos;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final vacio = tengo == 0;
    Widget opcion(String valor, List<String> icono, Color color, String titulo, String detalle) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: CajaPulsable(
            onTap: () => Navigator.of(context).pop(valor),
            color: p.oscuro ? Z.b(0.04) : Z.z50,
            hoverColor: p.oscuro ? Z.b(0.08) : Z.z100,
            border: p.borde,
            hoverBorder: color,
            radius: 16,
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: color.withValues(alpha: p.oscuro ? 0.18 : 0.12), borderRadius: BorderRadius.circular(12)),
                child: Center(child: Icono(icono, size: 20, color: color)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: ts(14.5, w: w7, c: p.fuerte)),
                  const SizedBox(height: 3),
                  Text(detalle, style: ts(12.5, c: p.suave, h: 1.4)),
                ]),
              ),
            ]),
          ),
        );
    final extra = [
      if (iguales > 0) '$iguales ya estaban',
      if (distintos > 0) '$distintos con el mismo id y otro contenido (queda el tuyo)',
    ];
    return CajaVentana(
      ancho: 440,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: p.oscuro ? const Color(0x4D1E3A8A) : const Color(0xFFDBEAFE), shape: BoxShape.circle),
            child: Center(child: Icono(IcG.inbox, size: 24, color: const Color(0xFF3B82F6))),
          ),
        ),
        const SizedBox(height: 16),
        Text('Importar respaldo', textAlign: TextAlign.center, style: ts(20, w: w7, c: p.fuerte)),
        const SizedBox(height: 6),
        Text(
          'El archivo tiene $total movimientos${descartados > 0 ? ' ($descartados descartados por datos incompletos)' : ''}.',
          textAlign: TextAlign.center,
          style: ts(14, c: p.suave, h: 1.4),
        ),
        const SizedBox(height: 20),
        if (vacio)
          Text('Tu registro está vacío: entran los $total movimientos con sus categorías y fuentes.', textAlign: TextAlign.center, style: ts(13, c: p.suave, h: 1.4))
        else ...[
          opcion('merge', IcG.plus, const Color(0xFF3B82F6), 'Sumar a lo que ya tengo',
              'Entran $nuevos nuevos${extra.isEmpty ? '' : ' (${extra.join(', ')})'}. Lo tuyo no se toca.'),
          opcion('replace', Ic.restaurar, const Color(0xFFF59E0B), 'Reemplazar todo',
              'Tus $tengo movimientos se cambian por los $total del respaldo. Se puede deshacer con «Deshacer» enseguida.'),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', onTap: () => Navigator.of(context).pop())),
          if (vacio) ...[
            const SizedBox(width: 12),
            Expanded(child: BotonCaja('Importar', onTap: () => Navigator.of(context).pop('replace'))),
          ],
        ]),
      ]),
    );
  }
}

// ── PDF ─────────────────────────────────────────────────────────────────────────────

Future<void> abrirPdf(BuildContext context, Gastos s) async {
  final o = await abrirVentana<(OpcionesPdf, bool)>(context, cerrarAfuera: true, builder: (c) => _Pdf(s: s));
  if (o == null || !context.mounted) return;
  final (op, imprimir) = o;
  try {
    final bytes = await pdfGastos(s, op);
    final nombre = nombrePdf(op);
    if (imprimir) {
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: nombre);
      return;
    }
    if (!context.mounted) return;
    final n = await guardarComo(context, nombre: '$nombre.pdf', extension: 'pdf', tipo: 'application/pdf', etiqueta: 'PDF', bytes: bytes);
    if (n != null && context.mounted) aviso(context, 'PDF guardado: $n');
  } catch (e) {
    if (context.mounted) await dialogo(context, 'No se pudo armar el PDF', 'Detalle: $e');
  }
}

class _Pdf extends StatefulWidget {
  const _Pdf({required this.s});
  final Gastos s;
  @override
  State<_Pdf> createState() => _PdfState();
}

class _PdfState extends State<_Pdf> {
  late final o = OpcionesPdf(year: widget.s.year, month: widget.s.month);

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final s = widget.s;
    final ys = {...s.entries.map((e) => int.parse((e['d'] as String).substring(0, 4))), s.year}.toList()..sort((a, b) => b - a);
    final l = movimientosPdf(s, o);
    final t = Gastos.totals(l);
    final ok = l.isNotEmpty && (o.monthly || o.cats || o.detail);
    final lbl = ts(11, w: w8, c: p.suave, ls: 1);
    Widget casilla(String texto, bool v, ValueChanged<bool> cambio, {bool apagada = false, String? sub}) => Opacity(
          opacity: apagada ? .45 : 1,
          child: Pulsable(
            onTap: apagada ? null : () => setState(() => cambio(!v)),
            builder: (c, h) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(color: v ? p.principal : Colors.transparent, borderRadius: BorderRadius.circular(5), border: Border.all(color: v ? p.principal : p.campoBorde, width: 1.5)),
                  child: v ? Center(child: Icono(IcG.check, size: 13, color: p.sobrePrincipal, grosor: 3)) : null,
                ),
                const SizedBox(width: 12),
                Flexible(child: Text.rich(TextSpan(children: [TextSpan(text: texto), if (sub != null) TextSpan(text: '  $sub', style: ts(12, w: w5, c: p.suave))]), style: ts(14, w: w6, c: p.fuerte))),
              ]),
            ),
          ),
        );
    return CajaVentana(
      ancho: 520,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Descargar PDF', style: ts(20, w: w8, c: p.fuerte, ls: -0.4))),
          BotonIcono(IcG.x, onTap: () => Navigator.of(context).pop(), tooltip: 'Cerrar'),
        ]),
        const SizedBox(height: 4),
        Text('Elegí qué va en el PDF. «Guardar PDF» te pregunta dónde guardarlo (el nombre ya viene puesto); «Imprimir» abre el cuadro de impresión.', style: ts(12.5, c: p.suave, h: 1.4)),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('AÑO', style: lbl),
              const SizedBox(height: 6),
              Desplegable<int>(valor: o.year, opciones: [for (final y in ys) (y, '$y')], onChanged: (v) => setState(() => o.year = v), titulo: 'Año'),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('PERÍODO', style: lbl),
              const SizedBox(height: 6),
              Desplegable<int>(valor: o.month, opciones: [(0, 'Año completo'), for (var m = 1; m <= 12; m++) (m, meses[m - 1])], onChanged: (v) => setState(() => o.month = v), titulo: 'Período'),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Text('INCLUIR', style: lbl),
        Row(children: [
          Expanded(child: casilla('Gastos', o.g, (v) => o.g = v)),
          Expanded(child: casilla('Ingresos', o.i, (v) => o.i = v)),
        ]),
        Container(height: 1, color: p.borde, margin: const EdgeInsets.symmetric(vertical: 4)),
        casilla('Resumen mes a mes', o.monthly, (v) => o.monthly = v, apagada: o.month > 0, sub: '(solo año completo)'),
        casilla('Gastos por categoría e ingresos por fuente', o.cats, (v) => o.cats = v),
        casilla('Detalle de todos los movimientos', o.detail, (v) => o.detail = v),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.n(0.04), borderRadius: BorderRadius.circular(16)),
          child: Text.rich(
            l.isEmpty
                ? const TextSpan(text: 'No hay movimientos con esas opciones.')
                : TextSpan(children: [
                    TextSpan(text: '${l.length} ${l.length == 1 ? 'movimiento' : 'movimientos'}', style: const TextStyle(fontWeight: w8)),
                    if (o.i) TextSpan(text: ' · Ingresos ${moneyR(t.i)}'),
                    if (o.g) TextSpan(text: ' · Gastos ${moneyR(t.g)}'),
                  ]),
            style: ts(14, c: p.fuerte),
          ),
        ),
        const SizedBox(height: 12),
        Text.rich(TextSpan(children: [const TextSpan(text: 'Archivo: '), TextSpan(text: '${nombrePdf(o)}.pdf', style: TextStyle(color: p.fuerte, fontWeight: w7))]), style: ts(11.5, c: p.suave)),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: BotonCaja('Imprimir', tipo: 'secundario', grande: true, enabled: ok, onTap: () => Navigator.of(context).pop((o, true)))),
          const SizedBox(width: 10),
          Expanded(flex: 14, child: BotonCaja('Guardar PDF', icono: IcG.save, grande: true, enabled: ok, onTap: () => Navigator.of(context).pop((o, false)))),
        ]),
      ]),
    );
  }
}
