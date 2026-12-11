// =====================================================================================
//  NOTAS CON FORMATO — se guardan en HTML, igual que en el registro original
// =====================================================================================
//  Las notas (de la jornada, de cada destino, de los lugares y de los contactos) llevan
//  formato: negrita, cursiva, subrayado, listas, colores, resaltado, links, alineación y la
//  etiqueta «No aplica». En el registro viejo eran HTML y en el respaldo .json también lo
//  son: la app las sigue guardando en HTML para que los respaldos sirvan en los dos sentidos.
//
//  Un solo modelo intermedio para todo (NotaDoc = renglones con tramos de texto):
//    HTML ──parsearNota──► NotaDoc ──► pantalla (ui/nota_vista.dart), PDF (datos/pdf.dart)
//                              ▲ │
//            deltaANota ───────┘ └──── notaADelta ──► editor (flutter_quill, ui/editor_nota.dart)
//    NotaDoc ──notaAHtml──► HTML (lo que se guarda)
//
//  limpiarNota() es la copia de cleanNoteHTML (SEGURIDAD: NOTAS LIMPIAS): todo HTML de notas
//  que ENTRA (al abrir, al importar, al guardar) pasa por acá. Una nota sin nada raro vuelve
//  EXACTAMENTE igual (no se reescriben las notas de siempre).
// =====================================================================================

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as hp;

// ── Limpieza (cleanNoteHTML) ─────────────────────────────────────────────────────

final _keep = RegExp(r'^(B|STRONG|I|EM|U|S|STRIKE|SUB|SUP|BR|HR|P|DIV|SPAN|FONT|UL|OL|LI|A|BLOCKQUOTE|PRE|CODE|H[1-6]|SMALL|MARK)$');
final _drop = RegExp(r'^(SCRIPT|STYLE|IFRAME|FRAME|FRAMESET|OBJECT|EMBED|APPLET|SVG|MATH|IMG|PICTURE|VIDEO|AUDIO|SOURCE|TRACK|CANVAS|LINK|META|BASE|FORM|INPUT|BUTTON|TEXTAREA|SELECT|OPTION|TEMPLATE|NOSCRIPT|PORTAL|DIALOG|MARQUEE)$');
const _xhtml = 'http://www.w3.org/1999/xhtml';

dom.Element _fragmento(String html) {
  final frag = hp.parseFragment(html);
  final raiz = dom.Element.tag('div');
  for (final n in frag.nodes.toList()) {
    raiz.append(n);
  }
  return raiz;
}

/// (cleanNoteHTML) deja solo formato de texto; saca lo que puede ejecutar algo o traer cosas de afuera.
String limpiarNota(String? html) {
  final s = html ?? '';
  if (!RegExp(r'[<&]').hasMatch(s)) return s;
  final dom.Element raiz;
  try {
    raiz = _fragmento(s);
  } catch (_) {
    return s.replaceAll('<', '&lt;');
  }
  var cambio = false;
  void recorrer(dom.Node nodo) {
    for (final n in nodo.nodes.toList()) {
      if (n is dom.Comment) {
        n.remove();
        cambio = true;
        continue;
      }
      if (n is! dom.Element) continue;
      final tag = (n.localName ?? '').toUpperCase();
      if (_drop.hasMatch(tag) || (n.namespaceUri != null && n.namespaceUri != _xhtml)) {
        n.remove();
        cambio = true;
        continue;
      }
      recorrer(n);
      if (!_keep.hasMatch(tag)) {
        final hijos = n.nodes.toList();
        final padre = n.parentNode!;
        for (final h in hijos) {
          padre.insertBefore(h, n);
        }
        n.remove();
        cambio = true;
        continue;
      }
      for (final k in n.attributes.keys.toList()) {
        final nombre = k.toString().toLowerCase();
        final v = n.attributes[k] ?? '';
        var ok = false;
        if (nombre == 'href') {
          ok = tag == 'A' && RegExp(r'^\s*(https?:|mailto:|tel:)', caseSensitive: false).hasMatch(v);
        } else if (nombre == 'style') {
          ok = !RegExp(r'url\s*\(|expression|javascript:|@import|behavior|-moz-binding', caseSensitive: false).hasMatch(v);
        } else if (nombre == 'class' || nombre == 'title' || nombre == 'dir' || nombre == 'rel') {
          ok = true;
        } else if (nombre == 'target') {
          ok = v == '_blank';
        } else if (nombre == 'color' || nombre == 'face' || nombre == 'size') {
          ok = tag == 'FONT' && RegExp(r'^[#\w\s,.-]*$').hasMatch(v);
        } else if (nombre == 'contenteditable') {
          ok = v == 'false';
        }
        if (!ok) {
          n.attributes.remove(k);
          cambio = true;
        }
      }
    }
  }
  recorrer(raiz);
  return cambio ? raiz.innerHtml : s;
}

