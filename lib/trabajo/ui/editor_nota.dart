// =====================================================================================
//  EDITOR DE NOTAS — el «Word» de las notas (jornada, destino, lugar, contacto)
// =====================================================================================
//  Usa flutter_quill. La nota entra y sale en HTML (ver datos/notas.dart): si no se toca,
//  se devuelve EXACTAMENTE el HTML original (las notas de siempre no se reescriben).
//  Barra completa (notas globales): Negrita, Cursiva, Subrayado, Lista | Izquierda, Centrar |
//  Color de texto, Resaltador | Enlace, Limpiar formato.  Barra corta (destino, lugar,
//  contacto): Negrita, Cursiva, Enlace, Color de texto. Igual que en el registro original.
//  Tres guiones seguidos (---) se convierten en la etiqueta gris «No aplica».
// =====================================================================================

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../datos/notas.dart';
import 'estilo.dart';
import 'iconos.dart';

/// Lo que se edita en una nota. Guardar con [html].
class NotaControlador {
  NotaControlador([String? html]) : _original = html ?? '' {
    final ops = notaADelta(parsearNota(_original));
    quill = QuillController(document: Document.fromJson(ops), selection: const TextSelection.collapsed(offset: 0));
    _inicial = jsonEncode(quill.document.toDelta().toJson());
    quill.addListener(_alCambiar);
  }

  late final QuillController quill;
  final String _original;
  late final String _inicial;
  bool _reemplazando = false;
  VoidCallback? alCambiar;

  /// ¿Cambió algo respecto de lo que se abrió?
  bool get cambio => jsonEncode(quill.document.toDelta().toJson()) != _inicial;

  /// La nota en HTML (limpia). Si no se tocó, la original tal cual.
  String get html {
    if (!cambio) return _original;
    final doc = deltaANota(quill.document.toDelta().toJson());
    if (doc.every((r) => r.vacio)) return '';
    return limpiarNota(notaAHtml(doc));
  }

  /// Texto plano (para saber si está vacía).
  String get texto => quill.document.toPlainText().trim();

  void _alCambiar() {
    if (!_reemplazando) _tresGuiones();
    alCambiar?.call();
  }

  // (setupSmartEditorForNode) "---" → «No aplica»
  void _tresGuiones() {
    final sel = quill.selection;
    if (!sel.isCollapsed || sel.baseOffset < 3) return;
    final txt = quill.document.toPlainText();
    final o = sel.baseOffset;
    if (o > txt.length || txt.substring(o - 3, o) != '---') return;
    _reemplazando = true;
    try {
      quill.replaceText(o - 3, 3, 'No aplica', null);
      quill.formatText(o - 3, 9, const ColorAttribute(naColor));
      quill.formatText(o - 3, 9, const BackgroundAttribute(naFondo));
      quill.replaceText(o + 6, 0, ' ', TextSelection.collapsed(offset: o + 7));
      quill.formatText(o + 6, 1, const ColorAttribute(null));
      quill.formatText(o + 6, 1, const BackgroundAttribute(null));
    } finally {
      _reemplazando = false;
    }
  }

  void dispose() {
    quill.removeListener(_alCambiar);
    quill.dispose();
  }
}

/// Editor con su barra de formato, en el recuadro del registro.
class EditorNota extends StatefulWidget {
  const EditorNota({super.key, required this.controlador, this.completo = false, this.altoMin = 60, this.altoMax = 350, this.placeholder});
  final NotaControlador controlador;
  final bool completo;
  final double altoMin, altoMax;
  final String? placeholder;

  @override
  State<EditorNota> createState() => _EditorNotaState();
}

class _EditorNotaState extends State<EditorNota> {
  final _foco = FocusNode();
  final _scroll = ScrollController();
  bool _f = false;

  @override
  void initState() {
    super.initState();
    _foco.addListener(() => setState(() => _f = _foco.hasFocus));
  }

  @override
  void dispose() {
    _foco.dispose();
    _scroll.dispose();
    super.dispose();
  }

  QuillController get q => widget.controlador.quill;

