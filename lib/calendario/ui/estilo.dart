// =====================================================================================
//  ESTILO DE CALENDARIO JB — el mismo de las apps JB (Serie JB, Gastos, Presupuestos)
// =====================================================================================
//  Fondo zinc claro (u oscuro de noche), tarjetas blancas con borde finito, letra Inter, el azul
//  de las apps JB como color principal y un color por tipo de cosa:
//    trabajo AZUL · personal VIOLETA · cumpleaños ROSA · recordatorio ÁMBAR ·
//    feriado ROJO · fecha especial VERDE AGUA.
//  Acá están la paleta ([Pal]), las letras ([ts]), los botones, las ventanas que se abren con
//  una animación suave ([abrirVentana]) y los nombres de días y meses en castellano.
// =====================================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/feriados.dart';
import '../datos/modelo.dart';


// (el mismo «forzar celular» de toda Serie JB: lib/serie/secciones.dart)
export '../../serie/secciones.dart' show forzarCelular;

const dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const diasCortos = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

String mayus(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// «viernes 18 de diciembre»
String fechaLarga(DateTime d, {bool conAnio = false}) => '${dias[d.weekday - 1]} ${d.day} de ${meses[d.month - 1]}${conAnio ? ' de ${d.year}' : ''}';

/// «vie 18 dic»
String fechaCorta(DateTime d) => '${diasCortos[d.weekday - 1]} ${d.day} ${meses[d.month - 1].substring(0, 3)}';

/// «Hoy», «Mañana», «Ayer» o «vie 18 dic».
String cuandoEs(DateTime d, [DateTime? ahora]) {
  final h = ahora ?? DateTime.now();
  final hoy = DateTime(h.year, h.month, h.day);
  final dd = DateTime(d.year, d.month, d.day);
  final n = dd.difference(hoy).inDays;
  if (n == 0) return 'Hoy';
  if (n == 1) return 'Mañana';
  if (n == -1) return 'Ayer';
  return mayus(fechaCorta(dd));
}

/// «$300.000»
String plata(int n) {
  final t = n.abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${n < 0 ? '-' : ''}\$$t';
}

class Pal {
  const Pal(this.oscuro);
  final bool oscuro;
  static Pal de(BuildContext c) => Pal(Theme.of(c).brightness == Brightness.dark);

  Color get fondo => oscuro ? const Color(0xFF09090B) : const Color(0xFFF4F4F5);
  Color get tarjeta => oscuro ? const Color(0xFF131315) : const Color(0xFFFFFFFF);
  Color get tarjetaHover => oscuro ? const Color(0xFF1A1A1D) : const Color(0xFFFAFAFA);
  Color get hundido => oscuro ? const Color(0xFF0E0E10) : const Color(0xFFF4F4F5);
  Color get borde => oscuro ? const Color(0x1AFFFFFF) : const Color(0x14000000);
  Color get bordeFuerte => oscuro ? const Color(0x2EFFFFFF) : const Color(0x24000000);
  Color get fuerte => oscuro ? const Color(0xFFFAFAFA) : const Color(0xFF18181B);
  Color get medio => oscuro ? const Color(0xFFE4E4E7) : const Color(0xFF27272A);
  Color get suave => oscuro ? const Color(0xFFD4D4D8) : const Color(0xFF3F3F46);
  Color get tenue => oscuro ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
  Color get apagado => oscuro ? const Color(0xFF52525B) : const Color(0xFFA1A1AA);
  Color get azul => oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
  Color get azulFondo => oscuro ? const Color(0x263B82F6) : const Color(0xFFEFF6FF);
  Color get verde => oscuro ? const Color(0xFF34D399) : const Color(0xFF047857);
  Color get rojo => oscuro ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  Color get ambar => oscuro ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
  Color get ambarFondo => oscuro ? const Color(0x1FF59E0B) : const Color(0xFFFFFBEB);
  Color get sombra => Colors.black.withValues(alpha: oscuro ? 0.45 : 0.08);
}

/// El color de cada tipo de cosa (mismo en claro y oscuro: son colores vivos).
Color colorTipo(TipoEvento t) => switch (t) {
      TipoEvento.trabajo => const Color(0xFF2563EB),
      TipoEvento.personal => const Color(0xFF8B5CF6),
      TipoEvento.cumple => const Color(0xFFEC4899),
      TipoEvento.recordatorio => const Color(0xFFF59E0B),
      TipoEvento.fecha => const Color(0xFF0EA5E9),
    };

Color colorFecha(ClaseFecha c) => c == ClaseFecha.especial ? const Color(0xFF14B8A6) : const Color(0xFFEF4444);

IconData iconoTipo(TipoEvento t) => switch (t) {
      TipoEvento.trabajo => Icons.handyman_rounded,
      TipoEvento.personal => Icons.person_rounded,
      TipoEvento.cumple => Icons.cake_rounded,
      TipoEvento.recordatorio => Icons.notifications_active_rounded,
      TipoEvento.fecha => Icons.star_rounded,
    };

TextStyle ts(double size, {FontWeight w = FontWeight.w400, Color? c, double? h, double? ls, TextDecoration? deco}) =>
    TextStyle(fontFamily: 'Inter', fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls, decoration: deco);

ThemeData temaDe(bool oscuro) {
  final p = Pal(oscuro);
  final base = ThemeData(
    useMaterial3: true,
    brightness: oscuro ? Brightness.dark : Brightness.light,
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB), brightness: oscuro ? Brightness.dark : Brightness.light).copyWith(primary: p.azul, surface: p.tarjeta),
    scaffoldBackgroundColor: p.fondo,
    fontFamily: 'Inter',
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    dialogTheme: DialogThemeData(backgroundColor: p.tarjeta, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: oscuro ? const Color(0xFF27272A) : const Color(0xFF18181B), contentTextStyle: ts(14, c: Colors.white), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    tooltipTheme: TooltipThemeData(waitDuration: const Duration(milliseconds: 500), textStyle: ts(12, c: Colors.white), decoration: BoxDecoration(color: const Color(0xEE18181B), borderRadius: BorderRadius.circular(8))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.hundido,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: ts(14, c: p.apagado),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.borde)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.borde)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.azul, width: 1.6)),
    ),
  );
}

