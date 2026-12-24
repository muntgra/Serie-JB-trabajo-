// =====================================================================================
//  ESTILO — los colores, tamaños y piezas de interfaz (las mismas del Registro de Trabajo)
// =====================================================================================
//  El registro viejo estaba hecho con Tailwind (paleta "zinc" + acentos esmeralda, ámbar, rojo,
//  azul y violeta, tipografía Inter, esquinas muy redondeadas). Acá están esos mismos valores,
//  para claro y oscuro, y las piezas que se repiten en toda la app:
//    · Pal.de(context)     colores del tema actual (con los ajustes de contraste del original)
//    · Pulsable            cualquier cosa que se toca, con su color al pasar el mouse
//    · Campo / Etiqueta    los campos de formulario (.form-input / .form-label)
//    · Desplegable         los <select> del registro
//    · BotonCaja           botones con fondo (negro/blanco, gris, rojo, verde, violeta)
//    · abrirVentana        las ventanitas centradas (fondo oscurecido y desenfocado)
//    · dialogo / confirmar / elegir   los avisos (showDialog / showChoice del original)
//    · aviso               los cartelitos de abajo (showToast)
// =====================================================================================

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'iconos.dart';
import '../../serie/movimiento.dart';

const fuente = 'Inter';

/// Paleta zinc de Tailwind y acentos.
class Z {
  static const z50 = Color(0xFFFAFAFA), z100 = Color(0xFFF4F4F5), z200 = Color(0xFFE4E4E7), z300 = Color(0xFFD4D4D8), z400 = Color(0xFFA1A1AA);
  static const z500 = Color(0xFF71717A), z600 = Color(0xFF52525B), z700 = Color(0xFF3F3F46), z800 = Color(0xFF27272A), z900 = Color(0xFF18181B), z950 = Color(0xFF09090B);
  static const blanco = Color(0xFFFFFFFF), negro = Color(0xFF000000);
  static Color b(double a) => Color.fromRGBO(255, 255, 255, a); // white/xx
  static Color n(double a) => Color.fromRGBO(0, 0, 0, a); // black/xx
}

/// Colores del tema actual.
class Pal {
  const Pal(this.oscuro);
  final bool oscuro;
  static Pal de(BuildContext c) => Pal(Theme.of(c).brightness == Brightness.dark);

  Color get fondo => oscuro ? Z.z950 : const Color(0xFFF5F5F7);
  Color get texto => oscuro ? const Color(0xFFEDEDED) : const Color(0xFF171717);
  Color get fuerte => oscuro ? Z.blanco : Z.z900; // text-zinc-900 / white
  Color get medio => oscuro ? Z.z300 : Z.z700; // text-zinc-700 / zinc-300
  Color get suave => oscuro ? Z.z400 : Z.z500; // text-zinc-500 / zinc-400
  Color get tenue => oscuro ? Z.z400 : Z.z500; // text-zinc-400 (en claro se oscurece a zinc-500)
  Color get borde => oscuro ? Z.b(0.10) : Z.z200; // border-zinc-200 / white/10
  Color get bordeSuave => oscuro ? Z.b(0.05) : Z.z200; // border-zinc-200 / white/5
  Color get bordeLinea => oscuro ? Z.b(0.05) : Z.z100; // border-zinc-100 / white/5
  Color get panel => oscuro ? const Color(0xFF151517) : Z.blanco; // filtros y estadísticas
  Color get tarjeta => oscuro ? Z.z900 : Z.blanco; // job-card, ventanas
  Color get tarjetaHover => oscuro ? const Color(0xFF1F1F22) : Z.z50;
  Color get chip => oscuro ? Z.b(0.05) : Z.z100; // bg-zinc-100 / white/5
  Color get hover => oscuro ? Z.b(0.10) : Z.z100; // hover:bg-zinc-100 / white/10
  Color get hoverFuerte => oscuro ? Z.b(0.10) : Z.z200; // hover:bg-zinc-200 / white/10
  Color get cabeceraVentana => oscuro ? Z.b(0.05) : Z.z50;
  Color get campo => oscuro ? Z.b(0.05) : Z.z100; // .form-input
  Color get campoFoco => oscuro ? Z.b(0.08) : Z.blanco;
  Color get campoBorde => oscuro ? Z.b(0.10) : Z.n(0.10);
  Color get principal => oscuro ? Z.blanco : Z.z900; // botón negro / blanco
  Color get sobrePrincipal => oscuro ? Z.negro : Z.blanco;
  Color get principalHover => oscuro ? Z.z200 : Z.z700;
  Color get secundario => oscuro ? Z.b(0.10) : Z.z100; // bg-zinc-100 / white/10
  Color get secundarioHover => oscuro ? Z.b(0.15) : Z.z200;
  Color get cajaMenu => oscuro ? Z.z800 : Z.blanco; // botones del panel de gestión
  Color get cajaMenuHover => oscuro ? Z.z700 : Z.z50;
  Color get cajaMenuBorde => oscuro ? Z.z700 : Z.z200;
  Color get vidrio => conDesenfoque ? (oscuro ? const Color(0xD918181B) : const Color(0xE6FFFFFF)) : (oscuro ? const Color(0xFF18181B) : const Color(0xFFFFFFFF)); // glass-panel (celular: opaco, sin que se trasluzca lo de atrás)
  Color get cabeceraPanel => oscuro ? const Color(0x8018181B) : const Color(0x80FFFFFF);
  // acentos (con los ajustes de contraste del modo claro del original)
  Color get verde => oscuro ? const Color(0xFF34D399) : const Color(0xFF047857); // emerald-400 / 600→700
  Color get rojo => oscuro ? const Color(0xFFEF4444) : const Color(0xFFDC2626); // red-500
  Color get rojo400 => oscuro ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  Color get ambar => oscuro ? const Color(0xFFF59E0B) : const Color(0xFFB45309); // amber-500
  Color get ambarTexto => oscuro ? const Color(0xFFFBBF24) : const Color(0xFFB45309); // amber-400 / 600
  Color get azul => oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB); // blue-400 / 500→600
  Color get azul500 => const Color(0xFF3B82F6);
  Color get violeta => oscuro ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED); // violet-400 / 600
  Color get purpura => oscuro ? const Color(0xFFC084FC) : const Color(0xFF9333EA); // purple-400 / 600
  Color get link => oscuro ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
}

