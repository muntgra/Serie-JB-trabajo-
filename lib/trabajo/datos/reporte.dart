// =====================================================================================
//  REPORTE PARA IMPRIMIR / PDF (IMPRIMIR / PDF: REPORTE COMPLETO Y FILTRABLE del original)
// =====================================================================================
//  No se imprime la pantalla: se arma un reporte aparte, pensado para papel A4, con TODAS las
//  jornadas abiertas (destinos, horarios, contactos, notas de cada destino y notas globales).
//  · OpcionesReporte: los filtros de la ventanita (entorno, año, mes, contacto, texto, solo
//    «a cobrar», con o sin montos). Arrancan copiando lo que se ve en pantalla (opcionesDeVista).
//  · filtrarReporte(): ÚNICO lugar donde se decide qué jornadas entran.
//  · pdfReporte(): arma el PDF con el mismo diseño que tenía la hoja impresa del registro.
//  · «PDF del día» (una sola jornada): mismo reporte con [unaJornada] = true.
// =====================================================================================

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'notas.dart';
import 'registro.dart';
import 'util.dart';

class OpcionesReporte {
  OpcionesReporte({this.entorno = 'Todos', this.anio = 'Todos', this.mes = 'Todos', this.contacto = '', this.texto = '', this.soloACobrar = false, this.montos = true, this.unaJornada = false});
  String entorno, anio, mes, contacto, texto;
  bool soloACobrar, montos, unaJornada;
}

/// (printViewOptions) lo que se está viendo en pantalla, traducido a filtros.
OpcionesReporte opcionesDeVista(Registro r) {
  final cf = r.filtroContacto ?? '';
  final todo = cf.isNotEmpty || r.filtroPendientes;
  return OpcionesReporte(
    entorno: (r.entornoActual != 'Todos' && !r.entornos.containsKey(r.entornoActual)) ? 'Todos' : r.entornoActual,
    anio: todo ? 'Todos' : r.anioActual,
    mes: todo ? 'Todos' : r.mesActual,
    contacto: cf,
    texto: cf.isNotEmpty ? '' : r.busqueda.trim(),
    soloACobrar: r.filtroPendientes && cf.isEmpty,
  );
}

/// (printFilterJobs)
List<Map<String, dynamic>> filtrarReporte(Iterable<Map<String, dynamic>> todas, OpcionesReporte o) {
  final texto = o.texto.toLowerCase().trim();
  final contacto = o.contacto.toLowerCase();
  final out = todas.where((j) {
    final p = (j['date'] ?? '').toString().split('-');
    final y = p.isNotEmpty ? p[0] : '', m = p.length > 1 ? p[1] : '';
    final dests = Registro.destinosDe(j);
    if (o.entorno != 'Todos' && j['profile'] != o.entorno) return false;
    if (o.anio != 'Todos' && y != o.anio) return false;
    if (o.mes != 'Todos' && m != o.mes) return false;
    if (contacto.isNotEmpty && !dests.any((d) => listaContactos(d['contact']?.toString()).any((n) => n.toLowerCase() == contacto))) return false;
    if (o.soloACobrar && !Registro.aCobrar(j)) return false;
    if (texto.isNotEmpty) {
      final hay = [j['profile'], textoDeNota(j['description']?.toString()), ...dests.map((d) => [d['location'], d['altura'], d['contact'], d['type'], textoDeNota(d['description']?.toString())].join(' '))].join(' ').toLowerCase();
      if (!hay.contains(texto)) return false;
    }
    return true;
  }).toList();
  out.sort((a, b) {
    final c = a['date'].toString().compareTo(b['date'].toString());
    if (c != 0) return c;
    String s(Map j) => (j['startTime'] ?? '').toString().isEmpty ? '99' : j['startTime'].toString();
    return s(a).compareTo(s(b));
  });
  return out;
}

class Totales {
  int cantidad = 0, aCobrar = 0;
  double horas = 0;
  num ingreso = 0, gasto = 0;
}

/// (printTotals)
Totales totalesReporte(List<Map<String, dynamic>> js) {
  final t = Totales()..cantidad = js.length;
  for (final j in js) {
    t.horas += horasEntre(j['startTime']?.toString(), j['endTime']?.toString());
    t.ingreso += Registro.ingreso(j);
    t.gasto += Registro.gasto(j);
    if (Registro.aCobrar(j)) t.aCobrar++;
  }
  return t;
}