  bool _tiene(Attribute a) {
    final st = q.getSelectionStyle().attributes;
    final v = st[a.key];
    return v != null && (a.value == null || v.value == a.value);
  }

  void _alternar(Attribute a) {
    q.formatSelection(_tiene(a) ? Attribute.clone(a, null) : a);
    _foco.requestFocus();
    setState(() {});
  }

  Future<void> _color(bool fondo) async {
    final c = await _elegirColor(context, fondo);
    if (c == null) return;
    q.formatSelection(fondo ? BackgroundAttribute(c.isEmpty ? null : c) : ColorAttribute(c.isEmpty ? null : c));
    _foco.requestFocus();
  }

  Future<void> _link() async {
    final url = await _pedirLink(context);
    if (url == null || url.trim().isEmpty) return;
    var u = url.trim();
    if (!u.startsWith('http://') && !u.startsWith('https://')) u = 'https://$u';
    final sel = q.selection;
    if (sel.isCollapsed) {
      q.replaceText(sel.baseOffset, 0, u, TextSelection.collapsed(offset: sel.baseOffset + u.length));
      q.formatText(sel.baseOffset, u.length, LinkAttribute(u));
    } else {
      q.formatSelection(LinkAttribute(u));
    }
    _foco.requestFocus();
  }

  void _limpiar() {
    for (final Attribute a in <Attribute>[Attribute.bold, Attribute.italic, Attribute.underline, Attribute.strikeThrough, const ColorAttribute(null), const BackgroundAttribute(null), const LinkAttribute(null)]) {
      q.formatSelection(Attribute.clone(a, null));
    }
    _foco.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final color = p.oscuro ? Z.blanco : Z.z900;
    final base = ts(14, c: color, h: 1.5);
    Widget letra(String t, {FontStyle? st, TextDecoration? deco}) =>
        Text(t, style: TextStyle(fontFamily: 'Georgia', fontFamilyFallback: const ['Times New Roman', 'serif'], fontSize: 14, fontWeight: w7, fontStyle: st, decoration: deco, color: p.oscuro ? Z.z300 : Z.z600));
    Widget b(Widget icono, String tip, VoidCallback onTap) => Pulsable(
          onTap: onTap,
          tooltip: tip,
          builder: (c, h) => Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: h ? p.hoverFuerte : Colors.transparent, borderRadius: BorderRadius.circular(8)),
            child: SizedBox(width: 18, height: 18, child: Center(child: icono)),
          ),
        );
    final ic = p.oscuro ? Z.z300 : Z.z600;
    final barra = <Widget>[
      b(letra('N'), 'Negrita', () => _alternar(Attribute.bold)),
      b(letra('C', st: FontStyle.italic), 'Cursiva', () => _alternar(Attribute.italic)),
      if (widget.completo) ...[
        b(letra('S', deco: TextDecoration.underline), 'Subrayado', () => _alternar(Attribute.underline)),
        b(Icono(Ic.menu, size: 16, color: ic), 'Lista', () => _alternar(Attribute.ul)),
        const Divisor(),
        b(Icono(Ic.alinearIzq, size: 16, color: ic), 'Izquierda', () => q.formatSelection(Attribute.leftAlignment)),
        b(Icono(Ic.centrar, size: 16, color: ic), 'Centrar', () => q.formatSelection(Attribute.centerAlignment)),
        const Divisor(),
        b(letra('A'), 'Color de Texto', () => _color(false)),
        b(Icono(Ic.lapiz, size: 16, color: ic), 'Color de Fondo (Resaltador)', () => _color(true)),
        const Divisor(),
        b(Icono(Ic.enlace, size: 16, color: ic), 'Insertar Enlace', _link),
        b(Icono(Ic.cruz, size: 16, color: ic), 'Limpiar Formato', _limpiar),
      ] else ...[
        b(Icono(Ic.enlace, size: 15, color: ic), 'Insertar enlace', _link),
        b(letra('A'), 'Color de texto', () => _color(false)),
      ],
    ];
    final estilos = DefaultStyles(
      paragraph: DefaultTextBlockStyle(base, HorizontalSpacing.zero, VerticalSpacing.zero, VerticalSpacing.zero, null),
      lists: DefaultListBlockStyle(base, HorizontalSpacing.zero, const VerticalSpacing(2, 2), VerticalSpacing.zero, null, null),
      link: base.copyWith(color: p.link, decoration: TextDecoration.underline),
      placeHolder: DefaultTextBlockStyle(base.copyWith(color: p.oscuro ? Z.z500 : Z.z400), HorizontalSpacing.zero, VerticalSpacing.zero, VerticalSpacing.zero, null),
      bold: const TextStyle(fontWeight: FontWeight.w700),
    );
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: p.oscuro ? Z.b(0.05) : Z.blanco,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _f ? Z.z400 : p.borde),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: p.oscuro ? const Color(0x8018181B) : Z.z50, border: Border(bottom: BorderSide(color: p.borde))),
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 2, runSpacing: 2, children: barra),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.altoMin, maxHeight: widget.altoMax),
          child: QuillEditor(
            controller: q,
            focusNode: _foco,
            scrollController: _scroll,
            config: QuillEditorConfig(
              padding: const EdgeInsets.all(16),
              placeholder: widget.placeholder,
              customStyles: estilos,
              minHeight: widget.altoMin,
              maxHeight: widget.altoMax,
              expands: false,
              scrollable: true,
            ),
          ),
        ),
      ]),
    );
  }
}