TextStyle ts(double size, {FontWeight w = FontWeight.w400, Color? c, double? h, double? ls, FontStyle? st, TextDecoration? deco}) =>
    TextStyle(fontFamily: fuente, fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls, fontStyle: st, decoration: deco, decorationColor: c);

const w5 = FontWeight.w500, w6 = FontWeight.w600, w7 = FontWeight.w700, w8 = FontWeight.w800, w9 = FontWeight.w900;

/// Algo que se toca, con estado de "mouse encima".
class Pulsable extends StatefulWidget {
  const Pulsable({super.key, required this.builder, this.onTap, this.onSecondaryTap, this.tooltip, this.cursor = SystemMouseCursors.click, this.enabled = true});
  final Widget Function(BuildContext context, bool hover) builder;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final String? tooltip;
  final MouseCursor cursor;
  final bool enabled;

  @override
  State<Pulsable> createState() => _PulsableState();
}

class _PulsableState extends State<Pulsable> {
  bool _hover = false, _foco = false;
  @override
  Widget build(BuildContext context) {
    final activo = widget.enabled && widget.onTap != null;
    Widget w = MouseRegion(
      cursor: activo ? widget.cursor : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        onSecondaryTap: widget.onSecondaryTap,
        // (con el teclado, Tab hasta el botón se ve igual que con el mouse encima)
        child: widget.builder(context, (_hover || _foco) && widget.enabled),
      ),
    );
    // ACCESIBILIDAD: se puede llegar con Tab y apretar con Enter o Espacio, y el lector de
    // pantalla lo anuncia como botón (con su descripción, si tiene).
    w = FocusableActionDetector(
      enabled: activo,
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
      onShowFocusHighlight: (v) {
        if (mounted && v != _foco) setState(() => _foco = v);
      },
      child: Semantics(button: true, enabled: activo, label: widget.tooltip, child: w),
    );
    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) w = Tooltip(message: widget.tooltip!, waitDuration: const Duration(milliseconds: 500), excludeFromSemantics: true, child: w);
    return w;
  }
}

/// Caja que cambia de color al pasar el mouse (lo más común: botones).
class CajaPulsable extends StatelessWidget {
  const CajaPulsable({super.key, required this.child, this.onTap, this.color, this.hoverColor, this.radius = 12, this.padding, this.border, this.hoverBorder, this.tooltip, this.shadow, this.enabled = true});
  final Widget child;
  final VoidCallback? onTap;
  final Color? color, hoverColor;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final Color? border, hoverBorder;
  final String? tooltip;
  final List<BoxShadow>? shadow;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Pulsable(
        onTap: onTap,
        tooltip: tooltip,
        enabled: enabled,
        builder: (c, h) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: padding,
          decoration: BoxDecoration(
            color: h ? (hoverColor ?? color) : color,
            borderRadius: BorderRadius.circular(radius),
            border: border == null ? null : Border.all(color: h ? (hoverBorder ?? border!) : border!),
            boxShadow: shadow,
          ),
          child: child,
        ),
      );
}

