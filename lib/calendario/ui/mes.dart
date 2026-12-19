// =====================================================================================
//  EL CALENDARIO DEL MES
// =====================================================================================
//  [GrillaMes] tiene dos formas:
//    · GRANDE (PC): cada día es un casillero con su número, el feriado escrito en rojo y hasta
//      tres eventos como «chips» de colores (+N más). Hoy en azul; el día elegido con borde azul.
//    · COMPACTA (celular y la columna de la izquierda de la PC): el número con puntitos de color
//      abajo (uno por tipo de cosa) y el feriado en rojo.
//  La semana empieza el LUNES (como se usa en Argentina). Los días del mes anterior y del
//  siguiente se ven apagados y también se pueden tocar.
// =====================================================================================

import 'package:flutter/material.dart';

import '../datos/agenda.dart';
import '../datos/feriados.dart';
import 'estilo.dart';

/// Los 42 días (6 semanas) que se muestran para un mes, empezando el lunes o el [domingo].
List<DateTime> diasDeGrilla(int anio, int mes, {bool domingo = false}) {
  final primero = DateTime(anio, mes, 1);
  final antes = domingo ? primero.weekday % 7 : primero.weekday - 1;
  final inicio = DateTime(anio, mes, 1 - antes);
  return [for (var i = 0; i < 42; i++) DateTime(inicio.year, inicio.month, inicio.day + i)];
}

bool mismoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

class GrillaMes extends StatelessWidget {
  const GrillaMes({super.key, required this.agenda, required this.mes, required this.elegido, required this.hoy, required this.onElegir, this.compacta = false, this.onDobleClic, this.ahora});

  /// Los nombres de los días en el orden de la grilla (domingo o lunes primero).
  static List<int> orden(bool domingo) => domingo ? const [6, 0, 1, 2, 3, 4, 5] : const [0, 1, 2, 3, 4, 5, 6];
  final Agenda agenda;
  /// Cualquier día del mes que se muestra.
  final DateTime mes;
  final DateTime elegido, hoy;
  /// La hora de ahora (para pintar en gris lo que ya pasó). Las pruebas la fijan.
  final DateTime? ahora;
  final void Function(DateTime d) onElegir;
  /// PC: doble clic en un día → nuevo evento ese día.
  final void Function(DateTime d)? onDobleClic;
  final bool compacta;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final domingo = agenda.semanaDomingo;
    final dias = diasDeGrilla(mes.year, mes.month, domingo: domingo);
    final nombres = orden(domingo);
    // (si la sexta semana es toda del mes siguiente, no se muestra)
    final semanas = dias[35].month != mes.month ? 5 : 6;
    final cabecera = Row(children: [
      for (var i = 0; i < 7; i++)
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: compacta ? 4 : 8),
            child: Text(
              compacta ? diasCortos[nombres[i]].substring(0, 1).toUpperCase() : mayus(diasCortos[nombres[i]]),
              textAlign: TextAlign.center,
              style: ts(compacta ? 11 : 12, w: FontWeight.w700, c: nombres[i] == 6 ? p.rojo.withValues(alpha: 0.75) : p.tenue, ls: compacta ? 0 : 0.3),
            ),
          ),
        ),
    ]);
    final filas = [
      for (var s = 0; s < semanas; s++)
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var d = 0; d < 7; d++)
              Expanded(
                child: compacta
                    ? _DiaCompacto(agenda: agenda, dia: dias[s * 7 + d], delMes: dias[s * 7 + d].month == mes.month, esHoy: mismoDia(dias[s * 7 + d], hoy), elegido: mismoDia(dias[s * 7 + d], elegido), onTap: () => onElegir(dias[s * 7 + d]))
                    : _DiaGrande(agenda: agenda, dia: dias[s * 7 + d], delMes: dias[s * 7 + d].month == mes.month, esHoy: mismoDia(dias[s * 7 + d], hoy), elegido: mismoDia(dias[s * 7 + d], elegido), onTap: () => onElegir(dias[s * 7 + d]), onDoble: onDobleClic == null ? null : () => onDobleClic!(dias[s * 7 + d]), ultimaFila: s == semanas - 1, ultimaCol: d == 6, ahora: ahora ?? DateTime.now()),
              ),
          ]),
        ),
    ];
    if (compacta) return Column(children: [cabecera, ...filas]);
    return Column(children: [
      cabecera,
      Expanded(
        child: Container(
          decoration: BoxDecoration(color: p.tarjeta, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.borde), boxShadow: [BoxShadow(color: p.sombra, blurRadius: 18, offset: const Offset(0, 6))]),
          clipBehavior: Clip.antiAlias,
          child: Column(children: filas),
        ),
      ),
    ]);
  }
}

