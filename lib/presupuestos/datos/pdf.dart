// =====================================================================================
//  PDF — el presupuesto que se le manda al cliente (el mismo diseño del PDF del HTML)
// =====================================================================================
//  Sale de Hoja (lib/datos/hoja.dart), igual que la vista previa: el contenido es el mismo.
//  A4 vertical, márgenes 44 pt a los costados, 46 arriba y 52 abajo (los del HTML).
//    1) Encabezado: PRESUPUESTO grande + FECHA a la derecha, regla gruesa, el trabajo debajo.
//    2) Electricista | Cliente en dos columnas con su banda gris.
//    3) Descripción de los servicios (se corta entre páginas renglón por renglón).
//    4) Tabla de ítems: encabezado negro (se REPITE arriba si la tabla sigue en otra hoja), filas
//       alternadas, y el TOTAL en un bloque negro a la derecha. Precio y Total se ensanchan si un
//       número no entra, para que ninguno quede cortado.
//    5) Datos extras con viñetas.
//    Pie: «Página N de M» solo si hay más de una hoja. Los links (mapa, mail, producto,
//    aclaraciones) se pueden tocar en el PDF.
//  Letra: Inter (la de la app), incluida en el PDF: tildes, ñ y símbolos salen bien.
// =====================================================================================

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'hoja.dart';
import 'presupuesto.dart';

const _tinta = PdfColor.fromInt(0xFF18181B), _gris = PdfColor.fromInt(0xFF52525B), _banda = PdfColor.fromInt(0xFFF4F4F5);
const _bandaTexto = PdfColor.fromInt(0xFF3F3F46), _cebra = PdfColor.fromInt(0xFFFAFAFA), _regla = PdfColor.fromInt(0xFFE4E4E7);
const _link = PdfColor.fromInt(0xFF1D4ED8), _blanco = PdfColors.white, _tenue = PdfColor.fromInt(0xFFA1A1AA);

class _Letras {
  _Letras(this.r, this.b, this.xb);
  final pw.Font r, b, xb;
  static _Letras? _cache;
  static Future<_Letras> cargar() async {
    Future<pw.Font> f(int w) async => pw.Font.ttf(await rootBundle.load('assets/fuentes/Inter-$w.ttf'));
    return _cache ??= _Letras(await f(400), await f(700), await f(800));
  }
}