/// Sombras de Tailwind.
const sombraSm = [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))];
const sombraMd = [BoxShadow(color: Color(0x1A000000), blurRadius: 6, offset: Offset(0, 4), spreadRadius: -1), BoxShadow(color: Color(0x1A000000), blurRadius: 4, offset: Offset(0, 2), spreadRadius: -2)];
const sombraLg = [BoxShadow(color: Color(0x1A000000), blurRadius: 15, offset: Offset(0, 10), spreadRadius: -3), BoxShadow(color: Color(0x1A000000), blurRadius: 6, offset: Offset(0, 4), spreadRadius: -4)];
const sombra2xl = [BoxShadow(color: Color(0x40000000), blurRadius: 50, offset: Offset(0, 25), spreadRadius: -12)];

/// EFECTO VIDRIO (desenfoque de lo que queda detrás): APAGADO en todos lados desde la 1.0.12. Es lo
/// que más le cuesta a la placa de video (se recalcula en cada cuadro, sobre la ventana entera), y
/// en la PC de Javier la app abierta parecía trabar a Brave: los paneles y el encabezado usan el
/// mismo color, apenas más opaco, sin desenfoque (se ven igual y no cargan la placa de video).
final bool conDesenfoque = false;

/// Desenfoca lo de atrás en la PC; en el celular devuelve [child] tal cual.
Widget vidrio({required double sigma, required Widget child}) =>
    conDesenfoque ? BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma), child: child) : child;

/// Botón con fondo. [tipo]: 'principal' (negro/blanco), 'secundario' (gris), 'rojo', 'verde', 'violeta', 'peligro' (rojo suave).
class BotonCaja extends StatelessWidget {
  const BotonCaja(this.texto, {super.key, this.onTap, this.tipo = 'principal', this.icono, this.expandir = false, this.grande = false, this.enabled = true, this.tooltip, this.padding, this.tamTexto});
  final String texto;
  final VoidCallback? onTap;
  final String tipo;
  final List<String>? icono;
  final bool expandir, grande, enabled;
  final String? tooltip;
  final EdgeInsetsGeometry? padding;
  final double? tamTexto;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    late Color bg, hv, fg;
    switch (tipo) {
      case 'secundario':
        bg = p.secundario;
        hv = p.secundarioHover;
        fg = p.oscuro ? Z.blanco : Z.z700;
      case 'rojo':
        bg = const Color(0xFFDC2626);
        hv = const Color(0xFFB91C1C);
        fg = Z.blanco;
      case 'verde':
        bg = const Color(0xFF047857);
        hv = const Color(0xFF065F46);
        fg = Z.blanco;
      case 'azul':
        bg = const Color(0xFF3B82F6);
        hv = const Color(0xFF2563EB);
        fg = Z.blanco;
      case 'violeta':
        bg = const Color(0xFF7C3AED);
        hv = const Color(0xFF6D28D9);
        fg = Z.blanco;
      default:
        bg = p.principal;
        hv = p.principalHover;
        fg = p.sobrePrincipal;
    }
    final contenido = Row(
      mainAxisSize: expandir ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icono != null) ...[Icono(icono!, size: 18, color: fg), const SizedBox(width: 8)],
        Flexible(child: Text(texto, overflow: TextOverflow.ellipsis, style: ts(tamTexto ?? (grande ? 16 : 14), w: w7, c: fg))),
      ],
    );
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: CajaPulsable(
        onTap: enabled ? onTap : null,
        enabled: enabled,
        tooltip: tooltip,
        color: bg,
        hoverColor: hv,
        radius: grande ? 16 : 12,
        shadow: tipo == 'secundario' ? null : sombraMd,
        padding: padding ?? EdgeInsets.symmetric(horizontal: 16, vertical: grande ? 14 : 10),
        child: contenido,
      ),
    );
  }
}

/// Botón de ícono redondeado (cerrar, editar, borrar...).
class BotonIcono extends StatelessWidget {
  const BotonIcono(this.icono, {super.key, this.onTap, this.size = 20, this.color, this.hoverColor, this.fondoHover, this.padding = 8, this.radius = 12, this.tooltip, this.fondo});
  final List<String> icono;
  final VoidCallback? onTap;
  final double size;
  final Color? color, hoverColor, fondoHover, fondo;
  final double padding, radius;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Pulsable(
      onTap: onTap,
      tooltip: tooltip,
      builder: (c, h) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(color: h ? (fondoHover ?? p.hoverFuerte) : (fondo ?? Colors.transparent), borderRadius: BorderRadius.circular(radius)),
        child: Icono(icono, size: size, color: h ? (hoverColor ?? color ?? p.fuerte) : (color ?? p.suave)),
      ),
    );
  }
}