/// (noteText) texto plano de una nota.
String textoDeNota(String? html) {
  final s = html ?? '';
  if (!s.contains('<') && !s.contains('&')) return s;
  try {
    return _fragmento(s).text;
  } catch (_) {
    return s;
  }
}

/// ¿La nota tiene algo escrito? (prHasNotes / chequeos de "<br>" vacío)
bool notaConTexto(String? html) => textoDeNota(html).trim().isNotEmpty;

/// (iaHtmlText) nota → texto plano con renglones, para el prompt de la IA.
String notaATextoPlano(String? html) {
  final pre = (html ?? '').replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '\n- ').replaceAll(RegExp(r'</(p|div|li|ul)>|<br\s*/?>', caseSensitive: false), '\n');
  final t = textoDeNota(pre);
  return t.replaceAll(' ', ' ').replaceAll(RegExp(r'[ \t]+'), ' ').replaceAll(RegExp(r'\n\s*\n+'), '\n').trim();
}

// ── Modelo intermedio ───────────────────────────────────────────────────────────

/// Un pedazo de texto con su formato.
class Tramo {
  Tramo(this.texto, {this.negrita = false, this.cursiva = false, this.subrayado = false, this.tachado = false, this.color, this.fondo, this.link, this.na = false});
  String texto;
  bool negrita, cursiva, subrayado, tachado;
  String? color; // '#rrggbb'
  String? fondo; // '#rrggbb'
  String? link;
  bool na; // etiqueta gris «No aplica»

  bool mismoFormato(Tramo o) => negrita == o.negrita && cursiva == o.cursiva && subrayado == o.subrayado && tachado == o.tachado && color == o.color && fondo == o.fondo && link == o.link && na == o.na;
}

/// Un renglón: párrafo, ítem de lista con viñeta o numerado. [deParrafo]: venía de un <p> (lleva un poco de aire arriba, como en el registro).
class Renglon {
  Renglon({this.tipo = 'p', this.alineacion, this.deParrafo = false});
  String tipo; // 'p' | 'bullet' | 'ordered'
  String? alineacion; // null | 'center' | 'right' | 'justify'
  bool deParrafo;
  final tramos = <Tramo>[];
  bool get vacio => tramos.every((t) => t.texto.isEmpty);
  String get texto => tramos.map((t) => t.texto).join();
}

typedef NotaDoc = List<Renglon>;

// Colores de la etiqueta «No aplica» dentro del editor (así se reconoce al volver a HTML).
const naColor = '#71717a';
const naFondo = '#ececee';

String? _colorCss(String? v) {
  if (v == null) return null;
  final s = v.trim().toLowerCase();
  if (s.isEmpty || s == 'transparent' || s == 'inherit' || s == 'initial') return null;
  var m = RegExp(r'^#([0-9a-f]{6})$').firstMatch(s);
  if (m != null) return '#${m.group(1)}';
  m = RegExp(r'^#([0-9a-f])([0-9a-f])([0-9a-f])$').firstMatch(s);
  if (m != null) return '#${m.group(1)}${m.group(1)}${m.group(2)}${m.group(2)}${m.group(3)}${m.group(3)}';
  m = RegExp(r'^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)(?:\s*,\s*([\d.]+))?\s*\)$').firstMatch(s);
  if (m != null) {
    if (m.group(4) != null && (double.tryParse(m.group(4)!) ?? 1) == 0) return null;
    String h(String x) => (int.parse(x).clamp(0, 255)).toRadixString(16).padLeft(2, '0');
    return '#${h(m.group(1)!)}${h(m.group(2)!)}${h(m.group(3)!)}';
  }
  const nombres = {
    'black': '#000000', 'white': '#ffffff', 'red': '#ff0000', 'green': '#008000', 'blue': '#0000ff', 'yellow': '#ffff00',
    'orange': '#ffa500', 'purple': '#800080', 'gray': '#808080', 'grey': '#808080', 'pink': '#ffc0cb', 'brown': '#a52a2a',
  };
  return nombres[s];
}