/// El PDF del presupuesto [p], en bytes.
Future<Uint8List> pdfPresupuesto(Presupuesto p, {String autor = ''}) async {
  final h = Hoja(p);
  final fu = await _Letras.cargar();
  pw.TextStyle st(double size, {pw.Font? f, PdfColor color = _tinta, double? ls, bool link = false}) => pw.TextStyle(
        font: f ?? fu.r,
        fontSize: size,
        color: link ? _link : color,
        letterSpacing: ls,
        lineSpacing: size * 0.35,
        decoration: link ? pw.TextDecoration.underline : null,
        decorationColor: link ? _link : null,
      );

  pw.Widget conLink(String link, pw.Widget w) => link.isEmpty ? w : pw.UrlLink(destination: Uri.encodeFull(link), child: w);
  pw.Widget banda(String t) => pw.Container(
        width: double.infinity,
        height: 17,
        color: _banda,
        padding: const pw.EdgeInsets.symmetric(horizontal: 8),
        alignment: pw.Alignment.centerLeft,
        child: pw.Text(t, style: st(7.5, f: fu.b, color: _bandaTexto, ls: 0.7)),
      );
  pw.Widget lado(LadoHoja l) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        banda(l.titulo),
        pw.SizedBox(height: 6),
        for (final x in l.lineas)
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 8, right: 8, bottom: 3),
            child: pw.RichText(
              text: pw.TextSpan(children: [
                pw.TextSpan(text: '${x.etiqueta}: ', style: st(10, f: fu.b)),
                pw.TextSpan(text: x.valor, style: st(10, link: x.link.isNotEmpty), annotation: x.link.isEmpty ? null : pw.AnnotationUrl(Uri.encodeFull(x.link))),
              ]),
            ),
          ),
      ]);

  // columnas de la tabla: Precio y Total se ensanchan si un número no entra
  double ancho(String s, double size) => s.length * size * 0.58 + 16;
  final wQ = [64.0, ...h.items.map((i) => ancho(fmtQty(i.qty), 10))].reduce((a, b) => a > b ? a : b);
  final wP = [84.0, ...h.items.map((i) => ancho(fmtMoney(i.price), 10))].reduce((a, b) => a > b ? a : b);
  final wT = [92.0, ...h.items.map((i) => ancho(fmtMoney(i.total), 10.4))].reduce((a, b) => a > b ? a : b);

  pw.Widget celda(String t, {pw.TextAlign al = pw.TextAlign.left, pw.Font? f, String link = '', PdfColor color = _tinta}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: conLink(link, pw.Text(t, textAlign: al, style: st(10, f: f, color: color, link: link.isNotEmpty))),
      );
  pw.Widget th(String t, pw.TextAlign al) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: pw.Text(t, textAlign: al, style: st(7.5, f: fu.b, color: _blanco, ls: 0.7)),
      );

  final totalTxt = fmtMoney(h.total).isEmpty ? '\$0' : fmtMoney(h.total);
  final anchoTotal = [wP + wT, ancho(totalTxt, 16) + 80].reduce((a, b) => a > b ? a : b);

  final doc = pw.Document(title: p.nombrePdf, author: autor, creator: 'Presupuestos JB');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(44, 46, 44, 52),
    footer: (c) => c.pagesCount > 1
        ? pw.Container(alignment: pw.Alignment.center, margin: const pw.EdgeInsets.only(top: 10), child: pw.Text('Página ${c.pageNumber} de ${c.pagesCount}', style: st(8, color: const PdfColor.fromInt(0xFF71717A))))
        : pw.SizedBox(),
    build: (c) => [
      // 1) Encabezado
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(child: pw.Text(Hoja.titulo, style: st(27, f: fu.xb, ls: -0.4))),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text('FECHA', style: st(7, f: fu.b, color: _gris, ls: 0.7)),
          pw.SizedBox(height: 2),
          pw.Text(h.fecha.isEmpty ? '-' : h.fecha, style: st(13, f: fu.b)),
        ]),
      ]),
      pw.SizedBox(height: 6),
      pw.Container(height: 1.6, color: _tinta),
      if (h.trabajo.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Text(h.trabajo, style: st(12, f: fu.b, color: _gris))),
      pw.SizedBox(height: 16),
      // 2) Electricista | Cliente
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(child: lado(h.izquierda)),
        pw.SizedBox(width: 18),
        pw.Expanded(child: lado(h.derecha)),
      ]),
      pw.SizedBox(height: 14),
      // 3) Descripción (un renglón por párrafo: así se puede cortar entre hojas)
      banda(Hoja.tituloDesc),
      pw.SizedBox(height: 6),
      for (final par in (h.desc.isEmpty ? '-' : h.desc).replaceAll('\r', '').split('\n'))
        pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 8), child: pw.Text(par.isEmpty ? ' ' : par, style: st(10))),
      pw.SizedBox(height: 16),
      // 4) Ítems
      pw.Table(
        columnWidths: {0: const pw.FixedColumnWidth(30), 1: const pw.FlexColumnWidth(), 2: pw.FixedColumnWidth(wQ), 3: pw.FixedColumnWidth(wP), 4: pw.FixedColumnWidth(wT)},
        children: [
          pw.TableRow(repeat: true, decoration: const pw.BoxDecoration(color: _tinta), children: [
            th(Hoja.columnas[0], pw.TextAlign.center),
            th(Hoja.columnas[1], pw.TextAlign.left),
            th(Hoja.columnas[2], pw.TextAlign.center),
            th(Hoja.columnas[3], pw.TextAlign.right),
            th(Hoja.columnas[4], pw.TextAlign.right),
          ]),
          if (h.items.isEmpty)
            pw.TableRow(decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _regla, width: 0.6))), children: [
              pw.SizedBox(),
              celda('Sin ítems.', color: _tenue),
              pw.SizedBox(),
              pw.SizedBox(),
              pw.SizedBox(),
            ]),
          for (final (i, it) in h.items.indexed)
            pw.TableRow(
              decoration: pw.BoxDecoration(color: i.isOdd ? _cebra : null, border: const pw.Border(bottom: pw.BorderSide(color: _regla, width: 0.6))),
              children: [
                celda('${it.numero}', al: pw.TextAlign.center),
                celda(it.desc.isEmpty ? '-' : it.desc, link: it.link),
                celda(fmtQty(it.qty), al: pw.TextAlign.center),
                celda(fmtMoney(it.price).isEmpty ? '-' : fmtMoney(it.price), al: pw.TextAlign.right),
                celda(fmtMoney(it.total).isEmpty ? '-' : fmtMoney(it.total), al: pw.TextAlign.right, f: fu.b),
              ],
            ),
        ],
      ),
      // TOTAL: bloque negro a la derecha
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Container(
          width: anchoTotal,
          height: 36,
          color: _tinta,
          padding: const pw.EdgeInsets.symmetric(horizontal: 12),
          child: pw.Row(children: [
            pw.Text('TOTAL', style: st(8.5, f: fu.b, color: _blanco, ls: 0.7)),
            pw.Spacer(),
            pw.Text(totalTxt, style: st(16, f: fu.b, color: _blanco)),
          ]),
        ),
      ),
      // 5) Datos extras
      if (h.extras.isNotEmpty) ...[
        pw.SizedBox(height: 18),
        banda(Hoja.tituloExtras),
        pw.SizedBox(height: 6),
        for (final e in h.extras)
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 10, right: 8, bottom: 3),
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.SizedBox(width: 14, child: pw.Text('•', style: st(10))),
              pw.Expanded(child: conLink(e.link, pw.Text(e.texto, style: st(10, link: e.link.isNotEmpty)))),
            ]),
          ),
      ],
    ],
  ));
  return doc.save();
}