// ── Animaciones (el mismo ritmo de las apps JB) ──
abstract final class Ritmo {
  static const ventana = Duration(milliseconds: 380);
  static const desplegar = Duration(milliseconds: 420);
  static const toque = Duration(milliseconds: 160);
  static const entra = Curves.easeOutCubic;
  static const sale = Curves.easeInCubic;
}

/// Abre una ventana encima (crece y aparece suave; afuera se oscurece). En el celular ocupa casi
/// toda la pantalla.
Future<T?> abrirVentana<T>(BuildContext context, {required WidgetBuilder builder, bool cerrarAfuera = true, double ancho = 560, bool completaEnCelular = false}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: cerrarAfuera,
    barrierLabel: 'cerrar',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: Ritmo.ventana,
    pageBuilder: (ctx, a, b) {
      final celular = MediaQuery.sizeOf(ctx).width < 640;
      // (completaEnCelular: los formularios ocupan toda la pantalla del celular para que los campos
      //  sean grandes; y el teclado nunca tapa la ventana: se achica por encima de él)
      final completa = celular && completaEnCelular;
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(completa ? 4 : (celular ? 10 : 24)),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: ancho, maxHeight: completa ? double.infinity : MediaQuery.sizeOf(ctx).height * 0.92),
                child: Material(type: MaterialType.transparency, child: Builder(builder: builder)),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, a, b, child) {
      final t = (a.status == AnimationStatus.reverse ? Ritmo.sale : Ritmo.entra).transform(a.value);
      return Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: Transform.scale(scale: 0.95 + 0.05 * t, child: child)));
    },
  );
}