/// (printScopeText) de qué es el reporte.
List<String> alcanceReporte(OpcionesReporte o) {
  final partes = [o.entorno == 'Todos' ? 'Todos los entornos' : entornoLimpio(o.entorno)];
  partes.add(o.mes == 'Todos' ? (o.anio == 'Todos' ? 'Todos los años' : 'Año ${o.anio}') : '${mesesTitulo[int.parse(o.mes) - 1]}${o.anio == 'Todos' ? ' (todos los años)' : ' de ${o.anio}'}');
  if (o.contacto.isNotEmpty) partes.add('Contacto: ${o.contacto}');
  if (o.texto.trim().isNotEmpty) partes.add('Que contenga: «${o.texto.trim()}»');
  if (o.soloACobrar) partes.add('Solo jornadas a cobrar');
  return partes;
}

/// (prSingleScope) «PDF del día»: entorno y fecha.
List<String> alcanceUnaJornada(Map j) => [entornoLimpio(j['profile']?.toString()), fechaTexto(j['date'].toString()).replaceAll(',', '')];

/// Nombre que propone el PDF ("Registro de trabajo, Martes 24 de noviembre de 2026, Papá (Luis)").
String nombreReporte(List<String> alcance, bool unaJornada) {
  final t = 'Registro de trabajo, ${(unaJornada ? alcance.reversed : alcance).join(', ')}'.replaceAll(RegExp(r'[\\/:*?"<>|«»]'), '');
  return t.length > 120 ? t.substring(0, 120) : t;
}

/// Resumen de la ventanita («14 jornadas · 99.6 Hs · $655.000 · 3 a cobrar»).
String resumenReporte(List<Map<String, dynamic>> js, OpcionesReporte o) {
  if (js.isEmpty) return 'No hay jornadas con esos filtros.';
  final t = totalesReporte(js);
  return '${t.cantidad} ${t.cantidad == 1 ? 'jornada' : 'jornadas'} · ${fijo1(t.horas)} Hs${o.montos ? ' · ${pesosRedondo(t.ingreso)}' : ''}${t.aCobrar > 0 ? ' · ${t.aCobrar} a cobrar' : ''}';
}

// ── PDF ────────────────────────────────────────────────────────────────────────────

String _claveMes(Map<String, dynamic> j) {
  final d = j['date']?.toString() ?? '';
  return d.length >= 7 ? d.substring(0, 7) : d;
}

/// «Mayo de 2026» para el título de cada mes. Si una jornada vieja tiene la fecha en otro formato
/// (por ejemplo «01/02/2026», de un respaldo antiguo), no rompe el PDF: va como «Otras fechas».
String _tituloMes(String mk) {
  final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(mk);
  final n = m == null ? null : int.parse(m.group(2)!);
  if (n == null || n < 1 || n > 12) return 'Otras fechas';
  return '${mesesTitulo[n - 1]} de ${m!.group(1)}';
}

const _negro = PdfColor.fromInt(0xFF111111);
const _gris666 = PdfColor.fromInt(0xFF666666);
const _gris555 = PdfColor.fromInt(0xFF555555);
const _gris444 = PdfColor.fromInt(0xFF444444);
const _rojo = PdfColor.fromInt(0xFFB91C1C);
const _ambar = PdfColor.fromInt(0xFFB45309);
const _azul = PdfColor.fromInt(0xFF1D4ED8);
const _borde = PdfColor.fromInt(0xFFC8C8C8);

class _Fuentes {
  _Fuentes(this.r, this.m, this.sb, this.b, this.xb);
  final pw.Font r, m, sb, b, xb;
}

Future<_Fuentes> _cargarFuentes() async {
  Future<pw.Font> f(int w) async => pw.Font.ttf(await rootBundle.load('assets/fuentes/Inter-$w.ttf'));
  return _Fuentes(await f(400), await f(500), await f(600), await f(700), await f(800));
}