class _DiaGrande extends StatefulWidget {
  const _DiaGrande({required this.agenda, required this.dia, required this.delMes, required this.esHoy, required this.elegido, required this.onTap, this.onDoble, required this.ultimaFila, required this.ultimaCol, required this.ahora});
  final DateTime ahora;
  final Agenda agenda;
  final DateTime dia;
  final bool delMes, esHoy, elegido, ultimaFila, ultimaCol;
  final VoidCallback onTap;
  final VoidCallback? onDoble;
  @override
  State<_DiaGrande> createState() => _DiaGrandeState();
}

class _DiaGrandeState extends State<_DiaGrande> {
  bool _h = false;
  /// Hora del último clic (para el doble clic sin demorar el clic simple).
  DateTime? _ultimoClic;

  void _clic() {
    final ahora = DateTime.now();
    final doble = _ultimoClic != null && ahora.difference(_ultimoClic!) < const Duration(milliseconds: 350);
    _ultimoClic = doble ? null : ahora;
    widget.onTap();
    if (doble) widget.onDoble?.call();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final cosas = widget.agenda.delDia(widget.dia);
    final fijas = cosas.where((o) => o.fija != null).toList();
    final eventos = cosas.where((o) => o.evento != null).toList();
    final feriado = fijas.where((o) => o.fija!.clase != ClaseFecha.especial).firstOrNull;
    final especial = fijas.where((o) => o.fija!.clase == ClaseFecha.especial).firstOrNull;
    final apagado = !widget.delMes;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _clic,
        child: AnimatedContainer(
          duration: Ritmo.toque,
          decoration: BoxDecoration(
            color: widget.elegido
                ? p.azulFondo
                : _h
                    ? p.tarjetaHover
                    : (feriado != null && !apagado ? const Color(0xFFEF4444).withValues(alpha: p.oscuro ? 0.07 : 0.035) : (apagado ? p.hundido.withValues(alpha: 0.5) : null)),
            border: Border(
              right: widget.ultimaCol ? BorderSide.none : BorderSide(color: p.borde),
              bottom: widget.ultimaFila ? BorderSide.none : BorderSide(color: p.borde),
            ),
          ),
          foregroundDecoration: widget.elegido ? BoxDecoration(border: Border.all(color: p.azul, width: 1.6)) : null,
          padding: const EdgeInsets.fromLTRB(7, 6, 7, 5),
          child: Opacity(
            opacity: apagado ? 0.45 : 1,
            child: LayoutBuilder(builder: (context, c) {
              // ¿cuántos chips entran? (alto disponible menos el número y el feriado)
              final libre = c.maxHeight - 28 - (feriado != null || especial != null ? 15 : 0);
              final entran = (libre / 21).floor().clamp(0, 4);
              final mostrar = eventos.length > entran ? (entran - 1).clamp(0, 4) : eventos.length;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: widget.esHoy ? p.azul : null, shape: BoxShape.circle, boxShadow: widget.esHoy ? [BoxShadow(color: p.azul.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 2))] : null),
                    child: Text('${widget.dia.day}', style: ts(13, w: widget.esHoy || feriado != null ? FontWeight.w800 : FontWeight.w600, c: widget.esHoy ? Colors.white : (feriado != null ? p.rojo : p.medio))),
                  ),
                  const Spacer(),
                  if (especial != null) Icon(Icons.favorite_rounded, size: 11, color: colorFecha(ClaseFecha.especial)),
                ]),
                if (feriado != null || especial != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 1, left: 2),
                    child: Text((feriado ?? especial)!.fija!.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(10.5, w: FontWeight.w600, c: colorFecha((feriado ?? especial)!.fija!.clase))),
                  ),
                const SizedBox(height: 2),
                for (final o in eventos.take(mostrar)) _Chip(o, widget.ahora),
                if (eventos.length > mostrar)
                  Padding(padding: const EdgeInsets.only(left: 4, top: 1), child: Text('+${eventos.length - mostrar} más', style: ts(10.5, w: FontWeight.w700, c: p.tenue))),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.o, this.ahora);
  final Ocurrencia o;
  final DateTime ahora;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final e = o.evento!;
    // (lo que ya pasó, en gris con un ✓)
    final paso = Agenda.yaPaso(o, ahora);
    final c = paso ? p.apagado : colorTipo(e.tipo);
    return Container(
      height: 19,
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(color: c.withValues(alpha: p.oscuro ? 0.22 : 0.12), borderRadius: BorderRadius.circular(5), border: Border(left: BorderSide(color: c, width: 3))),
      child: Row(children: [
        if (paso) Padding(padding: const EdgeInsets.only(right: 3), child: Icon(Icons.check_rounded, size: 11, color: p.verde)),
        if (!e.todoElDia && !paso) Text('${e.horaInicio} ', style: ts(10.5, w: FontWeight.w700, c: p.oscuro ? Color.lerp(c, Colors.white, 0.45) : c)),
        Expanded(child: Text(o.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(10.5, w: FontWeight.w600, c: paso ? p.tenue : p.medio, deco: paso ? TextDecoration.lineThrough : null))),
      ]),
    );
  }
}

