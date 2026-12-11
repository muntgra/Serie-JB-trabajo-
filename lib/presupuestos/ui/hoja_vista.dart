// =====================================================================================
//  VISTA PREVIA — «Así lo ve el cliente» (la hoja blanca de la derecha; en el celular, abajo)
// =====================================================================================
//  Es siempre PAPEL BLANCO (también en modo oscuro): muestra lo que va a recibir el cliente.
//  Sale de Hoja (lib/datos/hoja.dart), lo mismo que el PDF. Cada dato se puede tocar: lleva al
//  campo que lo edita, resaltado (Destinos.ir). Ctrl + clic sobre un link lo abre en vez de editar.
//  Medidas y colores: los de la hoja del HTML (.sheet, .sh-*).
// =====================================================================================

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../datos/hoja.dart';
import '../datos/presupuesto.dart';
import 'destinos.dart';
import 'estilo.dart';

const _tinta = Color(0xFF18181B), _gris = Color(0xFF52525B), _banda = Color(0xFFF4F4F5), _bandaTexto = Color(0xFF3F3F46);
const _cebra = Color(0xFFFAFAFA), _regla = Color(0xFFE4E4E7), _link = Color(0xFF1D4ED8), _vacio = Color(0xFFA1A1AA);

class HojaVista extends StatelessWidget {
  const HojaVista({super.key, required this.presupuesto, required this.destinos, this.a4 = false});
  final Presupuesto presupuesto;
  final Destinos destinos;
  /// PC: la hoja como una página A4 de verdad (ancho fijo de 794 px, alto mínimo de A4), achicada
  /// para entrar en el lugar que haya: se ve igual que el PDF, con sus proporciones.
  final bool a4;

  static const anchoA4 = 794.0, altoA4 = 1123.0;

