// =====================================================================================
//  REPORTE PDF — «Descargar PDF» (buildPrintReport + printFileName del HTML original)
// =====================================================================================
//  Opciones (OpcionesPdf): año, mes (0 = año completo), qué incluir (gastos / ingresos) y qué
//  secciones (resumen mes a mes, por categoría y fuente, detalle de movimientos).
//  Bloques del PDF, en orden: encabezado · 3 totales · resumen mes a mes (solo año completo) ·
//  gastos por categoría / ingresos por fuente con barras (una tabla de dos columnas, fila con
//  fila, que se parte entre páginas) · detalle por mes (gastos e ingresos).
//  El nombre sugerido del archivo (nombrePdf) se ordena solo por fecha y dice qué incluye.
// =====================================================================================

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'descripcion.dart';
import 'gastos.dart';
import 'notas.dart';
import 'util.dart';

class OpcionesPdf {
  OpcionesPdf({required this.year, required this.month, this.g = true, this.i = true, this.monthly = true, this.cats = true, this.detail = true});
  int year, month;
  bool g, i, monthly, cats, detail;
}

/// (printFileName) "Gastos e Importes 2026-11 Noviembre (hasta el 17) - Gastos e Ingresos".
String nombrePdf(OpcionesPdf o, [DateTime? ahora]) {
  final now = ahora ?? DateTime.now();
  final cy = now.year, cm = now.month, dd = now.day.toString().padLeft(2, '0');
  final per = o.month > 0
      ? '${o.year}-${o.month.toString().padLeft(2, '0')} ${meses[o.month - 1]}${o.year == cy && o.month == cm ? ' (hasta el ${now.day})' : ''}'
      : '${o.year}${o.year == cy ? ' (enero a ${meses[cm - 1].toLowerCase()}, hasta el $dd-${cm.toString().padLeft(2, '0')})' : ' Año completo'}';
  final que = o.g && o.i ? 'Gastos e Ingresos' : (o.g ? 'Solo Gastos' : (o.i ? 'Solo Ingresos' : 'Vacío'));
  return 'Gastos e Importes $per - $que';
}

/// Movimientos que entran en el PDF con esas opciones.
List<Mov> movimientosPdf(Gastos s, OpcionesPdf o) => s.inPeriod(o.year, o.month).where((e) => (e['k'] == 'g' && o.g) || (e['k'] == 'i' && o.i)).toList();

const _negro = PdfColor.fromInt(0xFF111111);
const _g666 = PdfColor.fromInt(0xFF666666);
const _g555 = PdfColor.fromInt(0xFF555555);
const _g444 = PdfColor.fromInt(0xFF444444);
const _rojo = PdfColor.fromInt(0xFFB91C1C);
const _verde = PdfColor.fromInt(0xFF047857);
const _azul = PdfColor.fromInt(0xFF1D4ED8);
const _lineaSuave = PdfColor.fromInt(0xFFE5E5E5);

PdfColor _color(String? hex) => PdfColor.fromInt(colorDe(hex).toARGB32());

class _F {
  _F(this.r, this.sb, this.b, this.xb);
  final pw.Font r, sb, b, xb;
}

Future<_F> _fuentes() async {
  Future<pw.Font> f(int w) async => pw.Font.ttf(await rootBundle.load('assets/fuentes/Inter-$w.ttf'));
  return _F(await f(400), await f(600), await f(700), await f(800));
}

String _prDate(String d) {
  final x = parseISO(d)!;
  return '${dias[diaSemana(x)].substring(0, 3)} ${x.day}';
}