Map<String, String> _estilos(String? style) {
  final out = <String, String>{};
  for (final d in (style ?? '').split(';')) {
    final i = d.indexOf(':');
    if (i <= 0) continue;
    out[d.substring(0, i).trim().toLowerCase()] = d.substring(i + 1).trim();
  }
  return out;
}

final _cacheNotas = <String, NotaDoc>{};

/// HTML → renglones. Se guarda en memoria (las tarjetas se redibujan seguido).
NotaDoc parsearNota(String? html) {
  final s = html ?? '';
  final c = _cacheNotas[s];
  if (c != null) return c;
  final doc = _parsear(s);
  if (_cacheNotas.length > 3000) _cacheNotas.clear();
  _cacheNotas[s] = doc;
  return doc;
}

NotaDoc _parsear(String html) {
  final out = <Renglon>[];
  if (html.trim().isEmpty) return out;
  final dom.Element raiz;
  try {
    raiz = _fragmento(html);
  } catch (_) {
    return [Renglon()..tramos.add(Tramo(html))];
  }
  Renglon? actual;
  var tipoActual = 'p';
  String? alinActual;
  var deP = false;

  Renglon renglon() => actual ??= Renglon(tipo: tipoActual, alineacion: alinActual, deParrafo: deP);
  void cerrar({bool aunVacio = false}) {
    if (actual != null && (!actual!.vacio || aunVacio)) out.add(actual!);
    actual = null;
  }

  late final void Function(dom.Element, Tramo) bloque;

  void inline(dom.Node n, Tramo f) {
    if (n is dom.Text) {
      final t = n.data;
      if (t.isEmpty) return;
      // texto suelto con solo saltos/espacios entre bloques: no forma un renglón
      if (actual == null && t.trim().isEmpty && t.contains('\n')) return;
      final tr = Tramo(t, negrita: f.negrita, cursiva: f.cursiva, subrayado: f.subrayado, tachado: f.tachado, color: f.color, fondo: f.fondo, link: f.link, na: f.na);
      renglon().tramos.add(tr);
      return;
    }
    if (n is! dom.Element) return;
    final tag = (n.localName ?? '').toLowerCase();
    final est = _estilos(n.attributes['style']);
    if (tag == 'br') {
      cerrar(aunVacio: true);
      return;
    }
    if (const {'p', 'div', 'li', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'blockquote', 'pre', 'ul', 'ol', 'hr'}.contains(tag)) {
      bloque(n, f);
      return;
    }
    final g = Tramo('', negrita: f.negrita, cursiva: f.cursiva, subrayado: f.subrayado, tachado: f.tachado, color: f.color, fondo: f.fondo, link: f.link, na: f.na);
    final clases = (n.attributes['class'] ?? '').split(' ');
    if (clases.contains('na-pill') || (n.attributes['contenteditable'] == 'false' && (est['border'] ?? est['border-style'] ?? '').contains('dashed'))) {
      renglon().tramos.add(Tramo('No aplica', na: true));
      return;
    }
    if (tag == 'b' || tag == 'strong' || (int.tryParse(est['font-weight'] ?? '') ?? 0) >= 600 || est['font-weight'] == 'bold') g.negrita = true;
    if (tag == 'i' || tag == 'em' || est['font-style'] == 'italic') g.cursiva = true;
    if (tag == 'u' || (est['text-decoration'] ?? est['text-decoration-line'] ?? '').contains('underline')) g.subrayado = true;
    if (tag == 's' || tag == 'strike' || (est['text-decoration'] ?? est['text-decoration-line'] ?? '').contains('line-through')) g.tachado = true;
    if (tag == 'a') g.link = n.attributes['href'];
    if (tag == 'font') g.color = _colorCss(n.attributes['color']) ?? g.color;
    if (tag == 'mark') g.fondo = '#fef08a';
    g.color = _colorCss(est['color']) ?? g.color;
    g.fondo = _colorCss(est['background-color'] ?? est['background']) ?? g.fondo;
    for (final h in n.nodes) {
      inline(h, g);
    }
  }

  void bloqueImpl(dom.Element e, Tramo f) {
    final tag = (e.localName ?? '').toLowerCase();
    final est = _estilos(e.attributes['style']);
    final prevTipo = tipoActual, prevAlin = alinActual, prevP = deP;
    if (tag == 'hr') {
      cerrar();
      return;
    }
    if (tag == 'ul' || tag == 'ol') {
      cerrar();
      final t = tag == 'ul' ? 'bullet' : 'ordered';
      for (final h in e.nodes) {
        if (h is dom.Element && (h.localName ?? '') == 'li') {
          tipoActual = t;
          bloqueImpl(h, f);
        } else if (h is dom.Text && h.data.trim().isEmpty) {
          continue;
        } else {
          tipoActual = t;
          inline(h, f);
          cerrar();
        }
      }
      tipoActual = prevTipo;
      alinActual = prevAlin;
      deP = prevP;
      return;
    }
    cerrar();
    if (tag != 'li') tipoActual = prevTipo == 'p' ? 'p' : prevTipo;
    final al = (est['text-align'] ?? '').toLowerCase();
    if (al == 'center' || al == 'right' || al == 'justify') {
      alinActual = al;
    } else if (al == 'left' || al == 'start') {
      alinActual = null;
    }
    deP = tag == 'p';
    final vacioAntes = out.length;
    final sinHijos = e.nodes.isEmpty;
    for (final h in e.nodes) {
      inline(h, f);
    }
    // <div><br></div> = un renglón vacío; el <br> ya lo agregó. <div></div> también cuenta como renglón.
    if (actual != null) {
      cerrar();
    } else if (sinHijos && out.length == vacioAntes) {
      out.add(Renglon(tipo: tipoActual, alineacion: alinActual, deParrafo: deP));
    }
    tipoActual = prevTipo;
    alinActual = prevAlin;
    deP = prevP;
  }

  bloque = bloqueImpl;
  final base = Tramo('');
  for (final n in raiz.nodes) {
    inline(n, base);
  }
  cerrar();
  // los renglones vacíos del final no se muestran (el navegador tampoco les daba alto visible)
  while (out.isNotEmpty && out.last.vacio && out.last.tipo == 'p') {
    out.removeLast();
  }
  return out;
}