  @override
  Widget build(BuildContext context) {
    if (!a4) return _hoja(context);
    return LayoutBuilder(builder: (context, cs) {
      final w = cs.maxWidth.isFinite ? cs.maxWidth : anchoA4;
      return Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: w < anchoA4 ? w : anchoA4,
          child: FittedBox(fit: BoxFit.fitWidth, alignment: Alignment.topCenter, child: SizedBox(width: anchoA4, child: _hoja(context))),
        ),
      );
    });
  }

  Widget _hoja(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(builder: (context, cs) {
      final chica = cs.maxWidth < 560;
      final h = Hoja(presupuesto);
      final f = chica ? 11.0 : 12.0;
      TextStyle st({double? s, FontWeight w = FontWeight.w400, Color c = _tinta, double? ls, bool link = false, FontStyle? estilo}) =>
          ts(s ?? f, w: w, c: link ? _link : c, h: 1.45, ls: ls, deco: link ? TextDecoration.underline : null, st: estilo);
      Widget ir(String spec, Widget child, {String link = '', EdgeInsets pad = EdgeInsets.zero}) => _Ir(destinos: destinos, spec: spec, link: link, padding: pad, child: child);
      Widget banda(String t, String spec) => ir(spec, Container(width: double.infinity, color: _banda, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), child: Text(t, style: st(s: 10, w: w8, c: _bandaTexto, ls: 1))));
      Widget lado(LadoHoja l) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            banda(l.titulo, l.ir),
            const SizedBox(height: 6),
            for (final x in l.lineas)
              ir(
                x.ir,
                Text.rich(TextSpan(children: [TextSpan(text: '${x.etiqueta}: ', style: st(w: w7)), TextSpan(text: x.valor, style: st(link: x.link.isNotEmpty))])),
                link: x.link,
                pad: const EdgeInsets.symmetric(horizontal: 8),
              ),
          ]);
      final wId = chica ? 30.0 : 34.0, wQ = chica ? 54.0 : 76.0, wP = chica ? 74.0 : 92.0, wT = chica ? 80.0 : 96.0;
      final px = chica ? 6.0 : 8.0;
      Widget th(String t, String spec, TextAlign al) => ir(spec, Padding(padding: EdgeInsets.symmetric(horizontal: px, vertical: 7), child: Text(t, textAlign: al, maxLines: 1, overflow: TextOverflow.clip, style: st(s: 10, w: w7, c: Z.blanco, ls: 0.8))));
      Widget td(String t, String spec, {TextAlign al = TextAlign.left, FontWeight w = FontWeight.w400, String link = ''}) =>
          ir(spec, Padding(padding: EdgeInsets.symmetric(horizontal: px, vertical: 6), child: Text(t, textAlign: al, style: st(w: w, link: link.isNotEmpty))), link: link);
      final total = fmtMoney(h.total).isEmpty ? '\$0' : fmtMoney(h.total);

      return Container(
        width: double.infinity,
        constraints: a4 ? const BoxConstraints(minHeight: altoA4) : null,
        padding: a4 ? const EdgeInsets.symmetric(horizontal: 58, vertical: 56) : chica ? const EdgeInsets.symmetric(horizontal: 16, vertical: 20) : const EdgeInsets.symmetric(horizontal: 36, vertical: 34),
        decoration: BoxDecoration(
          color: Z.blanco,
          borderRadius: BorderRadius.circular(a4 ? 3 : 6),
          boxShadow: a4
              ? [BoxShadow(color: Z.n(oscuro ? 0.55 : 0.10), blurRadius: 30, offset: const Offset(0, 12)), BoxShadow(color: Z.n(oscuro ? 0.4 : 0.06), blurRadius: 2, offset: const Offset(0, 1))]
              : [BoxShadow(color: Z.n(oscuro ? 0.5 : 0.08), blurRadius: 24, offset: const Offset(0, 6))],
        ),
        child: DefaultTextStyle(
          style: st(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // encabezado
            Container(
              padding: const EdgeInsets.only(bottom: 8),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _tinta, width: 3))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: ir(
                    'k:job.title',
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(Hoja.titulo, style: ts(chica ? 22 : 26, w: w8, c: _tinta, h: 1, ls: -0.5)),
                      if (h.trabajo.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(h.trabajo, style: st(s: chica ? 11.5 : 12.5, w: w6, c: _gris))),
                    ]),
                  ),
                ),
                const SizedBox(width: 16),
                ir(
                  'k:job.date',
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('Fecha', style: st(s: 11, c: _gris)),
                    Text(h.fecha.isEmpty ? '-' : h.fecha, style: st(s: 13, w: w7)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            // electricista | cliente
            if (chica) ...[lado(h.izquierda), const SizedBox(height: 14), lado(h.derecha)] else Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: lado(h.izquierda)), const SizedBox(width: 14), Expanded(child: lado(h.derecha))]),
            const SizedBox(height: 16),
            // descripción
            banda(Hoja.tituloDesc, 'k:job.description'),
            ir(
              'k:job.description',
              h.desc.isEmpty ? Text('Sin descripción todavía.', style: st(c: _vacio, estilo: FontStyle.italic)) : Text(h.desc, style: st()),
              pad: const EdgeInsets.all(8),
            ),
            const SizedBox(height: 8),
            // ítems
            Table(
              columnWidths: {0: FixedColumnWidth(wId), 1: const FlexColumnWidth(), 2: FixedColumnWidth(wQ), 3: FixedColumnWidth(wP), 4: FixedColumnWidth(wT)},
              defaultVerticalAlignment: TableCellVerticalAlignment.top,
              children: [
                TableRow(decoration: const BoxDecoration(color: _tinta), children: [
                  th(Hoja.columnas[0], 'item:0:desc', TextAlign.left),
                  th(Hoja.columnas[1], 'item:0:desc', TextAlign.left),
                  th(chica ? 'CANT.' : Hoja.columnas[2], 'item:0:qty', TextAlign.center),
                  th(Hoja.columnas[3], 'item:0:price', TextAlign.right),
                  th(Hoja.columnas[4], 'item:0:price', TextAlign.right),
                ]),
                if (h.items.isEmpty)
                  TableRow(decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _regla))), children: [
                    const SizedBox(),
                    ir('item:0:desc', Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), child: Text('Todavía no hay ítems. Clic acá para cargar el primero.', style: st(c: _vacio, estilo: FontStyle.italic)))),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                  ]),
                for (final (i, it) in h.items.indexed)
                  TableRow(
                    decoration: BoxDecoration(color: i.isOdd ? _cebra : null, border: const Border(bottom: BorderSide(color: _regla))),
                    children: [
                      td('${it.numero}', 'item:${it.pos}:desc'),
                      td(it.desc.isEmpty ? '-' : it.desc, 'item:${it.pos}:desc', link: it.link),
                      td(fmtQty(it.qty), 'item:${it.pos}:qty', al: TextAlign.center),
                      td(fmtMoney(it.price).isEmpty ? '-' : fmtMoney(it.price), 'item:${it.pos}:price', al: TextAlign.right),
                      td(fmtMoney(it.total).isEmpty ? '-' : fmtMoney(it.total), 'item:${it.pos}:price', al: TextAlign.right, w: w7),
                    ],
                  ),
              ],
            ),
            // total
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                color: _tinta,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text('TOTAL', style: st(s: 10, w: w7, c: Z.blanco, ls: 1)),
                  const SizedBox(width: 28),
                  Text(total, style: st(s: 14, w: w8, c: Z.blanco)),
                ]),
              ),
            ),
            // datos extras
            if (h.extras.isNotEmpty) ...[
              const SizedBox(height: 18),
              banda(Hoja.tituloExtras, 'extra:${h.extras.first.pos}:text'),
              const SizedBox(height: 6),
              for (final e in h.extras)
                ir(
                  'extra:${e.pos}:text',
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 14, child: Text('•', style: st())),
                    Expanded(child: Text(e.texto, style: st(link: e.link.isNotEmpty))),
                  ]),
                  link: e.link,
                  pad: const EdgeInsets.only(left: 8, right: 8, bottom: 2),
                ),
            ],
          ]),
        ),
      );
    });
  }
}

/// Un dato de la hoja que se puede tocar: lleva a su campo. Con Ctrl, si es un link, lo abre.
class _Ir extends StatefulWidget {
  const _Ir({required this.destinos, required this.spec, required this.child, this.link = '', this.padding = EdgeInsets.zero});
  final Destinos destinos;
  final String spec, link;
  final Widget child;
  final EdgeInsets padding;

  @override
  State<_Ir> createState() => _IrState();
}

class _IrState extends State<_Ir> {
  bool _h = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (widget.link.isNotEmpty && Destinos.conCtrl) {
              launchUrl(Uri.parse(widget.link), mode: LaunchMode.externalApplication);
              return;
            }
            widget.destinos.ir(widget.spec);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: widget.padding,
            decoration: BoxDecoration(
              color: _h ? const Color(0x1F2563EB) : Colors.transparent,
              borderRadius: BorderRadius.circular(3),
              boxShadow: _h ? const [BoxShadow(color: Color(0x242563EB), spreadRadius: 2)] : null,
            ),
            child: widget.child,
          ),
        ),
      );
}