/// .form-label
class Etiqueta extends StatelessWidget {
  const Etiqueta(this.texto, {super.key, this.size = 12.8});
  final String texto;
  final double size;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6.4),
        child: Text(texto.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(size, w: w6, c: Pal.de(context).oscuro ? Z.z400 : Z.z600, ls: size * 0.05)),
      );
}

/// Título chico de sección (text-xs font-bold uppercase tracking-wider zinc-500).
class TituloSeccion extends StatelessWidget {
  const TituloSeccion(this.texto, {super.key, this.extra});
  final String texto;
  final Widget? extra;
  @override
  Widget build(BuildContext context) => Row(children: [
        Text(texto.toUpperCase(), style: ts(12, w: w7, c: Pal.de(context).suave, ls: 0.6)),
        if (extra != null) ...[const SizedBox(width: 8), extra!],
      ]);
}

/// .form-input — campo de texto del registro.
class Campo extends StatefulWidget {
  const Campo({
    super.key,
    this.controller,
    this.hint,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.estilo,
    this.prefijo,
    this.sufijo,
    this.lineas = 1,
    this.maxLineas,
    this.alineacion = TextAlign.start,
    this.soloLectura = false,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
    this.teclado,
    this.formatos,
    this.autofocus = false,
    this.monoespaciada = false,
    this.colorTexto,
    this.cursiva = false,
    this.radio = 12,
  });
  final TextEditingController? controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final TextStyle? estilo;
  final Widget? prefijo, sufijo;
  final int lineas;
  final int? maxLineas;
  final TextAlign alineacion;
  final bool soloLectura, autofocus, monoespaciada, cursiva;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final TextInputType? teclado;
  final List<TextInputFormatter>? formatos;
  final Color? colorTexto;
  final double radio;

  @override
  State<Campo> createState() => _CampoState();
}

class _CampoState extends State<Campo> {
  late final FocusNode _foco = widget.focusNode ?? FocusNode();
  bool _f = false;

  @override
  void initState() {
    super.initState();
    _foco.addListener(_cambio);
  }

  void _cambio() {
    if (mounted) setState(() => _f = _foco.hasFocus);
  }

  @override
  void dispose() {
    _foco.removeListener(_cambio);
    if (widget.focusNode == null) _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final base = widget.estilo ?? ts(15.2, c: widget.colorTexto ?? (p.oscuro ? Z.blanco : const Color(0xFF171717)), st: widget.cursiva ? FontStyle.italic : null);
    final estilo = widget.monoespaciada ? base.copyWith(fontFamily: 'Consolas', fontFamilyFallback: const ['Courier New', 'monospace']) : base;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: _f ? p.campoFoco : p.campo,
        borderRadius: BorderRadius.circular(widget.radio),
        border: Border.all(color: _f ? Z.z400 : p.campoBorde),
      ),
      child: Row(children: [
        if (widget.prefijo != null) widget.prefijo!,
        Expanded(
          child: TextField(
            controller: widget.controller,
            focusNode: _foco,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            readOnly: widget.soloLectura,
            onTap: widget.onTap,
            autofocus: widget.autofocus,
            minLines: widget.lineas,
            maxLines: widget.maxLineas ?? widget.lineas,
            textAlign: widget.alineacion,
            keyboardType: widget.teclado,
            // (tope de largo en TODOS los campos: pegar sin querer un texto gigante no traba la app ni
            // el PDF; es el mismo tope que se aplica al abrir un .json)
            inputFormatters: [LengthLimitingTextInputFormatter(20000), ...?widget.formatos],
            style: estilo,
            cursorColor: p.fuerte,
            cursorWidth: 1.5,
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: widget.hint,
              // (un solo renglón: si no, un texto de ayuda largo agranda el campo aunque ya tenga texto)
              hintMaxLines: 1,
              hintStyle: estilo.copyWith(color: p.oscuro ? Z.z400 : Z.z500, fontWeight: FontWeight.w400, fontStyle: FontStyle.normal),
              contentPadding: widget.padding,
            ),
          ),
        ),
        if (widget.sufijo != null) widget.sufijo!,
      ]),
    );
  }
}

