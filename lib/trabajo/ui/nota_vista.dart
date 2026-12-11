// =====================================================================================
//  NOTA (solo lectura) — dibuja una nota guardada (HTML) como en el registro (.editor-content)
// =====================================================================================
//  Párrafos, listas con viñeta o numeradas, negrita, cursiva, subrayado, colores, resaltado,
//  links (se abren en el navegador) y la etiqueta gris «No aplica». Los espacios y saltos de
//  renglón se respetan (white-space: pre-wrap del original).
// =====================================================================================

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../datos/notas.dart';
import '../datos/util.dart';
import 'estilo.dart';

Future<void> abrirLink(String? url) async {
  final u = urlSegura(url);
  if (u.isEmpty) return;
  try {
    await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

class NotaVista extends StatefulWidget {
  const NotaVista(this.html, {super.key, this.size = 14, this.color, this.alto = 1.625, this.seleccionable = false});
  final String? html;
  final double size;
  final Color? color;
  final double alto;
  final bool seleccionable;

  @override
  State<NotaVista> createState() => _NotaVistaState();
}

class _NotaVistaState extends State<NotaVista> {
  final _links = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final r in _links) {
      r.dispose();
    }
    super.dispose();
  }

  TextSpan _span(Tramo t, Pal p, Color base) {
    if (t.na) {
      return TextSpan(children: [
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: BoxDecoration(color: const Color(0x1F71717A), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0x4071717A))),
            child: Text('No aplica', style: ts(11, w: w6, c: p.oscuro ? Z.z400 : Z.z600, h: 1.5)),
          ),
        ),
      ]);
    }
    TapGestureRecognizer? rec;
    if (t.link != null && t.link!.isNotEmpty) {
      rec = TapGestureRecognizer()..onTap = () => abrirLink(t.link);
      _links.add(rec);
    }
    final color = rec != null ? p.link : (t.color != null ? colorDe(t.color) : base);
    final deco = <TextDecoration>[if (t.subrayado || rec != null) TextDecoration.underline, if (t.tachado) TextDecoration.lineThrough];
    return TextSpan(
      text: t.texto,
      recognizer: rec,
      mouseCursor: rec != null ? SystemMouseCursors.click : null,
      style: TextStyle(
        fontWeight: t.negrita ? w7 : null,
        fontStyle: t.cursiva ? FontStyle.italic : null,
        color: color,
        backgroundColor: t.fondo != null ? colorDe(t.fondo) : null,
        decoration: deco.isEmpty ? null : TextDecoration.combine(deco),
        decorationColor: color,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _links) {
      r.dispose();
    }
    _links.clear();
    final p = Pal.de(context);
    final base = widget.color ?? p.medio;
    final doc = parsearNota(widget.html);
    if (doc.isEmpty) return const SizedBox.shrink();
    final estilo = ts(widget.size, c: base, h: widget.alto);
    final hijos = <Widget>[];
    String? anterior;
    var n = 0;
    for (final r in doc) {
      n = r.tipo == 'ordered' ? n + 1 : 0;
      final spans = [for (final t in r.tramos) _span(t, p, base)];
      final al = r.alineacion == 'center' ? TextAlign.center : (r.alineacion == 'right' ? TextAlign.right : (r.alineacion == 'justify' ? TextAlign.justify : TextAlign.left));
      Widget texto = Text.rich(TextSpan(style: estilo, children: spans.isEmpty ? [const TextSpan(text: '​')] : spans), textAlign: al);
      // aire entre párrafos (<p> + <p>) y alrededor de las listas (como el CSS del registro)
      double arriba = 0;
      final esLista = r.tipo != 'p';
      if (anterior != null) {
        if (esLista && anterior == 'p') arriba = 8;
        if (!esLista && anterior != 'p') arriba = 8;
        if (!esLista && anterior == 'p' && r.deParrafo) arriba = 7.2;
      } else if (esLista) {
        arriba = 8;
      }
      if (esLista) {
        texto = Padding(
          padding: const EdgeInsets.only(left: 24),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 20, child: Text(r.tipo == 'bullet' ? '•' : '$n.', style: estilo.copyWith(fontWeight: r.tipo == 'bullet' ? w7 : null))),
            Expanded(child: texto),
          ]),
        );
      }
      hijos.add(Padding(padding: EdgeInsets.only(top: arriba), child: texto));
      anterior = r.tipo;
    }
    if (anterior != null && anterior != 'p') hijos.add(const SizedBox(height: 8));
    final col = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: hijos);
    return widget.seleccionable ? SelectionArea(child: col) : col;
  }
}