/// Arma el PDF del reporte.
Future<Uint8List> pdfReporte(Registro r, List<Map<String, dynamic>> js, OpcionesReporte o, {DateTime? generado}) async {
  final fu = await _cargarFuentes();
  final alcance = o.unaJornada && js.isNotEmpty ? alcanceUnaJornada(js.first) : alcanceReporte(o);
  final t = totalesReporte(js);
  final doc = pw.Document(title: nombreReporte(alcance, o.unaJornada), author: 'Javier Boccanera');
  pw.TextStyle st(double size, {pw.Font? f, PdfColor color = _negro, double? ls, pw.TextDecoration? deco}) =>
      pw.TextStyle(font: f ?? fu.r, fontSize: size, color: color, letterSpacing: ls, decoration: deco, lineSpacing: size * 0.25);

  final w = <pw.Widget>[];
  // Encabezado
  w.add(pw.Container(
    width: double.infinity, // (la línea de abajo va de lado a lado de la hoja)
    padding: const pw.EdgeInsets.only(bottom: 6),
    margin: const pw.EdgeInsets.only(bottom: 8),
    decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _negro, width: 1.5))),
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Registro de trabajo · Javier Boccanera', style: st(15, f: fu.xb)),
      pw.SizedBox(height: 2),
      pw.Text(alcance.join(' · '), style: st(11, f: fu.sb)),
      pw.SizedBox(height: 2),
      pw.Text('Generado el ${sello((generado ?? DateTime.now()).millisecondsSinceEpoch)}${o.montos ? '' : ' · Sin montos'}', style: st(8.5, color: _gris666)),
    ]),
  ));
  // Resumen
  pw.Widget caja(String b, String s) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.symmetric(horizontal: 3),
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: const PdfColor.fromInt(0xFFCCCCCC), width: 0.75), borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(b, style: st(12, f: fu.xb)),
            pw.Text(s.toUpperCase(), style: st(8, f: fu.sb, color: _gris555, ls: 0.3)),
          ]),
        ),
      );
  final cajas = <pw.Widget>[caja('${t.cantidad}', t.cantidad == 1 ? 'Jornada' : 'Jornadas'), caja('${fijo1(t.horas)} Hs', 'Horas')];
  if (o.montos) {
    cajas.add(caja(pesosRedondo(t.ingreso), 'Total cobrado'));
    if (t.gasto > 0) cajas.add(caja(pesosRedondo(t.gasto), 'Gastos'));
  }
  if (t.aCobrar > 0) cajas.add(caja('${t.aCobrar}', t.aCobrar == 1 ? 'Jornada a cobrar' : 'Jornadas a cobrar'));
  w.add(pw.Padding(padding: const pw.EdgeInsets.only(bottom: 10), child: pw.Row(children: cajas)));
  if (js.isEmpty) w.add(pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 30), child: pw.Center(child: pw.Text('No hay jornadas con esos filtros.', style: st(10, color: _gris666)))));

  final variosMeses = js.map((j) => _claveMes(j)).toSet().length > 1;
  var ultimoMes = '';
  for (final j in js) {
    final mk = _claveMes(j);
    if (variosMeses && mk != ultimoMes) {
      final mt = totalesReporte(js.where((x) => _claveMes(x) == mk).toList());
      w.add(pw.Container(
        width: double.infinity,
        margin: const pw.EdgeInsets.only(top: 14, bottom: 5),
        padding: const pw.EdgeInsets.only(bottom: 3),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _rojo, width: 1.1))),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text(_tituloMes(mk).toUpperCase(), style: st(11, f: fu.xb, color: _rojo, ls: 0.5)),
          pw.Text('${mt.cantidad} ${mt.cantidad == 1 ? 'jornada' : 'jornadas'} · ${fijo1(mt.horas)} Hs${o.montos ? ' · ${pesosRedondo(mt.ingreso)}' : ''}', style: st(8.5, f: fu.sb, color: _gris555)),
        ]),
      ));
    }
    ultimoMes = mk;
    w.addAll(_jornadaPdf(r, j, o, fu, st));
  }

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4.copyWith(marginTop: 13 * PdfPageFormat.mm, marginBottom: 13 * PdfPageFormat.mm, marginLeft: 12 * PdfPageFormat.mm, marginRight: 12 * PdfPageFormat.mm),
    theme: pw.ThemeData.withFont(base: fu.r, bold: fu.b, italic: fu.r, boldItalic: fu.b),
    maxPages: 2000,
    // pie de cada hoja: qué es y el número de página
    footer: (ctx) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 8),
      padding: const pw.EdgeInsets.only(top: 4),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _borde, width: 0.5))),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Registro de Trabajo JB · ${alcance.join(' · ')}', style: st(7.5, color: _gris666)),
        pw.Text('Página ${ctx.pageNumber} de ${ctx.pagesCount}', style: st(7.5, f: fu.sb, color: _gris666)),
      ]),
    ),
    build: (_) => w,
  ));
  return doc.save();
}