/// Arma el PDF.
Future<Uint8List> pdfGastos(Gastos s, OpcionesPdf o, {DateTime? generado}) async {
  final fu = await _fuentes();
  pw.TextStyle st(double size, {pw.Font? f, PdfColor color = _negro, double? ls}) => pw.TextStyle(font: f ?? fu.r, fontSize: size, color: color, letterSpacing: ls, lineSpacing: size * 0.25);
  final all = movimientosPdf(s, o);
  final t = Gastos.totals(all);
  final nG = all.where((e) => e['k'] == 'g').length, nI = all.length - nG;
  final now = generado ?? DateTime.now();
  final scope = o.month > 0 ? '${meses[o.month - 1]} de ${o.year}' : 'Año ${o.year}';
  final doc = pw.Document(title: nombrePdf(o, now));
  final w = <pw.Widget>[];

  // Encabezado
  w.add(pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.only(bottom: 6),
    margin: const pw.EdgeInsets.only(bottom: 9),
    decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _negro, width: 1.5))),
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Gastos e Importes · Javier Boccanera', style: st(15, f: fu.xb)),
      pw.SizedBox(height: 2),
      pw.Text('$scope${o.g && o.i ? '' : (o.g ? ' · Solo gastos' : ' · Solo ingresos')}', style: st(11, f: fu.sb)),
      pw.SizedBox(height: 2),
      pw.Text('Registro de Gastos JB · generado el ${now.day}/${now.month}/${now.year} a las ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}', style: st(8, color: _g666)),
    ]),
  ));

  // Totales
  // (las cajas van de borde a borde, alineadas con la línea del encabezado: separadas por un
  // espacio fijo entre ellas, no con un margen que las corría 3 pt hacia adentro de cada lado)
  pw.Widget caja(String etiqueta, String valor, String sub, PdfColor color) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: const PdfColor.fromInt(0xFFCCCCCC), width: 0.75), borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(etiqueta.toUpperCase(), style: st(7.5, f: fu.b, color: _g555, ls: 0.4)),
            pw.Text(valor, style: st(12.5, f: fu.xb, color: color)),
            pw.Text(sub, style: st(7.5, color: _g666)),
          ]),
        ),
      );
  w.add(pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 12),
    child: () {
      final cajas = [
        if (o.i) caja('Ingresos', money(t.i), '$nI ${nI == 1 ? 'movimiento' : 'movimientos'}', _verde),
        if (o.g) caja('Gastos', money(t.g), '$nG ${nG == 1 ? 'movimiento' : 'movimientos'}', _rojo),
        if (o.g && o.i) caja('Saldo', money(t.saldo, true), t.i > 0 ? 'quedó el ${(t.saldo / t.i * 100).round()}% de lo que entró' : ' ', _negro),
      ];
      return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        for (var x = 0; x < cajas.length; x++) ...[if (x > 0) pw.SizedBox(width: 6), cajas[x]],
      ]);
    }(),
  ));

  if (all.isEmpty) {
    w.add(pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 30), child: pw.Center(child: pw.Text('No hay movimientos en este período.', style: st(10, color: _g666)))));
  } else {
    final mesesCon = {for (final e in all) int.parse((e['d'] as String).substring(5, 7))}.toList()..sort();
    pw.Widget h2(String x) => pw.Container(
          width: double.infinity,
          margin: const pw.EdgeInsets.only(top: 12, bottom: 5),
          padding: const pw.EdgeInsets.only(bottom: 2),
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColor.fromInt(0xFF999999), width: 0.75))),
          child: pw.Text(x.toUpperCase(), style: st(10.5, f: fu.xb, ls: 0.6)),
        );
    pw.Widget celda(String x, {bool der = false, pw.Font? f, PdfColor color = _negro, double size = 9.5}) =>
        pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5), child: pw.Text(x, textAlign: der ? pw.TextAlign.right : pw.TextAlign.left, style: st(size, f: f, color: color)));
    pw.Widget th(String x, {bool der = false}) => pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3), child: pw.Text(x.toUpperCase(), textAlign: der ? pw.TextAlign.right : pw.TextAlign.left, style: st(7.5, f: fu.b, color: _g555, ls: 0.4)));

    // Resumen mes a mes (solo en el PDF de un año completo)
    if (o.monthly && o.month == 0 && mesesCon.length > 1) {
      w.add(h2('Resumen mes a mes'));
      final filas = <pw.TableRow>[
        pw.TableRow(decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFBBBBBB), width: 0.75))), children: [
          th('Mes'),
          if (o.i) th('Ingresos', der: true),
          if (o.g) th('Gastos', der: true),
          if (o.g && o.i) th('Saldo', der: true),
          th('Movs.', der: true),
        ]),
        for (final m in mesesCon)
          () {
            final l = all.where((e) => int.parse((e['d'] as String).substring(5, 7)) == m).toList();
            final x = Gastos.totals(l);
            return pw.TableRow(decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _lineaSuave, width: 0.75))), children: [
              celda(meses[m - 1]),
              if (o.i) celda(money(x.i), der: true, f: fu.b, color: _verde),
              if (o.g) celda(money(x.g), der: true, f: fu.b, color: _rojo),
              if (o.g && o.i) celda(money(x.saldo, true), der: true, f: fu.b),
              celda('${l.length}', der: true, f: fu.b),
            ]);
          }(),
        pw.TableRow(decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _negro, width: 1.2))), children: [
          celda('Total', f: fu.xb),
          if (o.i) celda(money(t.i), der: true, f: fu.xb, color: _verde),
          if (o.g) celda(money(t.g), der: true, f: fu.xb, color: _rojo),
          if (o.g && o.i) celda(money(t.saldo, true), der: true, f: fu.xb),
          celda('${all.length}', der: true, f: fu.xb),
        ]),
      ];
      w.add(pw.Table(children: filas));
    }

    // Gastos por categoría / ingresos por fuente, con barra (la versión impresa de las donas)
    if (o.cats) {
      // UNA fila del bloque: punto de color, nombre (cantidad), barra proporcional y monto con %.
      pw.Widget fila(Grupo g, double tot) => pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _lineaSuave, width: 0.75))),
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Expanded(
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Row(children: [
                    pw.Container(width: 6, height: 6, margin: const pw.EdgeInsets.only(right: 4), decoration: pw.BoxDecoration(color: _color(g.color), shape: pw.BoxShape.circle)),
                    pw.Flexible(child: pw.Text(g.name, style: st(9.5))),
                    pw.Text(' (${g.n})', style: st(9.5, color: _g666)),
                  ]),
                  pw.SizedBox(height: 2),
                  pw.Container(
                    height: 5,
                    decoration: pw.BoxDecoration(color: const PdfColor.fromInt(0xFFEEEEEE), borderRadius: pw.BorderRadius.circular(3)),
                    // barra proporcional (pw no tiene FractionallySizedBox: dos partes con flex)
                    child: () {
                      final x = tot > 0 ? (g.total / tot * 1000).round().clamp(0, 1000) : 0;
                      return pw.Row(children: [
                        if (x > 0) pw.Expanded(flex: x, child: pw.Container(decoration: pw.BoxDecoration(color: _color(g.color), borderRadius: pw.BorderRadius.circular(3)))),
                        if (x < 1000) pw.Expanded(flex: 1000 - x, child: pw.SizedBox()),
                      ]);
                    }(),
                  ),
                ]),
              ),
              pw.SizedBox(width: 8),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                pw.Text(money(g.total), style: st(9.5, f: fu.b)),
                pw.Text('${tot > 0 ? (g.total / tot * 100).round() : 0}%', style: st(7.5, f: fu.sb, color: _g666)),
              ]),
            ]),
          );

      // Los dos bloques (gastos por categoría | ingresos por fuente) van en UNA TABLA de dos
      // columnas iguales, fila con fila: así quedan alineados y parejos, y si hay muchas
      // categorías la tabla SE PARTE entre páginas (antes era un solo bloque que no se podía
      // partir: saltaba entero a la hoja siguiente y dejaba un hueco blanco, o no entraba).
      final ks = [if (o.g && nG > 0) 'g', if (o.i && nI > 0) 'i'];
      if (ks.isNotEmpty) {
        final grupos = {for (final k in ks) k: s.groupBy(all, k)};
        final tots = {for (final k in ks) k: Gastos.sum(all.where((e) => e['k'] == k))};
        final filas = grupos.values.map((l) => l.length).reduce((a, b) => a > b ? a : b);
        pw.Widget hueco(int x) => x > 0 ? pw.SizedBox(width: 14) : pw.SizedBox();
        w.add(pw.Table(
          columnWidths: {
            for (var x = 0; x < ks.length; x++) ...{x * 2: const pw.FlexColumnWidth(), if (x + 1 < ks.length) x * 2 + 1: const pw.FixedColumnWidth(14)},
          },
          children: [
            pw.TableRow(children: [
              for (var x = 0; x < ks.length; x++) ...[if (x > 0) hueco(x), h2(ks[x] == 'g' ? 'Gastos por categoría' : 'Ingresos por fuente')],
            ]),
            for (var r = 0; r < filas; r++)
              pw.TableRow(children: [
                for (var x = 0; x < ks.length; x++) ...[
                  if (x > 0) hueco(x),
                  r < grupos[ks[x]]!.length ? fila(grupos[ks[x]]![r], tots[ks[x]]!) : pw.SizedBox(),
                ],
              ]),
          ],
        ));
      }
    }

    // Detalle: cada mes con su total y, adentro, gastos e ingresos en orden de fecha
    if (o.detail) {
      pw.Widget desc(Mov e) {
        final txt = (e['t'] ?? '').toString();
        if (txt.isEmpty) return pw.Text('Sin descripción', style: pw.TextStyle(font: fu.r, fontSize: 9.5, color: const PdfColor.fromInt(0xFF777777)));
        final docN = parsearNota(descHtml(e));
        final renglones = <pw.Widget>[];
        var n = 0;
        for (final r in docN) {
          n = r.tipo == 'ordered' ? n + 1 : 0;
          final spans = <pw.InlineSpan>[
            for (final tr in r.tramos)
              pw.TextSpan(
                text: tr.texto,
                annotation: (tr.link != null && safeUrl(tr.link) != null) ? pw.AnnotationUrl(safeUrl(tr.link)!) : null,
                style: pw.TextStyle(
                  font: tr.negrita ? fu.xb : fu.r,
                  color: tr.link != null ? _azul : _negro,
                  decoration: pw.TextDecoration.combine([if (tr.subrayado || tr.link != null) pw.TextDecoration.underline, if (tr.tachado) pw.TextDecoration.lineThrough]),
                ),
              ),
          ];
          final texto = pw.RichText(text: pw.TextSpan(style: st(9.5), children: spans));
          renglones.add(r.tipo == 'p'
              ? texto
              : pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 6),
                  child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.SizedBox(width: 10, child: pw.Text(r.tipo == 'bullet' ? '•' : '$n.', style: st(9.5))), pw.Expanded(child: texto)]),
                ));
        }
        return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: renglones);
      }

      List<pw.Widget> tabla(List<Mov> l, String k) {
        final c = k == 'g' ? _rojo : _verde;
        return [
          pw.Padding(padding: const pw.EdgeInsets.only(top: 7, bottom: 2), child: pw.Text('${k == 'g' ? 'Gastos' : 'Ingresos'} (${l.length}) · ${money(Gastos.sum(l))}', style: st(9, f: fu.xb, color: c))),
          pw.Table(
            columnWidths: const {0: pw.FixedColumnWidth(44), 1: pw.FlexColumnWidth(), 2: pw.FixedColumnWidth(96), 3: pw.FixedColumnWidth(70)},
            children: [
              pw.TableRow(decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFBBBBBB), width: 0.75))), children: [th('Fecha'), th('Descripción'), th(k == 'g' ? 'Categoría' : 'Fuente'), th('Monto', der: true)]),
              for (final e in l)
                pw.TableRow(
                  verticalAlignment: pw.TableCellVerticalAlignment.top,
                  decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _lineaSuave, width: 0.75))),
                  children: [
                    celda(_prDate(e['d'] as String)),
                    pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5), child: desc(e)),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
                      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                        pw.Container(width: 6, height: 6, margin: const pw.EdgeInsets.only(right: 4, top: 3), decoration: pw.BoxDecoration(color: _color(s.catOf(k, e['c'])['color'] as String?), shape: pw.BoxShape.circle)),
                        pw.Expanded(child: pw.Text(s.catOf(k, e['c'])['name'] as String, style: st(9.5))),
                      ]),
                    ),
                    celda(money(Gastos.monto(e)), der: true, f: fu.b),
                  ],
                ),
            ],
          ),
        ];
      }

      if (o.month > 0) w.add(h2('Detalle de movimientos'));
      for (final m in mesesCon) {
        final l = all.where((e) => int.parse((e['d'] as String).substring(5, 7)) == m).toList()..sort((a, b) => (a['d'] as String).compareTo(b['d'] as String));
        final x = Gastos.totals(l);
        final lg = l.where((e) => e['k'] == 'g').toList(), li = l.where((e) => e['k'] == 'i').toList();
        if (o.month == 0) {
          w.add(pw.Container(
            width: double.infinity,
            margin: const pw.EdgeInsets.only(top: 16, bottom: 4),
            padding: const pw.EdgeInsets.only(bottom: 3),
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _negro, width: 1.5))),
            child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('${meses[m - 1]} ${o.year}'.toUpperCase(), style: st(12, f: fu.xb, ls: 0.5)),
              pw.Text(
                  [if (o.i) 'Ingresos ${money(x.i)}', if (o.g) 'Gastos ${money(x.g)}', if (o.g && o.i) 'Saldo ${money(x.saldo, true)}'].join(' · '),
                  style: st(8.5, f: fu.sb, color: _g444)),
            ]),
          ));
        }
        if (lg.isNotEmpty) w.addAll(tabla(lg, 'g'));
        if (li.isNotEmpty) w.addAll(tabla(li, 'i'));
      }
    }
  }

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4.copyWith(marginTop: 13 * PdfPageFormat.mm, marginBottom: 13 * PdfPageFormat.mm, marginLeft: 12 * PdfPageFormat.mm, marginRight: 12 * PdfPageFormat.mm),
    maxPages: 400,
    footer: (ctx) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 8),
      padding: const pw.EdgeInsets.only(top: 4),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: PdfColor.fromInt(0xFFC8C8C8), width: 0.5))),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Gastos e Importes · Javier Boccanera · $scope', style: st(7.5, color: _g666)),
        pw.Text('Página ${ctx.pageNumber} de ${ctx.pagesCount}', style: st(7.5, f: fu.sb, color: _g666)),
      ]),
    ),
    build: (_) => w,
  ));
  return doc.save();
}