// ── Colores y links ──────────────────────────────────────────────────────────────

const _paleta = [
  '#000000', '#3f3f46', '#71717a', '#ffffff',
  '#dc2626', '#ea580c', '#d97706', '#ca8a04',
  '#16a34a', '#059669', '#0891b2', '#2563eb',
  '#4f46e5', '#7c3aed', '#c026d3', '#db2777',
];
const _resaltadores = ['#fef08a', '#fde68a', '#bbf7d0', '#a5f3fc', '#bfdbfe', '#ddd6fe', '#fbcfe8', '#fecaca'];

/// Devuelve '#rrggbb', '' (sin color) o null (cancelado).
Future<String?> _elegirColor(BuildContext context, bool fondo) {
  return abrirVentana<String>(
    context,
    cerrarAfuera: true,
    builder: (c) {
      final p = Pal.de(c);
      final colores = fondo ? _resaltadores : _paleta;
      return CajaVentana(
        ancho: 320,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(fondo ? 'Color de fondo (resaltador)' : 'Color de texto', style: ts(16, w: w7, c: p.fuerte)),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final h in colores)
              Pulsable(
                onTap: () => Navigator.of(c).pop(h),
                tooltip: h,
                builder: (_, hv) => AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: Color(0xFF000000 | int.parse(h.substring(1), radix: 16)), shape: BoxShape.circle, border: Border.all(color: hv ? p.fuerte : p.borde, width: hv ? 2.5 : 1)),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          BotonCaja(fondo ? 'Sin resaltado' : 'Color normal', tipo: 'secundario', expandir: true, onTap: () => Navigator.of(c).pop('')),
        ]),
      );
    },
  );
}

/// (insertSmartLink) pide el link.
Future<String?> _pedirLink(BuildContext context) {
  final ctrl = TextEditingController();
  return abrirVentana<String>(
    context,
    builder: (c) {
      final p = Pal.de(c);
      return CajaVentana(
        ancho: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Insertar enlace', style: ts(18, w: w7, c: p.fuerte)),
          const SizedBox(height: 4),
          Text('Ingresá el enlace web (ej: https://drive.google.com/...).', style: ts(14, c: p.suave)),
          const SizedBox(height: 14),
          Campo(controller: ctrl, hint: 'https://', autofocus: true, onSubmitted: (v) => Navigator.of(c).pop(v)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', onTap: () => Navigator.of(c).pop())),
            const SizedBox(width: 12),
            Expanded(child: BotonCaja('Insertar', onTap: () => Navigator.of(c).pop(ctrl.text))),
          ]),
        ]),
      );
    },
  );
}