/// Un <select> del registro: muestra el valor y abre la lista al tocarlo.
class Desplegable<T> extends StatelessWidget {
  const Desplegable({super.key, required this.valor, required this.opciones, required this.onChanged, this.estiloTexto, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 11), this.fondo, this.borde, this.radio = 12, this.flecha = true, this.alineacion = Alignment.centerLeft, this.colorTexto, this.titulo, this.colores});
  /// Con título: en el celular las opciones salen en una hoja desde abajo (con ese título).
  final String? titulo;
  /// Puntito de color de cada opción (entornos).
  final Map<T, Color>? colores;
  final T valor;
  final List<(T, String)> opciones;
  final ValueChanged<T> onChanged;
  final TextStyle? estiloTexto;
  final EdgeInsets padding;
  final Color? fondo, borde, colorTexto;
  final double radio;
  final bool flecha;
  final Alignment alineacion;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final txt = opciones.firstWhere((o) => o.$1 == valor, orElse: () => (valor, '$valor')).$2;
    final estilo = estiloTexto ?? ts(15.2, w: w5, c: colorTexto ?? (p.oscuro ? Z.blanco : const Color(0xFF171717)));
    return Pulsable(
      onTap: () async {
        // Celular: hoja que sube desde abajo, con opciones grandes (cómodas para el dedo). Solo en
        // los desplegables que lo piden con [titulo] (los del formulario de jornada).
        if (titulo != null && MediaQuery.sizeOf(context).width < 768) {
          final sel = await _hojaOpciones<T>(context, titulo: titulo, valor: valor, opciones: opciones, colores: colores);
          if (sel != null) onChanged(sel.$1);
          return;
        }
        final box = context.findRenderObject() as RenderBox;
        final o = box.localToGlobal(Offset.zero);
        final pantalla = (Overlay.of(context).context.findRenderObject() as RenderBox).size;
        final sel = await showMenu<T>(
          context: context,
          position: RelativeRect.fromRect(Rect.fromLTWH(o.dx, o.dy + box.size.height + 4, box.size.width, 0), Offset.zero & pantalla),
          constraints: BoxConstraints(minWidth: box.size.width, maxWidth: box.size.width < 200 ? 260 : box.size.width, maxHeight: 420),
          color: p.oscuro ? Z.z900 : Z.blanco,
          surfaceTintColor: Colors.transparent,
          elevation: 12,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.borde)),
          items: [
            for (final op in opciones)
              PopupMenuItem<T>(
                value: op.$1,
                height: 38,
                child: Row(children: [
                  if (colores?[op.$1] != null) ...[Container(width: 10, height: 10, decoration: BoxDecoration(color: colores![op.$1], shape: BoxShape.circle)), const SizedBox(width: 10)],
                  Expanded(child: Text(op.$2, overflow: TextOverflow.ellipsis, style: ts(14, w: op.$1 == valor ? w7 : w5, c: p.fuerte))),
                ]),
              ),
          ],
        );
        if (sel != null) onChanged(sel);
      },
      builder: (c, h) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: padding,
        decoration: BoxDecoration(color: fondo ?? p.campo, borderRadius: BorderRadius.circular(radio), border: borde == Colors.transparent ? null : Border.all(color: borde ?? p.campoBorde)),
        child: Row(children: [
          if (colores?[valor] != null) ...[Container(width: 10, height: 10, decoration: BoxDecoration(color: colores![valor], shape: BoxShape.circle)), const SizedBox(width: 10)],
          Expanded(child: Align(alignment: alineacion, child: Text(txt, maxLines: 1, overflow: TextOverflow.ellipsis, style: estilo))),
          if (flecha) Icono(Ic.abajo, size: 16, color: p.oscuro ? Z.z300 : Z.z700),
        ]),
      ),
    );
  }
}

/// Hoja de opciones del celular (la usa Desplegable). Devuelve (valor,) o null si se cerró.
Future<(T,)?> _hojaOpciones<T>(BuildContext context, {String? titulo, required T valor, required List<(T, String)> opciones, Map<T, Color>? colores}) {
  final p = Pal.de(context);
  return showModalBottomSheet<(T,)>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: p.tarjeta,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (c) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 10),
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: p.oscuro ? Z.z700 : Z.z300, borderRadius: BorderRadius.circular(4)))),
        if (titulo != null) Padding(padding: const EdgeInsets.fromLTRB(24, 16, 24, 4), child: Text(titulo.toUpperCase(), style: ts(12, w: w7, c: p.suave, ls: 0.6))),
        Flexible(
          child: ListView(shrinkWrap: true, padding: EdgeInsets.fromLTRB(12, 8, 12, 12 + MediaQuery.paddingOf(c).bottom), children: [
            for (final op in opciones)
              CajaPulsable(
                onTap: () => Navigator.of(c).pop((op.$1,)),
                color: op.$1 == valor ? p.hover : Colors.transparent,
                hoverColor: p.hover,
                radius: 14,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                child: Row(children: [
                  if (colores?[op.$1] != null) ...[Container(width: 12, height: 12, decoration: BoxDecoration(color: colores![op.$1], shape: BoxShape.circle)), const SizedBox(width: 14)],
                  Expanded(child: Text(op.$2, style: ts(16, w: op.$1 == valor ? w7 : w5, c: p.fuerte))),
                  if (op.$1 == valor) Icon(Icons.check_rounded, size: 20, color: p.azul),
                ]),
              ),
          ]),
        ),
      ]),
    ),
  );
}