/// El marco de una ventana: título con ícono, botón de cerrar, cuerpo que se desplaza y pie.
class Ventana extends StatelessWidget {
  const Ventana({super.key, required this.titulo, required this.cuerpo, this.icono, this.color, this.pie, this.subtitulo});
  final String titulo;
  final String? subtitulo;
  final IconData? icono;
  final Color? color;
  final Widget cuerpo;
  final Widget? pie;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final c = color ?? p.azul;
    return Container(
      decoration: BoxDecoration(
        color: p.tarjeta,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.borde),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: p.oscuro ? 0.5 : 0.18), blurRadius: 40, offset: const Offset(0, 16))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 14),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.borde))),
          child: Row(children: [
            if (icono != null) ...[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: c.withValues(alpha: p.oscuro ? 0.18 : 0.1), borderRadius: BorderRadius.circular(11)),
                child: Icon(icono, size: 20, color: c),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(17, w: FontWeight.w800, c: p.fuerte, h: 1.2)),
                if (subtitulo != null) Text(subtitulo!, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.tenue)),
              ]),
            ),
            IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: Icon(Icons.close_rounded, color: p.tenue), tooltip: 'Cerrar'),
          ]),
        ),
        Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 18), child: cuerpo)),
        if (pie != null)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borde))),
            child: pie,
          ),
      ]),
    );
  }
}

/// Botón de las apps JB. [tipo]: 'principal' (azul), 'secundario' (gris), 'peligro' (rojo), 'texto',
/// 'suave' (fondo suave y texto del [color]).
class Boton extends StatefulWidget {
  const Boton(this.texto, {super.key, this.onTap, this.icono, this.tipo = 'principal', this.expandir = false, this.color});
  final String texto;
  final VoidCallback? onTap;
  final IconData? icono;
  final String tipo;
  final bool expandir;
  final Color? color;
  @override
  State<Boton> createState() => _BotonState();
}

