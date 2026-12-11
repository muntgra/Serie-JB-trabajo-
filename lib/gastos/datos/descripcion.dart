// =====================================================================================
//  DESCRIPCIÓN CON FORMATO — SEGURIDAD, texto plano y links
// =====================================================================================
//  Cada movimiento guarda:
//    t = texto plano (lo que se busca, se ordena y se cuenta contra el máximo de 600 letras)
//    h = HTML con formato (negrita, cursiva, subrayado, tachado, listas y LINKS), SOLO si tiene
//        formato de verdad; si no, no se guarda (el archivo pesa menos).
//  Copias fieles del HTML original:
//    safeUrl     → solo direcciones http/https válidas (nada de javascript:, data:, usuario:clave@...)
//    limpiarDesc → cleanHTML: reconstruye el HTML SOLO con las etiquetas permitidas. Es lo que
//                  impide que un texto pegado o un .json importado ejecute código.
//    htmlATexto  → htmlToText (con viñetas «•»)
//    tieneFormato→ hasFormat
//  Para mostrar y editar se usa el modelo de renglones de datos/notas.dart.
// =====================================================================================

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as hp;

const maxDesc = 600, maxUrl = 1500, maxHtml = 20000;

/// Etiquetas permitidas y a cuál se convierten (cualquier otra se descarta conservando su texto).
const _rtTags = {'B': 'b', 'STRONG': 'b', 'I': 'i', 'EM': 'i', 'U': 'u', 'S': 's', 'STRIKE': 's', 'DEL': 's', 'BR': 'br', 'UL': 'ul', 'OL': 'ol', 'LI': 'li', 'DIV': 'div', 'P': 'div'};
const _sinContenido = {'SCRIPT', 'STYLE', 'TEMPLATE', 'IFRAME', 'OBJECT', 'SVG', 'MATH', 'NOSCRIPT'};

/// (safeUrl) dirección http/https válida y normalizada, o null.
/// [loose] (lo que escribe/pega el usuario): acepta "maps.app.goo.gl/abc" o "www.sitio.com" y les
/// agrega https://. Sin [loose] (HTML que ya existe) exige el http(s):// escrito.
String? safeUrl(String? raw, {bool loose = false}) {
  var u = (raw ?? '').replaceAll(RegExp('[\u0000- \u007f-\u009f​-‏  ﻿]+'), '');
  if (u.isEmpty || u.length > maxUrl * 2) return null;
  if (!RegExp(r'^[a-z][a-z0-9+.\-]*:', caseSensitive: false).hasMatch(u)) {
    if (loose && RegExp(r'^(www\.)?[a-z0-9\-]+(\.[a-z0-9\-]+)+([/?#:]|$)', caseSensitive: false).hasMatch(u)) {
      u = 'https://$u';
    } else {
      return null;
    }
  }
  final x = Uri.tryParse(u);
  if (x == null || (x.scheme != 'http' && x.scheme != 'https') || x.userInfo.isNotEmpty || !x.host.contains('.')) return null;
  // (como new URL(u).href del navegador: «https://sitio.com» queda «https://sitio.com/»)
  final href = (x.path.isEmpty && !x.hasQuery && !x.hasFragment) ? '$u/' : x.toString();
  if (href.length > maxUrl) return null;
  return href;
}

dom.Element _cuerpo(String html) {
  final frag = hp.parseFragment(html);
  final raiz = dom.Element.tag('div');
  for (final n in frag.nodes.toList()) {
    raiz.append(n);
  }
  return raiz;
}

/// (cleanHTML) HTML seguro: solo b, i, u, s, br, ul, ol, li, div y links http/https (con
/// target=_blank, rel=noopener noreferrer y title = la dirección real).
String limpiarDesc(String? html) {
  final s = html ?? '';
  if (s.isEmpty) return '';
  final dom.Element src;
  try {
    src = _cuerpo(s);
  } catch (_) {
    return _esc(s);
  }
  final out = dom.Element.tag('div');
  void walk(dom.Node from, dom.Element dst, bool inA) {
    for (final n in from.nodes.toList()) {
      if (n is dom.Text) {
        dst.append(dom.Text(n.data));
        continue;
      }
      if (n is! dom.Element) continue;
      final tagName = (n.localName ?? '').toUpperCase();
      if (_sinContenido.contains(tagName)) continue;
      final tag = _rtTags[tagName];
      if (tag != null) {
        final el = dom.Element.tag(tag);
        if (tag != 'br') walk(n, el, inA);
        dst.append(el);
        continue;
      }
      if (tagName == 'A' && !inA) {
        final u = safeUrl(n.attributes['href']);
        if (u != null) {
          final el = dom.Element.tag('a')
            ..attributes['href'] = u
            ..attributes['target'] = '_blank'
            ..attributes['rel'] = 'noopener noreferrer'
            ..attributes['title'] = u;
          walk(n, el, true);
          if (el.text.trim().isNotEmpty) dst.append(el);
          continue;
        }
      }
      walk(n, dst, inA); // etiqueta no permitida (o link inválido): se descarta pero se conserva su texto
    }
  }

  walk(src, out, false);
  return out.innerHtml;
}

String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll("'", '&#39;');

/// (esc) texto → HTML escapado.
String escHtml(Object? v) => _esc(v?.toString() ?? '');

/// (htmlToText) texto plano de la descripción, con viñetas «•».
String htmlATexto(String? html) {
  final s = html ?? '';
  if (s.isEmpty) return '';
  final dom.Element raiz;
  try {
    raiz = _cuerpo(s);
  } catch (_) {
    return s;
  }
  final b = StringBuffer();
  void walk(dom.Node n) {
    if (n is dom.Text) {
      b.write(n.data);
      return;
    }
    if (n is! dom.Element) return;
    final tag = (n.localName ?? '').toLowerCase();
    if (tag == 'br') {
      b.write('\n');
      return;
    }
    if (tag == 'li') b.write('• ');
    for (final h in n.nodes) {
      walk(h);
    }
    if (tag == 'div' || tag == 'p' || tag == 'li') b.write('\n');
  }

  for (final n in raiz.nodes) {
    walk(n);
  }
  return b
      .toString()
      .replaceAll(' ', ' ')
      .replaceAllMapped(RegExp(r'([^\n])•'), (m) => '${m.group(1)}\n•')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// (hasFormat) ¿el HTML tiene formato real (negrita, listas, links...)?
bool tieneFormato(String html) => RegExp(r'<(b|i|u|s|ul|ol|a)[\s>]').hasMatch(html);

/// (descHTML) HTML con que se muestra la descripción de un movimiento.
// (limpiarDesc lee todo el HTML: cada fila de la lista lo pedía en cada redibujo y eso trababa el
// celular al desplazar o buscar. Se recuerda el resultado de cada descripción.)
final _limpias = <String, String>{};

String descHtml(Map e) {
  final h = e['h'];
  if (h is String && h.isNotEmpty) {
    final c = _limpias[h];
    if (c != null) return c;
    if (_limpias.length > 3000) _limpias.clear();
    return _limpias[h] = limpiarDesc(h);
  }
  return escHtml(e['t'] ?? '').replaceAll('\n', '<br>');
}

/// Link a Google Maps que BUSCA el texto (botón del pin).
String linkMaps(String texto) => 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeQueryComponent(texto.replaceAll(RegExp(r'\s+'), ' ').trim()).replaceAll('+', '%20')}';
