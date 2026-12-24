// =====================================================================================
//  EDITOR DE LA DESCRIPCIÓN — el «Word» de cada movimiento (flutter_quill)
// =====================================================================================
//  Barra (igual que el HTML original): Negrita · Cursiva · Subrayado · Tachado | Viñetas ·
//  Numeración | Quitar formato | Link · Link a Google Maps.
//  La descripción entra y sale en HTML (ver datos/descripcion.dart y datos/notas.dart):
//    html  → HTML LIMPIO (limpiarDesc: solo etiquetas permitidas y links http/https)
//    texto → texto plano (htmlATexto), lo que cuenta contra el máximo de 600 caracteres
//  LINKS: elegí el texto (o dejá el cursor sobre una palabra) y tocá el botón de link: si en el
//  portapapeles hay un link se aplica solo; si no, se pide. El pin crea un link a Google Maps que
//  BUSCA el texto elegido (sirve con una dirección). Tocar el link con el cursor encima lo quita.
//  Atajos de escritura: «- » o «* » al empezar un renglón = viñetas; «1. » = numeración.
// =====================================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../datos/descripcion.dart';
import '../datos/notas.dart';
import 'estilo.dart';
import 'iconos.dart';

/// Lo que se edita en una descripción.
class DescControlador {
  DescControlador([String? html]) {
    final ops = notaADelta(parsearNota(html ?? ''));
    quill = QuillController(document: Document.fromJson(ops), selection: const TextSelection.collapsed(offset: 0));
    quill.addListener(_alCambiar);
  }

  late final QuillController quill;
  VoidCallback? alCambiar;
  bool _atajando = false;

  /// La descripción en HTML limpio ('' si está vacía).
  String get html {
    final doc = deltaANota(quill.document.toDelta().toJson());
    if (doc.every((r) => r.vacio)) return '';
    return limpiarDesc(notaAHtml(doc));
  }

  /// Texto plano (htmlToText del HTML).
  String get texto => htmlATexto(html);

  void _alCambiar() {
    if (!_atajando) _atajoLista();
    alCambiar?.call();
  }

  // «- », «* » o «1. » al empezar un renglón → lista (como el atajo del HTML)
  void _atajoLista() {
    final sel = quill.selection;
    if (!sel.isCollapsed) return;
    final txt = quill.document.toPlainText();
    final o = sel.baseOffset;
    if (o < 2 || o > txt.length) return;
    final inicio = txt.lastIndexOf('\n', o - 1) + 1;
    final antes = txt.substring(inicio, o);
    final lista = antes == '- ' || antes == '* ' ? Attribute.ul : (antes == '1. ' ? Attribute.ol : null);
    if (lista == null) return;
    _atajando = true;
    try {
      quill.replaceText(inicio, antes.length, '', TextSelection.collapsed(offset: inicio));
      quill.formatText(inicio, 0, lista);
    } finally {
      _atajando = false;
    }
  }

  void dispose() {
    quill.removeListener(_alCambiar);
    quill.dispose();
  }
}

/// Editor con su barra de formato.
class EditorDesc extends StatefulWidget {
  const EditorDesc({super.key, required this.controlador, this.placeholder, this.alGuardar});
  final DescControlador controlador;
  final String? placeholder;
  /// Ctrl+Enter dentro del editor.
  final VoidCallback? alGuardar;

  @override
  State<EditorDesc> createState() => _EditorDescState();
}

class _EditorDescState extends State<EditorDesc> with WidgetsBindingObserver {
  final _foco = FocusNode();
  final _scroll = ScrollController();
  bool _f = false;

  @override
  void initState() {
    super.initState();
    _foco.addListener(() {
      setState(() => _f = _foco.hasFocus);
      if (_foco.hasFocus) _mostrarEntero(conEspera: true);
    });
    q.addListener(_refrescar);
    WidgetsBinding.instance.addObserver(this);
  }

  // CELULAR (dic 2026, Javier: «cuando aprieto la descripción se despliega el tecladito, pero no me
  // permite ver la ventana completa del texto»): al tocarla y cada vez que el teclado aparece o
  // cambia de alto, la ventana desplaza su contenido hasta que el editor ENTERO (barra + texto)
  // quede a la vista arriba del teclado. (La ventana ya se acomoda arriba del teclado: abrirVentana.)
  @override
  void didChangeMetrics() {
    if (_foco.hasFocus) _mostrarEntero();
  }

  void _mostrarEntero({bool conEspera = false}) {
    Future<void>.delayed(Duration(milliseconds: conEspera ? 320 : 60), () {
      if (!mounted || !_foco.hasFocus) return;
      Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
    });
  }