/// Casilla de verificación (accent-color del original).
class Casilla extends StatelessWidget {
  const Casilla({super.key, required this.valor, required this.onChanged, this.color, this.size = 20});
  final bool valor;
  final ValueChanged<bool> onChanged;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final c = color ?? (p.oscuro ? Z.z300 : Z.z700);
    return Pulsable(
      onTap: () => onChanged(!valor),
      builder: (_, h) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: valor ? c : (p.oscuro ? Z.z800 : Z.blanco),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: valor ? c : (p.oscuro ? Z.z500 : Z.z400), width: 1.5),
        ),
        child: valor ? Center(child: Icon(Icons.check_rounded, size: size * 0.8, color: _sobre(c))) : null,
      ),
    );
  }
}

Color _sobre(Color c) => c.computeLuminance() > 0.5 ? Z.negro : Z.blanco;

/// Píldora de texto (badges de la agenda).
class Pildora extends StatelessWidget {
  const Pildora(this.texto, {super.key, this.color, this.fondo, this.borde, this.size = 12, this.peso = w7, this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6), this.radio = 12, this.sombra = true, this.mayus = false, this.chica = false});
  /// Celular: letra de 10 y menos relleno (text-[10px] px-2 del original).
  final bool chica;
  final String texto;
  final Color? color, fondo, borde;
  final double size;
  final FontWeight peso;
  final EdgeInsets padding;
  final double radio;
  final bool sombra, mayus;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final t = chica ? 10.0 : size;
    return Container(
      padding: chica ? const EdgeInsets.symmetric(horizontal: 8, vertical: 6) : padding,
      decoration: BoxDecoration(color: fondo ?? (p.oscuro ? Z.z900 : Z.blanco), borderRadius: BorderRadius.circular(radio), border: Border.all(color: borde ?? p.bordeSuave), boxShadow: sombra ? sombraSm : null),
      child: Text(mayus ? texto.toUpperCase() : texto, style: ts(t, w: peso, c: color ?? (p.oscuro ? Z.z400 : Z.z600), ls: mayus ? t * 0.05 : null)),
    );
  }
}

// ── Ventanas ──────────────────────────────────────────────────────────────────────

/// Abre una ventanita centrada como las del registro (fondo negro al 60 % y desenfocado; aparece con un pequeño zoom).
Future<T?> abrirVentana<T>(BuildContext context, {required WidgetBuilder builder, bool cerrarAfuera = false, Color? barrera, double desenfoque = 4, Alignment alineacion = Alignment.center, EdgeInsets margen = const EdgeInsets.all(16)}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: cerrarAfuera,
    barrierLabel: 'cerrar',
    barrierColor: Colors.transparent,
    // (dic 2026: más pausada al abrir y ágil al cerrar —lib/serie/movimiento.dart—)
    transitionDuration: ritmo(context, Ritmo.ventana),
    pageBuilder: (ctx, a, b) => const SizedBox.shrink(),
    transitionBuilder: (ctx, a, b, _) {
      final t = (a.status == AnimationStatus.reverse ? Ritmo.sale.flipped : Ritmo.entra).transform(a.value);
      return Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: cerrarAfuera ? () => Navigator.of(ctx).maybePop() : null,
            child: vidrio(
              sigma: desenfoque * t,
              child: Container(color: (barrera ?? Z.n(0.6)).withValues(alpha: (barrera ?? Z.n(0.6)).a * t)),
            ),
          ),
        ),
        // (celular: con el teclado abierto, la ventana se acomoda ARRIBA de él —se achica y su
        //  contenido se desplaza— en vez de quedar tapada; dic 2026)
        Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: SafeArea(
          child: Padding(
            padding: margen,
            child: Align(
              alignment: alineacion,
              child: Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: Transform.scale(scale: 0.94 + 0.06 * t, child: Builder(builder: builder)))),
            ),
          ),
        ),
        ),
      ]);
    },
  );
}

/// Marco de ventana con cabecera (título + ícono + X), cuerpo con scroll y pie opcional.
class MarcoVentana extends StatelessWidget {
  const MarcoVentana({super.key, required this.titulo, this.icono, this.colorIcono, required this.cuerpo, this.pie, this.ancho = 512, this.onCerrar, this.altoMax = 0.9, this.paddingCuerpo = const EdgeInsets.all(24), this.scroll = true});
  final String titulo;
  final List<String>? icono;
  final Color? colorIcono;
  final Widget cuerpo;
  final Widget? pie;
  final double ancho, altoMax;
  final VoidCallback? onCerrar;
  final EdgeInsets paddingCuerpo;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final alto = MediaQuery.sizeOf(context).height * altoMax;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: ancho, maxHeight: alto),
      child: FondoVentana(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.fromLTRB(24, 18, 16, 18),
              decoration: BoxDecoration(color: p.cabeceraVentana, border: Border(bottom: BorderSide(color: p.borde))),
              child: Row(children: [
                if (icono != null) ...[Icono(icono!, size: 24, color: colorIcono), const SizedBox(width: 8)],
                Expanded(child: Text(titulo, style: ts(20, w: w7, c: p.fuerte))),
                BotonIcono(Ic.cruz, onTap: onCerrar ?? () => Navigator.of(context).maybePop(), size: 20, radius: 999, tooltip: 'Cerrar'),
              ]),
            ),
            Flexible(child: scroll ? SingleChildScrollView(padding: paddingCuerpo, child: cuerpo) : Padding(padding: paddingCuerpo, child: cuerpo)),
            if (pie != null) Container(decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borde))), padding: const EdgeInsets.all(20), child: pie),
          ]),
      ),
    );
  }
}