// ── HTML de salida ────────────────────────────────────────────────────────────────

String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
String _escAttr(String s) => _esc(s).replaceAll('"', '&quot;');

String _tramoHtml(Tramo t) {
  if (t.na) return '<span contenteditable="false" class="na-pill">No aplica</span>';
  var h = _esc(t.texto);
  if (t.tachado) h = '<s>$h</s>';
  if (t.subrayado) h = '<u>$h</u>';
  if (t.cursiva) h = '<i>$h</i>';
  if (t.negrita) h = '<b>$h</b>';
  final st = <String>[];
  if (t.color != null) st.add('color: ${t.color};');
  if (t.fondo != null) st.add('background-color: ${t.fondo};');
  if (st.isNotEmpty) h = '<span style="${st.join(' ')}">$h</span>';
  if (t.link != null && t.link!.isNotEmpty) h = '<a href="${_escAttr(t.link!)}" target="_blank">$h</a>';
  return h;
}

/// Renglones → HTML (lo que se guarda). Párrafos como <div>, listas como <ul>/<ol>.
String notaAHtml(NotaDoc doc) {
  final b = StringBuffer();
  String? lista;
  void cerrarLista() {
    if (lista != null) b.write(lista == 'bullet' ? '</ul>' : '</ol>');
    lista = null;
  }
  // sin renglones vacíos al final
  final rs = [...doc];
  while (rs.isNotEmpty && rs.last.vacio) {
    rs.removeLast();
  }
  for (final r in rs) {
    final contenido = r.vacio ? '<br>' : r.tramos.map(_tramoHtml).join();
    final al = r.alineacion != null ? ' style="text-align: ${r.alineacion};"' : '';
    if (r.tipo == 'bullet' || r.tipo == 'ordered') {
      if (lista != r.tipo) {
        cerrarLista();
        lista = r.tipo;
        b.write(r.tipo == 'bullet' ? '<ul>' : '<ol>');
      }
      b.write('<li$al>$contenido</li>');
    } else {
      cerrarLista();
      final tag = r.deParrafo ? 'p' : 'div';
      b.write('<$tag$al>$contenido</$tag>');
    }
  }
  cerrarLista();
  return b.toString();
}