  void _refrescar() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    q.removeListener(_refrescar);
    _foco.dispose();
    _scroll.dispose();
    super.dispose();
  }

  QuillController get q => widget.controlador.quill;

  bool _tiene(Attribute a) {
    final v = q.getSelectionStyle().attributes[a.key];
    return v != null && (a.value == null || v.value == a.value);
  }

  void _alternar(Attribute a) {
    q.formatSelection(_tiene(a) ? Attribute.clone(a, null) : a);
    _foco.requestFocus();
  }

  /// Si no hay texto elegido, elige la palabra donde está el cursor.
  bool _elegirPalabra() {
    final sel = q.selection;
    if (!sel.isCollapsed) return true;
    final txt = q.document.toPlainText();
    var a = sel.baseOffset, b = sel.baseOffset;
    bool letra(int i) => i >= 0 && i < txt.length && !RegExp(r'\s').hasMatch(txt[i]);
    while (letra(a - 1)) {
      a--;
    }
    while (letra(b)) {
      b++;
    }
    if (b <= a) return false;
    q.updateSelection(TextSelection(baseOffset: a, extentOffset: b), ChangeSource.local);
    return true;
  }

  Future<void> _link() async {
    if (_tiene(const LinkAttribute(null))) {
      // sobre un link: se quita (el link entero)
      final st = q.getSelectionStyle().attributes[Attribute.link.key];
      final txt = q.document.toPlainText();
      var a = q.selection.baseOffset, b = q.selection.extentOffset;
      final style = q.document.collectStyle;
      while (a > 0 && style(a - 1, 1).attributes[Attribute.link.key]?.value == st?.value) {
        a--;
      }
      while (b < txt.length && style(b, 1).attributes[Attribute.link.key]?.value == st?.value) {
        b++;
      }
      q.formatText(a, b - a, const LinkAttribute(null));
      if (mounted) aviso(context, 'Link quitado');
      return;
    }
    if (!_elegirPalabra()) {
      aviso(context, 'Elegí el texto que querés convertir en link (o dejá el cursor sobre una palabra)', 'warn');
      return;
    }
    final sel = q.selection;
    String? url;
    try {
      final c = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
      if (RegExp(r'^(https?://|www\.)\S+$', caseSensitive: false).hasMatch(c)) url = safeUrl(c, loose: true);
    } catch (_) {}
    if (url == null) {
      if (!mounted) return;
      final escrito = await _pedirLink(context);
      if (escrito == null) return;
      url = safeUrl(escrito, loose: true);
      if (url == null) {
        if (mounted) aviso(context, 'Ese link no es válido: tiene que ser una web (http o https)', 'error');
        return;
      }
    }
    q.formatText(sel.start, sel.end - sel.start, LinkAttribute(url));
    _foco.requestFocus();
    if (mounted) aviso(context, 'Link aplicado');
  }

  void _mapa() {
    if (!_elegirPalabra()) {
      aviso(context, 'Elegí el texto que querés buscar en Google Maps (o dejá el cursor sobre una palabra)', 'warn');
      return;
    }
    final sel = q.selection;
    final texto = q.document.toPlainText().substring(sel.start, sel.end).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (texto.isEmpty) return;
    final t = texto.length > 200 ? texto.substring(0, 200) : texto;
    q.formatText(sel.start, sel.end - sel.start, LinkAttribute(linkMaps(t)));
    aviso(context, 'Link a Google Maps creado: busca «$t»');
  }

  void _limpiar() {
    final sel = q.selection;
    for (final Attribute a in <Attribute>[Attribute.bold, Attribute.italic, Attribute.underline, Attribute.strikeThrough, const LinkAttribute(null)]) {
      q.formatText(sel.start, sel.end - sel.start, Attribute.clone(a, null));
    }
    if (_tiene(Attribute.ul)) q.formatSelection(Attribute.clone(Attribute.ul, null));
    if (_tiene(Attribute.ol)) q.formatSelection(Attribute.clone(Attribute.ol, null));
    _foco.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final color = p.oscuro ? Z.blanco : Z.z900;
    final base = ts(16, w: w5, c: color, h: 1.5);
    final ic = p.oscuro ? Z.z300 : Z.z600;
    Widget b(Widget icono, String tip, VoidCallback onTap, {bool on = false}) => Pulsable(
          onTap: onTap,
          tooltip: tip,
          builder: (c, h) => Container(
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 7),
            decoration: BoxDecoration(color: (h || on) ? p.hover : Colors.transparent, borderRadius: BorderRadius.circular(9), border: on ? Border.all(color: p.borde) : null),
            child: Center(widthFactor: 1, child: icono),
          ),
        );
    Widget letra(String t, {FontStyle? st, TextDecoration? deco, String? familia}) =>
        Text(t, style: TextStyle(fontFamily: familia ?? fuente, fontSize: 14, fontWeight: w8, fontStyle: st, decoration: deco, color: ic));
    Widget sep() => Container(width: 1, height: 18, margin: const EdgeInsets.symmetric(horizontal: 5), color: p.borde);
    final barra = <Widget>[
      b(letra('B'), 'Negrita (Ctrl+B)', () => _alternar(Attribute.bold), on: _tiene(Attribute.bold)),
      b(letra('I', st: FontStyle.italic), 'Cursiva (Ctrl+I)', () => _alternar(Attribute.italic), on: _tiene(Attribute.italic)),
      b(letra('U', deco: TextDecoration.underline), 'Subrayado (Ctrl+U)', () => _alternar(Attribute.underline), on: _tiene(Attribute.underline)),
      b(letra('S', deco: TextDecoration.lineThrough), 'Tachado', () => _alternar(Attribute.strikeThrough), on: _tiene(Attribute.strikeThrough)),
      sep(),
      b(Icono(IcG.lista, size: 17, color: ic), 'Lista con viñetas (escribí "- " y espacio)', () => _alternar(Attribute.ul), on: _tiene(Attribute.ul)),
      b(Icono(IcG.numerada, size: 17, color: ic), 'Lista numerada (escribí "1. " y espacio)', () => _alternar(Attribute.ol), on: _tiene(Attribute.ol)),
      sep(),
      b(Icono(IcG.sinFormato, size: 17, color: ic), 'Quitar formato y links', _limpiar),
      sep(),
      b(Icono(IcG.link, size: 17, color: ic), 'Link: elegí el texto, copiá el link y tocá acá (sobre un link, lo quita)', _link, on: _tiene(const LinkAttribute(null))),
      b(Icono(IcG.pin, size: 17, color: ic), 'Link a Google Maps: busca en Maps el texto elegido (ej: la dirección del local)', _mapa),
    ];
    final estilos = DefaultStyles(
      paragraph: DefaultTextBlockStyle(base, HorizontalSpacing.zero, VerticalSpacing.zero, VerticalSpacing.zero, null),
      lists: DefaultListBlockStyle(base, HorizontalSpacing.zero, const VerticalSpacing(2, 2), VerticalSpacing.zero, null, null),
      link: base.copyWith(color: p.link, decoration: TextDecoration.underline),
      placeHolder: DefaultTextBlockStyle(base.copyWith(color: p.suave), HorizontalSpacing.zero, VerticalSpacing.zero, VerticalSpacing.zero, null),
      bold: const TextStyle(fontWeight: FontWeight.w800),
    );
    // con el teclado del celular abierto, el texto ocupa lo que entra arriba de él (si no, el
    // editor solo —300 de alto— ya no se veía entero)
    final teclado = MediaQuery.viewInsetsOf(context).bottom;
    final double altoMax = teclado > 0 ? ((MediaQuery.sizeOf(context).height - teclado) * 0.38).clamp(96.0, 300.0).toDouble() : 300.0;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () => widget.alGuardar?.call(),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): _link,
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: _f ? p.tarjeta : p.campo,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _f ? Z.z400 : p.borde),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.borde))),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 2, runSpacing: 2, children: barra),
          ),
          QuillEditor(
            controller: q,
            focusNode: _foco,
            scrollController: _scroll,
            config: QuillEditorConfig(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              placeholder: widget.placeholder,
              customStyles: estilos,
              minHeight: altoMax < 130 ? altoMax : 130.0,
              maxHeight: altoMax,
              expands: false,
              scrollable: true,
            ),
          ),
        ]),
      ),
    );
  }
}

/// Pide el link (cuando en el portapapeles no hay uno).
Future<String?> _pedirLink(BuildContext context) {
  final ctrl = TextEditingController();
  return abrirVentana<String>(
    context,
    builder: (c) {
      final p = Pal.de(c);
      return CajaVentana(
        ancho: 440,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Agregar link', style: ts(18, w: w8, c: p.fuerte)),
          const SizedBox(height: 4),
          Text('Pegá el link (https://...). Tip: si lo copiás antes de tocar el botón, se aplica solo.', style: ts(14, c: p.suave, h: 1.4)),
          const SizedBox(height: 14),
          Campo(controller: ctrl, hint: 'https://', autofocus: true, teclado: TextInputType.url, onSubmitted: (v) => Navigator.of(c).pop(v)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', onTap: () => Navigator.of(c).pop())),
            const SizedBox(width: 12),
            Expanded(child: BotonCaja('Aplicar', onTap: () => Navigator.of(c).pop(ctrl.text))),
          ]),
        ]),
      );
    },
  );
}