/// Fondo de una ventana: tarjeta opaca con borde y esquinas redondeadas, y la sombra AFUERA.
/// (Si la sombra va en el mismo recuadro que recorta el contenido, se pinta por dentro y se ve a
/// través de las zonas sin fondo propio: la ventana queda gris y «sucia».)
class FondoVentana extends StatelessWidget {
  const FondoVentana({super.key, required this.child, this.sombra});
  final Widget child;
  final List<BoxShadow>? sombra;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), boxShadow: sombra ?? sombra2xl),
      child: Material(
        color: p.tarjeta,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Container(
          foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: p.borde)),
          child: child,
        ),
      ),
    );
  }
}

/// Ventanita simple sin cabecera (cobro, PDF, diálogos).
class CajaVentana extends StatelessWidget {
  const CajaVentana({super.key, required this.child, this.ancho = 384, this.padding = const EdgeInsets.all(24), this.centrado = false});
  final Widget child;
  final double ancho;
  final EdgeInsets padding;
  final bool centrado;
  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: ancho, maxHeight: MediaQuery.sizeOf(context).height * 0.92),
      child: FondoVentana(child: SingleChildScrollView(padding: padding, child: child)),
    );
  }
}

/// (showDialog) aviso con un botón «Aceptar».
Future<void> dialogo(BuildContext context, String titulo, String mensaje) => abrirVentana<void>(context, builder: (c) => _Dialogo(titulo: titulo, mensaje: mensaje, tipo: 'alert'));

/// (showDialog 'confirm') devuelve true si se confirmó.
Future<bool> confirmar(BuildContext context, String titulo, String mensaje) async => await abrirVentana<bool>(context, builder: (c) => _Dialogo(titulo: titulo, mensaje: mensaje, tipo: 'confirm')) ?? false;

/// (showChoice) varios botones; devuelve el valor elegido (null si se cerró).
Future<T?> elegir<T>(BuildContext context, String titulo, String mensaje, List<(String, T, bool)> opciones) => abrirVentana<T>(context, builder: (c) => _Dialogo<T>(titulo: titulo, mensaje: mensaje, tipo: 'choice', opciones: opciones));

/// Como [elegir], pero con los botones uno debajo del otro (para textos largos y el celular).
Future<T?> elegirLista<T>(BuildContext context, String titulo, String mensaje, List<(String, T, bool)> opciones) => abrirVentana<T>(context, builder: (c) => _Dialogo<T>(titulo: titulo, mensaje: mensaje, tipo: 'lista', opciones: opciones));