/// Una jornada en pedazos (para que una jornada larga pueda seguir en la página siguiente).
List<pw.Widget> _jornadaPdf(Registro r, Map<String, dynamic> j, OpcionesReporte o, _Fuentes fu, pw.TextStyle Function(double, {pw.Font? f, PdfColor color, double? ls, pw.TextDecoration? deco}) st) {
  final color = PdfColor.fromInt(colorDe(r.entornos[j['profile']]).toARGB32());
  final hrs = horasEntre(j['startTime']?.toString(), j['endTime']?.toString());
  final piezas = <pw.Widget>[];
  // fila superior: fecha + monto
  final dinero = <pw.Widget>[];
  if (o.montos) {
    if (Registro.aCobrar(j)) {
      dinero.add(pw.Text('A cobrar', style: st(11, f: fu.xb, color: _ambar)));
    } else if (j['noCharge'] == true && !(Registro.ingreso(j) > 0)) {
      dinero.add(pw.Text('No se cobra', style: st(9.5, f: fu.sb, color: _gris666)));
    } else {
      dinero.add(pw.Text(pesosRedondo(Registro.ingreso(j)), style: st(11, f: fu.xb)));
      final medio = Registro.textoPago(j, corto: true);
      if (medio != null) dinero.add(pw.Text(medio, style: st(8.5, f: fu.sb, color: _gris666)));
    }
    if (Registro.gasto(j) > 0) dinero.add(pw.Text('Gastos ${pesosRedondo(Registro.gasto(j))}', style: st(8.5, f: fu.sb, color: _rojo)));
  } else if (Registro.aCobrar(j) && o.soloACobrar) {
    dinero.add(pw.Text('A cobrar', style: st(11, f: fu.xb, color: _ambar)));
  }
  final meta = [rangoHorario(j['startTime']?.toString(), j['endTime']?.toString()) + (hrs > 0 ? ' (${fijo1(hrs)} Hs)' : ''), entornoLimpio(j['profile']?.toString())];
  if (j['status'] != null && j['status'] != 'Finalizado') meta.add(j['status'].toString());
  piezas.add(pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(child: pw.Text(fechaTexto(j['date'].toString()), style: st(11, f: fu.xb))),
      pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: dinero),
    ]),
    pw.SizedBox(height: 1),
    pw.Text(meta.join(' · '), style: st(9, f: fu.sb, color: _gris444)),
  ]));
  for (final x in Registro.destinosDe(j)) {
    final loc = esNA(x['location']?.toString()) ? '' : '${x['location'] ?? ''} ${x['altura'] ?? ''}'.trim();
    final url = (x['mapLink'] ?? '').toString().isNotEmpty ? urlSegura(x['mapLink'].toString()) : '';
    final bits = <String>[];
    final s = (x['startTime'] ?? '').toString(), e = (x['endTime'] ?? '').toString();
    if ((s.isNotEmpty && s != ':') || (e.isNotEmpty && e != ':')) bits.add('${formato12h(s)} - ${formato12h(e)}');
    final tipo = (x['type'] ?? '').toString();
    if (tipo.isNotEmpty && !esNA(tipo)) bits.add('Tarea: $tipo');
    final cl = listaContactos(x['contact']?.toString()).where((n) => !esNA(n)).toList();
    if (cl.isNotEmpty) bits.add('${cl.length == 1 ? 'Contacto: ' : 'Contactos: '}${cl.join(', ')}');
    final hijos = <pw.Widget>[
      pw.RichText(
          text: pw.TextSpan(children: [
        loc.isNotEmpty ? pw.TextSpan(text: loc, style: st(10.5, f: fu.b)) : pw.TextSpan(text: 'Lugar sin especificar', style: st(10.5, f: fu.b, color: _gris555)),
        if (url.isNotEmpty) pw.TextSpan(text: ' '),
        if (url.isNotEmpty) pw.TextSpan(text: '(mapa)', style: st(8.5, f: fu.m, color: _azul), annotation: pw.AnnotationUrl(url)),
      ])),
      if (bits.isNotEmpty) pw.Text(bits.join(' · '), style: st(9, color: _gris444)),
    ];
    piezas.add(pw.Container(
      margin: const pw.EdgeInsets.only(top: 5),
      padding: const pw.EdgeInsets.only(left: 8),
      decoration: const pw.BoxDecoration(border: pw.Border(left: pw.BorderSide(color: PdfColor.fromInt(0xFFDDDDDD), width: 1.5))),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: hijos),
    ));
    for (final ren in _notaPdf(x['description']?.toString(), fu, 9.5)) {
      piezas.add(pw.Container(
        padding: const pw.EdgeInsets.only(left: 8),
        decoration: const pw.BoxDecoration(border: pw.Border(left: pw.BorderSide(color: PdfColor.fromInt(0xFFDDDDDD), width: 1.5))),
        child: ren,
      ));
    }
  }
  if (notaConTexto(j['description']?.toString())) {
    piezas.add(pw.Container(
      margin: const pw.EdgeInsets.only(top: 6),
      padding: const pw.EdgeInsets.only(top: 4),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: PdfColor.fromInt(0xFFCCCCCC), width: 0.75, style: pw.BorderStyle.dashed))),
      child: pw.Text('NOTAS DE LA JORNADA', style: st(7.5, f: fu.b, color: _gris666, ls: 0.45)),
    ));
    piezas.addAll(_notaPdf(j['description']?.toString(), fu, 9.5));
  }
  // marco: borde a la izquierda con el color del entorno, en cada pedazo; arriba en el primero y abajo en el último
  final out = <pw.Widget>[];
  for (var i = 0; i < piezas.length; i++) {
    final primero = i == 0, ultimo = i == piezas.length - 1;
    out.add(pw.Container(
      // a lo ancho de toda la hoja: si no, cada pedazo medía lo que su texto y el borde derecho
      // quedaba cortado en escalones (las «líneas raras» del PDF)
      width: double.infinity,
      alignment: pw.Alignment.topLeft,
      padding: pw.EdgeInsets.fromLTRB(10, primero ? 7 : 0, 10, ultimo ? 7 : 0),
      margin: pw.EdgeInsets.only(bottom: ultimo ? 8 : 0),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          left: pw.BorderSide(color: color, width: 3),
          right: const pw.BorderSide(color: _borde, width: 0.75),
          top: primero ? const pw.BorderSide(color: _borde, width: 0.75) : pw.BorderSide.none,
          bottom: ultimo ? const pw.BorderSide(color: _borde, width: 0.75) : pw.BorderSide.none,
        ),
      ),
      child: piezas[i],
    ));
  }
  return out;
}

