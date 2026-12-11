// =====================================================================================
//  DESCRIPCIÓN (solo lectura) — cómo se ve en las filas de las listas (.r-desc del HTML)
// =====================================================================================
//  Negrita, cursiva, subrayado, tachado, viñetas, numeración y links (un clic en el link lo abre
//  en el navegador / Google Maps; un clic en el resto de la fila abre el movimiento). Como en el
//  HTML, se ven hasta 4 renglones y el resto queda cortado con «…».
// =====================================================================================

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../datos/descripcion.dart';
import '../datos/notas.dart';
import 'estilo.dart';

Future<void> abrirLink(String? url) async {
  final u = safeUrl(url);
  if (u == null) return;
  try {
    await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

class DescVista extends StatefulWidget {
  const DescVista(this.mov, {super.key, this.estilo, this.maxLineas = 4});
  final Map mov;
  final TextStyle? estilo;
  final int? maxLineas;

  @override
  State<DescVista> createState() => _DescVistaState();
}

class _DescVistaState extends State<DescVista> {
  final _links = <TapGestureRecognizer>[];

  void _soltar() {
    for (final r in _links) {
      r.dispose();
    }
    _links.clear();
  }

  @override
  void dispose() {
    _soltar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _soltar();
    final p = Pal.de(context);
    final doc = parsearNota(descHtml(widget.mov));
    final spans = <InlineSpan>[];
    var n = 0;
    for (var i = 0; i < doc.length; i++) {
      final r = doc[i];
      if (i > 0) spans.add(const TextSpan(text: '\n'));
      n = r.tipo == 'ordered' ? n + 1 : 0;
      if (r.tipo == 'bullet') spans.add(const TextSpan(text: '•  '));
      if (r.tipo == 'ordered') spans.add(TextSpan(text: '$n.  '));
      for (final t in r.tramos) {
        TapGestureRecognizer? rec;
        if (t.link != null && safeUrl(t.link) != null) {
          rec = TapGestureRecognizer()..onTap = () => abrirLink(t.link);
          _links.add(rec);
        }
        final deco = <TextDecoration>[if (t.subrayado || rec != null) TextDecoration.underline, if (t.tachado) TextDecoration.lineThrough];
        spans.add(TextSpan(
          text: t.texto,
          recognizer: rec,
          mouseCursor: rec != null ? SystemMouseCursors.click : null,
          style: TextStyle(
            fontWeight: t.negrita ? w8 : null,
            fontStyle: t.cursiva ? FontStyle.italic : null,
            color: rec != null ? p.link : null,
            decoration: deco.isEmpty ? null : TextDecoration.combine(deco),
            decorationColor: rec != null ? p.link : null,
          ),
        ));
      }
    }
    return Text.rich(
      TextSpan(children: spans),
      style: widget.estilo,
      maxLines: widget.maxLineas,
      overflow: widget.maxLineas == null ? null : TextOverflow.ellipsis,
    );
  }
}