class _DiaCompacto extends StatelessWidget {
  const _DiaCompacto({required this.agenda, required this.dia, required this.delMes, required this.esHoy, required this.elegido, required this.onTap});
  final Agenda agenda;
  final DateTime dia;
  final bool delMes, esHoy, elegido;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final cosas = agenda.delDia(dia);
    final feriado = cosas.any((o) => o.fija != null && o.fija!.clase != ClaseFecha.especial);
    final especial = cosas.any((o) => o.fija?.clase == ClaseFecha.especial);
    final colores = <Color>{for (final o in cosas) if (o.evento != null) colorTipo(o.evento!.tipo)}.take(3).toList();
    final colorNumero = esHoy ? Colors.white : (feriado ? p.rojo : (delMes ? p.medio : p.apagado));
    return Tocable(
      onTap: onTap,
      radio: 12,
      borde: false,
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        AnimatedContainer(
          duration: Ritmo.toque,
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: esHoy ? p.azul : (elegido ? p.azulFondo : null),
            shape: BoxShape.circle,
            border: elegido && !esHoy ? Border.all(color: p.azul, width: 1.5) : null,
          ),
          child: Text('${dia.day}', style: ts(13.5, w: esHoy || elegido || feriado ? FontWeight.w800 : FontWeight.w500, c: colorNumero)),
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: 6,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final c in colores) Container(width: 5, height: 5, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: BoxDecoration(color: delMes ? c : c.withValues(alpha: 0.4), shape: BoxShape.circle)),
            if (colores.isEmpty && especial && delMes) Container(width: 5, height: 5, decoration: BoxDecoration(color: colorFecha(ClaseFecha.especial).withValues(alpha: 0.7), shape: BoxShape.circle)),
          ]),
        ),
      ]),
    );
  }
}

/// La cabecera del mes: «Diciembre 2026» con ‹ › y «Hoy».
class CabeceraMes extends StatelessWidget {
  const CabeceraMes({super.key, required this.mes, required this.onAnterior, required this.onSiguiente, required this.onHoy, this.grande = true, this.extra});
  final DateTime mes;
  final VoidCallback onAnterior, onSiguiente, onHoy;
  final bool grande;
  final Widget? extra;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Row(children: [
      Expanded(
        child: AnimatedSwitcher(
          duration: Ritmo.toque,
          layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
          child: FittedBox(
            key: ValueKey('${mes.year}-${mes.month}'),
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(mayus(meses[mes.month - 1]), style: ts(grande ? 30 : 22, w: FontWeight.w800, c: p.fuerte, ls: -0.6)),
              const SizedBox(width: 8),
              Text('${mes.year}', style: ts(grande ? 30 : 22, w: FontWeight.w400, c: p.apagado, ls: -0.6)),
            ]),
          ),
        ),
      ),
      const SizedBox(width: 8),
      if (extra != null) ...[extra!, const SizedBox(width: 10)],
      _BotonRedondo(Icons.chevron_left_rounded, onAnterior, 'Mes anterior'),
      const SizedBox(width: 6),
      Tocable(
        onTap: onHoy,
        radio: 10,
        color: p.tarjeta,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text('Hoy', style: ts(13.5, w: FontWeight.w700, c: p.azul)),
      ),
      const SizedBox(width: 6),
      _BotonRedondo(Icons.chevron_right_rounded, onSiguiente, 'Mes siguiente'),
    ]);
  }
}

class _BotonRedondo extends StatelessWidget {
  const _BotonRedondo(this.icono, this.onTap, this.ayuda);
  final IconData icono;
  final VoidCallback onTap;
  final String ayuda;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Tooltip(
      message: ayuda,
      child: Tocable(onTap: onTap, radio: 10, color: p.tarjeta, padding: const EdgeInsets.all(7), child: Icon(icono, size: 22, color: p.suave)),
    );
  }
}