/// Una nota como renglones de PDF (negrita, cursiva, subrayado, colores, links, listas).
List<pw.Widget> _notaPdf(String? html, _Fuentes fu, double size) {
  final doc = parsearNota(html);
  final out = <pw.Widget>[];
  var n = 0;
  String? anterior;
  for (final ren in doc) {
    if (ren.tipo == 'ordered') {
      n++;
    } else {
      n = 0;
    }
    final spans = <pw.InlineSpan>[];
    for (final t in ren.tramos) {
      if (t.na) {
        spans.add(pw.TextSpan(text: ' No aplica ', style: pw.TextStyle(font: fu.sb, fontSize: size * 0.85, color: _gris555, background: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFEEEEEE)))));
        continue;
      }
      final link = t.link != null && t.link!.isNotEmpty ? urlSegura(t.link) : null;
      spans.add(pw.TextSpan(
        text: t.texto,
        annotation: link != null ? pw.AnnotationUrl(link) : null,
        style: pw.TextStyle(
          font: t.negrita ? fu.b : fu.r,
          fontSize: size,
          color: link != null ? _azul : (t.color != null ? PdfColor.fromInt(colorDe(t.color).toARGB32()) : _negro),
          background: t.fondo != null ? pw.BoxDecoration(color: PdfColor.fromInt(colorDe(t.fondo).toARGB32())) : null,
          decoration: (t.subrayado || link != null) ? pw.TextDecoration.underline : (t.tachado ? pw.TextDecoration.lineThrough : null),
          lineSpacing: size * 0.3,
        ),
      ));
    }
    final texto = pw.RichText(
      text: pw.TextSpan(children: spans.isEmpty ? [pw.TextSpan(text: ' ', style: pw.TextStyle(font: fu.r, fontSize: size))] : spans),
      textAlign: ren.alineacion == 'center' ? pw.TextAlign.center : (ren.alineacion == 'right' ? pw.TextAlign.right : (ren.alineacion == 'justify' ? pw.TextAlign.justify : pw.TextAlign.left)),
    );
    final arriba = (ren.tipo != 'p' && anterior == 'p') || (ren.tipo == 'p' && anterior != null && anterior != 'p') || (ren.deParrafo && anterior == 'p') ? 4.0 : (anterior == null ? 2.0 : 0.0);
    if (ren.tipo == 'p') {
      out.add(pw.Padding(padding: pw.EdgeInsets.only(top: arriba), child: texto));
    } else {
      out.add(pw.Padding(
        padding: pw.EdgeInsets.only(top: arriba, left: 10),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(width: 12, child: pw.Text(ren.tipo == 'bullet' ? '•' : '$n.', style: pw.TextStyle(font: fu.r, fontSize: size))),
          pw.Expanded(child: texto),
        ]),
      ));
    }
    anterior = ren.tipo;
  }
  return out;
}