// ── Editor (Delta de Quill) ───────────────────────────────────────────────────────

/// Renglones → operaciones Delta (JSON) para el editor.
List<Map<String, dynamic>> notaADelta(NotaDoc doc) {
  final ops = <Map<String, dynamic>>[];
  for (final r in doc) {
    for (final t in r.tramos) {
      if (t.texto.isEmpty && !t.na) continue;
      final a = <String, dynamic>{};
      if (t.na) {
        a['color'] = naColor;
        a['background'] = naFondo;
        ops.add({'insert': 'No aplica', 'attributes': a});
        continue;
      }
      if (t.negrita) a['bold'] = true;
      if (t.cursiva) a['italic'] = true;
      if (t.subrayado) a['underline'] = true;
      if (t.tachado) a['strike'] = true;
      if (t.color != null) a['color'] = t.color;
      if (t.fondo != null) a['background'] = t.fondo;
      if (t.link != null && t.link!.isNotEmpty) a['link'] = t.link;
      // dentro del editor un salto de renglón va como renglón aparte
      final partes = t.texto.split('\n');
      for (var i = 0; i < partes.length; i++) {
        if (partes[i].isNotEmpty) ops.add({'insert': partes[i], if (a.isNotEmpty) 'attributes': Map<String, dynamic>.from(a)});
        if (i < partes.length - 1) ops.add({'insert': '\n', if (r.tipo != 'p') 'attributes': {'list': r.tipo}});
      }
    }
    final la = <String, dynamic>{};
    if (r.tipo != 'p') la['list'] = r.tipo;
    if (r.alineacion != null) la['align'] = r.alineacion;
    ops.add({'insert': '\n', if (la.isNotEmpty) 'attributes': la});
  }
  if (ops.isEmpty) ops.add({'insert': '\n'});
  return ops;
}

/// Operaciones Delta (JSON) del editor → renglones.
NotaDoc deltaANota(List<dynamic> ops) {
  final out = <Renglon>[];
  var pend = <Tramo>[];
  for (final op in ops) {
    if (op is! Map) continue;
    final ins = op['insert'];
    if (ins is! String) continue;
    final a = (op['attributes'] as Map?) ?? const {};
    final partes = ins.split('\n');
    for (var i = 0; i < partes.length; i++) {
      final txt = partes[i];
      if (txt.isNotEmpty) {
        final esNa = a['color'] == naColor && a['background'] == naFondo && txt.trim() == 'No aplica';
        final t = esNa
            ? Tramo('No aplica', na: true)
            : Tramo(txt,
                negrita: a['bold'] == true,
                cursiva: a['italic'] == true,
                subrayado: a['underline'] == true,
                tachado: a['strike'] == true,
                color: _colorCss(a['color']?.toString()),
                fondo: _colorCss(a['background']?.toString()),
                link: a['link']?.toString());
        if (pend.isNotEmpty && pend.last.mismoFormato(t) && !t.na) {
          pend.last.texto += t.texto;
        } else {
          pend.add(t);
        }
      }
      if (i < partes.length - 1) {
        final r = Renglon(tipo: (a['list'] == 'bullet' || a['list'] == 'ordered') ? a['list'] as String : 'p', alineacion: (a['align'] == 'center' || a['align'] == 'right' || a['align'] == 'justify') ? a['align'] as String : null);
        r.tramos.addAll(pend);
        out.add(r);
        pend = <Tramo>[];
      }
    }
  }
  if (pend.isNotEmpty) out.add(Renglon()..tramos.addAll(pend));
  return out;
}

/// Nota construida por la IA (iaNoteHTML / iaParas): ya viene armada como HTML seguro.
String escaparTexto(String s) => _esc(s).replaceAll('"', '&quot;').replaceAll("'", '&#39;');