class _BotonState extends State<Boton> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final activo = widget.onTap != null;
    final base = widget.color ?? (widget.tipo == 'peligro' ? const Color(0xFFDC2626) : const Color(0xFF2563EB));
    final (Color bg, Color fg, Color? borde) = switch (widget.tipo) {
      'secundario' => (_h ? p.tarjetaHover : p.tarjeta, p.suave, p.bordeFuerte),
      'texto' => (_h ? p.azulFondo : Colors.transparent, p.azul, null),
      // (el color de fondo suave y el texto del color: «Pegar de la IA» en violeta)
      'suave' => (base.withValues(alpha: (p.oscuro ? 0.16 : 0.08) + (_h ? 0.06 : 0)), p.oscuro ? Color.lerp(base, Colors.white, 0.45)! : base, base.withValues(alpha: 0.35)),
      _ => (_h ? Color.lerp(base, Colors.black, 0.12)! : base, Colors.white, null),
    };
    return Opacity(
      opacity: activo ? 1 : 0.5,
      child: MouseRegion(
        cursor: activo ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Ritmo.toque,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
              border: borde == null ? null : Border.all(color: borde),
              boxShadow: widget.tipo == 'principal' || widget.tipo == 'peligro' ? [BoxShadow(color: base.withValues(alpha: _h ? 0.35 : 0.2), blurRadius: _h ? 14 : 8, offset: const Offset(0, 3))] : null,
            ),
            child: Row(mainAxisSize: widget.expandir ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (widget.icono != null) ...[Icon(widget.icono, size: 18, color: fg), const SizedBox(width: 8)],
              Flexible(child: Text(widget.texto, overflow: TextOverflow.ellipsis, style: ts(14, w: FontWeight.w700, c: fg))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Algo que se puede tocar, con el «hover» de la PC (fondo y borde suaves).
class Tocable extends StatefulWidget {
  const Tocable({super.key, required this.child, required this.onTap, this.radio = 14, this.padding = EdgeInsets.zero, this.color, this.borde = true, this.onLongPress});
  final Widget child;
  final VoidCallback? onTap, onLongPress;
  final double radio;
  final EdgeInsets padding;
  final Color? color;
  final bool borde;
  @override
  State<Tocable> createState() => _TocableState();
}

class _TocableState extends State<Tocable> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return MouseRegion(
      cursor: widget.onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedContainer(
          duration: Ritmo.toque,
          padding: widget.padding,
          decoration: BoxDecoration(
            color: _h && widget.onTap != null ? p.tarjetaHover : (widget.color ?? Colors.transparent),
            borderRadius: BorderRadius.circular(widget.radio),
            border: widget.borde ? Border.all(color: _h && widget.onTap != null ? p.azul.withValues(alpha: 0.4) : Colors.transparent) : null,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Etiqueta chiquita en mayúsculas («LUGAR»).
Widget etiqueta(Pal p, String t) => Padding(padding: const EdgeInsets.only(bottom: 6, left: 2), child: Text(t.toUpperCase(), style: ts(11, w: FontWeight.w700, c: p.tenue, ls: 0.6)));

/// Un cartelito de confirmación («Guardado», «borrado · Deshacer»): una píldora flotante con su
/// ícono, abajo al centro (angosta en la PC, no una franja de lado a lado).
void aviso(BuildContext context, String texto, {VoidCallback? deshacer, IconData? icono}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  final ancho = MediaQuery.maybeSizeOf(context)?.width ?? 400;
  final p = Pal.de(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    width: ancho >= 640 ? 460 : null,
    elevation: 0,
    backgroundColor: Colors.transparent,
    padding: EdgeInsets.zero,
    duration: Duration(seconds: deshacer == null ? 3 : 7),
    content: Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: p.oscuro ? const Color(0xFF27272A) : const Color(0xFF18181B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Row(children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: (deshacer != null ? const Color(0xFFF59E0B) : const Color(0xFF3B82F6)).withValues(alpha: 0.18), shape: BoxShape.circle),
          child: Icon(icono ?? (deshacer != null ? Icons.delete_outline_rounded : Icons.check_rounded), size: 17, color: deshacer != null ? const Color(0xFFFBBF24) : const Color(0xFF60A5FA)),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(texto, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(13.5, w: FontWeight.w600, c: Colors.white))),
        if (deshacer != null)
          TextButton(
            onPressed: () {
              m.hideCurrentSnackBar();
              deshacer();
            },
            style: TextButton.styleFrom(foregroundColor: const Color(0xFF93C5FD)),
            child: Text('Deshacer', style: ts(13.5, w: FontWeight.w800, c: const Color(0xFF93C5FD))),
          )
        else
          const SizedBox(width: 6),
      ]),
    ),
  ));
}

Future<bool> confirmar(BuildContext context, String titulo, String texto, {String si = 'Sí', bool peligro = false}) async {
  final p = Pal.de(context);
  final r = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(titulo, style: ts(17, w: FontWeight.w800, c: p.fuerte)),
      content: Text(texto, style: ts(14, c: p.suave, h: 1.45)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: peligro ? const Color(0xFFDC2626) : const Color(0xFF2563EB)), onPressed: () => Navigator.pop(d, true), child: Text(si)),
      ],
    ),
  );
  return r == true;
}

/// Solo números (importes).
final soloNumeros = [FilteringTextInputFormatter.digitsOnly];

/// El logo de la app (assets/logo/logo.png).
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset('assets/serie/calendario.png', width: size, height: size, filterQuality: FilterQuality.medium);
}

/// «Calendario JB» con el «JB» en azul (como en el logo y en las demás apps JB).
class TituloApp extends StatelessWidget {
  const TituloApp({super.key, required this.tam, required this.p});
  final double tam;
  final Pal p;
  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'Calendario '),
          TextSpan(text: 'JB', style: TextStyle(color: p.azul, fontWeight: FontWeight.w900)),
        ]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: ts(tam, w: FontWeight.w800, c: p.fuerte, h: 1.25, ls: -0.4),
      );
}