class _Dialogo<T> extends StatelessWidget {
  const _Dialogo({required this.titulo, required this.mensaje, required this.tipo, this.opciones});
  final String titulo, mensaje, tipo;
  final List<(String, T, bool)>? opciones;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final (fondo, color, ic) = switch (tipo) {
      'confirm' => (p.oscuro ? const Color(0x4D7F1D1D) : const Color(0xFFFEE2E2), const Color(0xFFEF4444), Ic.alerta),
      'choice' || 'lista' => (p.oscuro ? const Color(0x4D78350F) : const Color(0xFFFEF3C7), const Color(0xFFF59E0B), Ic.pregunta),
      _ => (p.oscuro ? const Color(0x4D1E3A8A) : const Color(0xFFDBEAFE), const Color(0xFF3B82F6), Ic.info),
    };
    final botones = <Widget>[];
    if (tipo == 'confirm') {
      botones.addAll([
        Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', onTap: () => Navigator.of(context).pop(false))),
        const SizedBox(width: 12),
        Expanded(child: BotonCaja('Confirmar', tipo: 'rojo', onTap: () => Navigator.of(context).pop(true))),
      ]);
    } else if (tipo == 'choice') {
      for (var i = 0; i < opciones!.length; i++) {
        final o = opciones![i];
        if (i > 0) botones.add(const SizedBox(width: 12));
        botones.add(Expanded(
            child: o.$3
                ? _BotonAzul(o.$1, () => Navigator.of(context).pop(o.$2))
                : BotonCaja(o.$1, tipo: 'secundario', onTap: () => Navigator.of(context).pop(o.$2))));
      }
    } else if (tipo == 'lista') {
      for (final o in opciones!) {
        botones.add(Padding(
          padding: const EdgeInsets.only(top: 8),
          child: o.$3 ? _BotonAzul(o.$1, () => Navigator.of(context).pop(o.$2)) : BotonCaja(o.$1, tipo: 'secundario', expandir: true, onTap: () => Navigator.of(context).pop(o.$2)),
        ));
      }
    } else {
      botones.add(Expanded(child: BotonCaja('Aceptar', onTap: () => Navigator.of(context).pop())));
    }
    return Shortcuts(
      shortcuts: const {SingleActivator(LogicalKeyboardKey.enter): ActivateIntent()},
      child: CajaVentana(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 48, height: 48, decoration: BoxDecoration(color: fondo, shape: BoxShape.circle), child: Center(child: Icono(ic, size: 24, color: color))),
          const SizedBox(height: 16),
          Text(titulo, textAlign: TextAlign.center, style: ts(20, w: w7, c: p.fuerte)),
          const SizedBox(height: 8),
          Text(mensaje, textAlign: TextAlign.center, style: ts(14, c: p.suave, h: 1.45)),
          SizedBox(height: tipo == 'lista' ? 16 : 24),
          if (tipo == 'lista') Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: botones) else Row(children: botones),
        ]),
      ),
    );
  }
}

class _BotonAzul extends StatelessWidget {
  const _BotonAzul(this.texto, this.onTap);
  final String texto;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => CajaPulsable(
        onTap: onTap,
        color: const Color(0xFF2563EB),
        hoverColor: const Color(0xFF1D4ED8),
        radius: 12,
        shadow: sombraMd,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Center(child: Text(texto, style: ts(14, w: w7, c: Z.blanco))),
      );
}

// ── Cartelito de abajo (showToast) ─────────────────────────────────────────────────

OverlayEntry? _toast;
Timer? _toastTimer;

/// Aviso corto abajo con un botón (ej. «Deshacer»), como el toast del HTML: oscuro, 7 segundos.
void avisoAccion(BuildContext context, String mensaje, String etiqueta, VoidCallback accion) {
  final ov = Overlay.maybeOf(context, rootOverlay: true);
  if (ov == null) return;
  _toastTimer?.cancel();
  _toast?.remove();
  void cerrar() {
    _toastTimer?.cancel();
    _toast?.remove();
    _toast = null;
  }

  _toast = OverlayEntry(
    builder: (c) => Positioned(
      left: 16,
      right: 16,
      bottom: 24,
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 250),
          builder: (_, t, ch) => Opacity(opacity: t, child: ch),
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(color: Z.z900, borderRadius: BorderRadius.circular(16), border: Border.all(color: Z.b(0.10)), boxShadow: sombra2xl),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(mensaje, style: ts(14, w: w7, c: Z.blanco))),
                const SizedBox(width: 16),
                Pulsable(
                  onTap: () {
                    cerrar();
                    accion();
                  },
                  builder: (_, h) => Text(etiqueta, style: ts(14, w: w7, c: h ? const Color(0xFFFDE68A) : const Color(0xFFFCD34D), deco: TextDecoration.underline)),
                ),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
  ov.insert(_toast!);
  _toastTimer = Timer(const Duration(seconds: 7), cerrar);
}

/// [tipo]: '' (verde), 'warn' (ámbar), 'error' (rojo).
void aviso(BuildContext context, String mensaje, [String tipo = '']) {
  final ov = Overlay.maybeOf(context, rootOverlay: true);
  if (ov == null) return;
  _toastTimer?.cancel();
  _toast?.remove();
  final color = tipo == 'warn' ? const Color(0xFFD97706) : (tipo == 'error' ? const Color(0xFFDC2626) : const Color(0xFF059669));
  _toast = OverlayEntry(
    builder: (c) => Positioned(
      left: 16,
      right: 16,
      bottom: 24,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 250),
            builder: (_, t, ch) => Opacity(opacity: t, child: ch),
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16), boxShadow: sombra2xl),
                child: Text(mensaje, textAlign: TextAlign.center, style: ts(14, w: w7, c: Z.blanco)),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  ov.insert(_toast!);
  _toastTimer = Timer(const Duration(milliseconds: 3200), () {
    _toast?.remove();
    _toast = null;
  });
}

/// Separador vertical finito (barras de formato).
class Divisor extends StatelessWidget {
  const Divisor({super.key});
  @override
  Widget build(BuildContext context) => Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 4), color: Pal.de(context).oscuro ? Z.z700 : Z.z300);
}
