// =====================================================================================
//  AGENDA — grupos por día y tarjetas de jornada (SECCIÓN 6 del registro original)
// =====================================================================================
//  · Separador rojo de mes cuando se ven varios meses.
//  · Cabecera del día: fecha + «N Jornadas», «X Hs totales», «$ neto» (cobro − gastos).
//  · Jornadas del mismo día que se tocan en horario se pegan (sin espacio ni esquinas entre
//    ellas); si hay un hueco se muestra «⏳ X Hs libres».
//  · Tarjeta: horario y horas, entorno (en Visión General), cobro / «A cobrar» + «Cargar cobro»,
//    gastos; cerrada muestra el resumen de lugares, abierta muestra cada destino (horario,
//    contactos con WhatsApp, link al mapa, notas) y las notas globales.
//  · Al pasar el mouse: «Editar» (y «PDF del día» con la tarjeta abierta).
// =====================================================================================

import 'package:flutter/material.dart';

import '../datos/notas.dart';
import '../datos/registro.dart';
import '../datos/util.dart';
import 'estilo.dart';
import 'iconos.dart';
import 'nota_vista.dart';

/// Un día de la agenda con sus jornadas.
class GrupoDia extends StatelessWidget {
  const GrupoDia({super.key, required this.registro, required this.fecha, required this.jornadas, required this.separadorMes, required this.abiertas, required this.alAlternar, required this.alEditar, required this.alCobrar, required this.alPdf});
  final Registro registro;
  final String fecha;
  final List<Map<String, dynamic>> jornadas;
  final String? separadorMes;
  final Set<String> abiertas;
  final void Function(String id) alAlternar, alEditar, alCobrar, alPdf;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final dia = [...jornadas]..sort((a, b) {
        String t(Map j) => (j['startTime'] ?? '').toString().isNotEmpty && j['startTime'] != ':' ? j['startTime'].toString() : '24:00';
        return t(a).compareTo(t(b));
      });
    num neto = 0;
    double horas = 0;
    for (final j in dia) {
      neto += Registro.ingreso(j) - Registro.gasto(j);
      if (tieneHorario(j['startTime']?.toString(), j['endTime']?.toString())) horas += horasEntre(j['startTime']?.toString(), j['endTime']?.toString());
    }
    final hijos = <Widget>[];
    if (separadorMes != null && separadorMes!.trim().isNotEmpty) {
      final linea = Expanded(child: Container(height: 1, color: p.oscuro ? const Color(0x80F87171) : const Color(0xB3F87171)));
      hijos.add(Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Row(children: [
          linea,
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(separadorMes!.toUpperCase(), style: ts(12, w: w7, c: p.oscuro ? const Color(0xFFF87171) : const Color(0xFFEF4444), ls: 1.2))),
          linea,
        ]),
      ));
    }
    // Cabecera del día. En el celular (como el original): la fecha arriba y las píldoras abajo.
    final movil = MediaQuery.sizeOf(context).width < 768;
    final fechaW = Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Container(width: movil ? 4 : 6, height: movil ? 20 : 24, decoration: BoxDecoration(color: Z.z400, borderRadius: BorderRadius.circular(999))),
      SizedBox(width: movil ? 8 : 12),
      Expanded(child: Text(capitalizarPalabras(fechaLarga(fecha)), overflow: TextOverflow.ellipsis, style: ts(movil ? 16 : 20, w: w7, c: p.fuerte, h: 1.4))),
    ]);
    final pildoras = Wrap(spacing: 8, runSpacing: 6, children: [
      Pildora('${dia.length} ${dia.length == 1 ? 'Jornada' : 'Jornadas'}', chica: movil),
      Pildora('${fijo1(horas)} Hs totales', chica: movil),
      Pildora(pesos(neto), color: p.verde, chica: movil),
    ]);
    hijos.add(Padding(
      padding: EdgeInsets.only(top: movil ? 24 : 28, bottom: movil ? 12 : 16),
      child: movil
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [fechaW, const SizedBox(height: 10), pildoras])
          : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(child: fechaW), const SizedBox(width: 16), pildoras]),
    ));
    for (var i = 0; i < dia.length; i++) {
      final j = dia[i];
      final prev = i > 0 ? dia[i - 1] : null, next = i < dia.length - 1 ? dia[i + 1] : null;
      final cs = minutosDe(j['startTime']?.toString()), ce = minutosDe(j['endTime']?.toString());
      final pe = prev == null ? null : minutosDe(prev['endTime']?.toString());
      final ns = next == null ? null : minutosDe(next['startTime']?.toString());
      final conPrev = cs != null && pe != null && cs <= pe;
      final conNext = ce != null && ns != null && ns <= ce;
      if (!conPrev && i > 0) {
        final hueco = (cs != null && pe != null) ? cs - pe : null;
        if (hueco != null && hueco > 0) {
          final txt = hueco >= 60 ? '${fijo1(hueco / 60).replaceAll('.0', '')} Hs libres' : '$hueco Min libres';
          hijos.add(SizedBox(
            height: 40,
            child: Stack(children: [
              Positioned(left: 3, top: 0, bottom: 0, child: Container(width: 2, color: p.oscuro ? Z.z700 : Z.z300)),
              Positioned(
                left: 24,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.bordeSuave), boxShadow: sombraSm),
                    child: Text('⏳ ${txt.toUpperCase()}', style: ts(10, w: w7, c: p.suave, ls: 1)),
                  ),
                ),
              ),
            ]),
          ));
        } else {
          hijos.add(const SizedBox(height: 24));
        }
      }
      hijos.add(TarjetaJornada(
        key: ValueKey(j['id']),
        registro: registro,
        jornada: j,
        abierta: abiertas.contains(j['id']),
        arriba: !conPrev,
        abajo: !conNext,
        alAlternar: () => alAlternar(j['id'] as String),
        alEditar: () => alEditar(j['id'] as String),
        alCobrar: () => alCobrar(j['id'] as String),
        alPdf: () => alPdf(j['id'] as String),
      ));
    }
    return Padding(padding: const EdgeInsets.only(bottom: 20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos));
  }
}

/// Pinta la tarjeta con el borde izquierdo de 8 px del color del entorno (curvo en las esquinas, como en CSS).
class _PintorTarjeta extends CustomPainter {
  _PintorTarjeta({required this.fondo, required this.borde, required this.color, required this.radioArriba, required this.radioAbajo, required this.sinBordeArriba, this.filete});
  final Color fondo, borde, color;
  final double radioArriba, radioAbajo;
  final bool sinBordeArriba;
  final Color? filete;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    final ext = RRect.fromRectAndCorners(r, topLeft: Radius.circular(radioArriba), topRight: Radius.circular(radioArriba), bottomLeft: Radius.circular(radioAbajo), bottomRight: Radius.circular(radioAbajo));
    final arriba = sinBordeArriba ? 0.0 : 1.0;
    final inner = Rect.fromLTRB(8, arriba, s.width - 1, s.height - 1);
    Radius rad(double rr, double bx, double by) => Radius.elliptical((rr - bx).clamp(0, rr), (rr - by).clamp(0, rr));
    final intr = RRect.fromRectAndCorners(inner,
        topLeft: rad(radioArriba, 8, arriba), topRight: rad(radioArriba, 1, arriba), bottomLeft: rad(radioAbajo, 8, 1), bottomRight: rad(radioAbajo, 1, 1));
    final anillo = Path.combine(PathOperation.difference, Path()..addRRect(ext), Path()..addRRect(intr));
    canvas.drawRRect(intr, Paint()..color = fondo);
    canvas.drawPath(anillo, Paint()..color = borde);
    // el color del entorno ocupa el lado izquierdo del anillo (hasta donde termina la curva)
    final lado = Path()
      ..addRect(Rect.fromLTRB(0, 0, 8 + radioArriba * 0.45, s.height / 2))
      ..addRect(Rect.fromLTRB(0, s.height / 2, 8 + radioAbajo * 0.45, s.height));
    canvas.drawPath(Path.combine(PathOperation.intersect, anillo, lado), Paint()..color = color);
    if (filete != null) {
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(-1, 0, 12, s.height));
      canvas.drawRRect(ext, Paint()
        ..color = filete!
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PintorTarjeta o) => o.fondo != fondo || o.borde != borde || o.color != color || o.radioArriba != radioArriba || o.radioAbajo != radioAbajo || o.sinBordeArriba != sinBordeArriba || o.filete != filete;
}

class TarjetaJornada extends StatefulWidget {
  const TarjetaJornada({super.key, required this.registro, required this.jornada, required this.abierta, required this.arriba, required this.abajo, required this.alAlternar, required this.alEditar, required this.alCobrar, required this.alPdf});
  final Registro registro;
  final Map<String, dynamic> jornada;
  final bool abierta, arriba, abajo;
  final VoidCallback alAlternar, alEditar, alCobrar, alPdf;

  @override
  State<TarjetaJornada> createState() => _TarjetaJornadaState();
}

class _TarjetaJornadaState extends State<TarjetaJornada> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final j = widget.jornada;
    final r = widget.registro;
    final colorHex = r.entornos[j['profile']] ?? '#52525b';
    final color = colorDe(colorHex);
    final movil = MediaQuery.sizeOf(context).width < 768;
    final ini = j['startTime']?.toString(), fin = j['endTime']?.toString();
    final hs = tieneHorario(ini, fin) ? '${fijo1(horasEntre(ini, fin))} Hs' : null;
    final dests = Registro.destinosDe(j);
    final fondo = _hover ? p.tarjetaHover : (widget.abierta ? (p.oscuro ? const Color(0xFF1F1F22) : Z.z50) : p.tarjeta);

    // Fila de horario + entorno
    final cabecera = Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.bordeSuave), boxShadow: sombraSm),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icono(Ic.reloj, size: 16, color: p.tenue),
          const SizedBox(width: 4),
          Text(rangoHorario(ini, fin), style: ts(movil ? 12 : 14, w: w7, c: p.medio)),
          if (hs != null) Padding(padding: const EdgeInsets.only(left: 6), child: Text('($hs)', style: ts(movil ? 12 : 14, c: p.tenue))),
        ]),
      ),
      if (r.entornoActual == 'Todos' && entornoLimpio(j['profile']?.toString()).isNotEmpty) _EtiquetaEntorno(nombre: entornoLimpio(j['profile']?.toString()), hex: colorHex, chica: movil),
    ]);

    // Ingreso y gastos
    final ingreso = Registro.ingreso(j), gasto = Registro.gasto(j);
    Widget montoW;
    final medio = Registro.medioDePago(j);
    if (ingreso > 0) {
      montoW = Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(pesos(ingreso), style: ts(20, w: w7, c: p.verde, h: 1)),
        // cómo se cobró (si se anotó)
        if (medio != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: p.oscuro ? const Color(0x1A10B981) : const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(6), border: Border.all(color: p.oscuro ? const Color(0x3310B981) : const Color(0xFFA7F3D0))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(medio == 'Efectivo' ? Icons.payments_outlined : (medio == 'Mixto' ? Icons.call_split_rounded : Icons.account_balance_outlined), size: 13, color: p.verde),
              const SizedBox(width: 5),
              // (mixto: con cuánto fue de cada forma)
              Text(Registro.textoPago(j, corto: true) ?? medio, style: ts(11, w: w7, c: p.verde)),
            ]),
          ),
      ]);
    } else if (j['noCharge'] == true) {
      montoW = Text('No se cobra', style: ts(16, w: w7, c: p.tenue, h: 1));
    } else {
      montoW = Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('A cobrar', style: ts(18, w: w7, c: p.ambar, h: 1)),
        CajaPulsable(
          onTap: widget.alCobrar,
          color: p.oscuro ? const Color(0x1AF59E0B) : const Color(0xFFFEF3C7),
          hoverColor: p.oscuro ? const Color(0x33F59E0B) : const Color(0xFFFDE68A),
          border: p.oscuro ? const Color(0x33F59E0B) : const Color(0xFFFDE68A),
          radius: 8,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text('Cargar cobro', style: ts(12, w: w7, c: p.oscuro ? const Color(0xFFFBBF24) : const Color(0xFFB45309))),
        ),
      ]);
    }
    Widget rotulo(String t) => Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(t, style: ts(10, w: w7, c: p.tenue, ls: 0.5)));
    final dinero = Wrap(spacing: 20, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.end, children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [rotulo('TOTAL INGRESO'), montoW]),
      if (gasto > 0) Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [rotulo('GASTOS'), Text('-${pesos(gasto)}', style: ts(14, w: w7, c: p.rojo, h: 1))]),
    ]);

    Widget cuerpo;
    if (!widget.abierta) {
      final partes = <InlineSpan>[];
      for (var i = 0; i < dests.length; i++) {
        if (i > 0) partes.add(TextSpan(text: '  •  ', style: ts(13, w: w4, c: p.tenue.withValues(alpha: 0.5))));
        if (movil && i > 0) {
          // en el celular, el resumen de lugares va de a uno por renglón (no entra en una línea)
          partes.removeLast();
          partes.add(const TextSpan(text: '\n'));
        }
        final d = dests[i];
        final txt = esNA(d['location']?.toString()) ? 'Sin dirección' : '${d['location'] ?? ''} ${d['altura'] ?? ''}'.trim();
        partes.add(TextSpan(text: txt.isEmpty ? 'Lugar sin especificar' : txt));
      }
      if (partes.isEmpty) partes.add(const TextSpan(text: 'Lugar sin especificar'));
      cuerpo = Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.only(top: 16),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.bordeLinea))),
        child: Row(crossAxisAlignment: movil ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
          Padding(padding: EdgeInsets.only(top: movil ? 2 : 0), child: Icono(Ic.pin, size: 16, color: p.tenue)),
          const SizedBox(width: 8),
          Expanded(child: Text.rich(TextSpan(children: partes), maxLines: movil ? 4 : 1, overflow: TextOverflow.ellipsis, style: ts(movil ? 13 : 14, w: w7, c: p.suave, h: movil ? 1.5 : null))),
        ]),
      );
    } else {
      final punto = j['status'] == 'Finalizado' ? const Color(0xFF10B981) : (j['status'] == 'Pendiente' ? const Color(0xFFF59E0B) : const Color(0xFF3B82F6));
      cuerpo = Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.only(top: 16),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.bordeLinea))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            margin: const EdgeInsets.only(left: 4, bottom: 8),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: p.bordeLinea, width: 2))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final d in dests) _Destino(registro: r, d: d, punto: punto)]),
          ),
          if (notaConTexto(j['description']?.toString()))
            Container(
              margin: const EdgeInsets.only(top: 16),
              padding: const EdgeInsets.only(top: 16),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.bordeLinea))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('NOTAS GLOBALES DE LA JORNADA', style: ts(10, w: w7, c: p.tenue, ls: 1)),
                const SizedBox(height: 8),
                NotaVista(j['description']?.toString(), size: 14, alto: 1.625),
              ]),
            ),
        ]),
      );
    }

    // Celular (como el original): «PDF del día» y «Editar» siempre visibles, abajo y a lo ancho.
    final botonesMovil = Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(children: [
        if (widget.abierta) ...[
          Expanded(child: _BotonTarjeta(texto: 'PDF DEL DÍA', icono: Ic.impresora, onTap: widget.alPdf, principal: false, ancho: true)),
          const SizedBox(width: 8),
        ],
        Expanded(child: _BotonTarjeta(texto: 'EDITAR', icono: Ic.lapiz, onTap: widget.alEditar, principal: true, ancho: true)),
      ]),
    );
    final botones = AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: _hover ? 1 : 0,
      child: IgnorePointer(
        ignoring: !_hover,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (widget.abierta) ...[
              _BotonTarjeta(texto: 'PDF DEL DÍA', icono: Ic.impresora, onTap: widget.alPdf, principal: false, tooltip: 'Imprimir o guardar en PDF solo esta jornada'),
              const SizedBox(width: 8),
            ],
            _BotonTarjeta(texto: 'EDITAR', icono: Ic.lapiz, onTap: widget.alEditar, principal: true),
          ]),
          const SizedBox(height: 4),
          Padding(padding: const EdgeInsets.only(right: 4), child: Icono(widget.abierta ? Ic.arriba : Ic.abajo, size: 20, color: p.oscuro ? Z.z600 : Z.z300)),
        ]),
      ),
    );

    final radioArriba = widget.arriba ? 20.0 : 0.0, radioAbajo = widget.abajo ? 20.0 : 0.0;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.alAlternar,
        child: CustomPaint(
          painter: _PintorTarjeta(
            fondo: fondo,
            borde: p.oscuro ? Z.b(0.05) : Z.n(0.05),
            color: color,
            radioArriba: radioArriba,
            radioAbajo: radioAbajo,
            sinBordeArriba: !widget.arriba,
            filete: filete(colorHex, p.oscuro),
          ),
          child: Padding(
            padding: movil ? const EdgeInsets.fromLTRB(28, 16, 16, 16) : const EdgeInsets.fromLTRB(32, 20, 20, 20),
            child: movil
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cabecera, const SizedBox(height: 12), dinero, cuerpo, botonesMovil])
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  cabecera,
                  const SizedBox(height: 12),
                  dinero,
                  cuerpo,
                ]),
              ),
              const SizedBox(width: 16),
              botones,
            ]),
          ),
        ),
      ),
    );
  }
}

const w4 = FontWeight.w400;

class _EtiquetaEntorno extends StatelessWidget {
  const _EtiquetaEntorno({required this.nombre, required this.hex, this.chica = false});
  final String nombre, hex;
  final bool chica;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final c = colorDe(hex);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.withValues(alpha: 0.20)),
        boxShadow: [if (filete(hex, p.oscuro) != null) BoxShadow(color: filete(hex, p.oscuro)!, spreadRadius: 1) else ...sombraSm],
      ),
      child: Text(nombre.toUpperCase(), style: ts(chica ? 10 : 12, w: w7, c: tinta(hex, p.oscuro), ls: 0.6)),
    );
  }
}

class _BotonTarjeta extends StatelessWidget {
  const _BotonTarjeta({required this.texto, required this.icono, required this.onTap, required this.principal, this.tooltip, this.ancho = false});
  final bool ancho; // celular: botón alto y a lo ancho (py-3)
  final String texto;
  final List<String> icono;
  final VoidCallback onTap;
  final bool principal;
  final String? tooltip;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Pulsable(
      onTap: onTap,
      tooltip: tooltip,
      builder: (c, h) {
        final bg = principal ? (h ? (p.oscuro ? const Color(0xFF3B82F6) : const Color(0xFF2563EB)) : p.principal) : (h ? (p.oscuro ? Z.b(0.2) : Z.z100) : (p.oscuro ? Z.b(0.1) : Z.blanco));
        final fg = principal ? (h ? Z.blanco : p.sobrePrincipal) : (p.oscuro ? Z.blanco : Z.z800);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: ancho ? 12 : 10),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: principal ? Colors.transparent : (p.oscuro ? Z.b(0.1) : Z.z200)), boxShadow: sombraLg),
          child: Row(mainAxisSize: ancho ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            Icono(icono, size: 16, color: fg),
            const SizedBox(width: 8),
            Text(texto, style: ts(12, w: w9, c: fg, ls: 1.2)),
          ]),
        );
      },
    );
  }
}

class _Destino extends StatelessWidget {
  const _Destino({required this.registro, required this.d, required this.punto});
  final Registro registro;
  final Map<String, dynamic> d;
  final Color punto;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final loc = d['location']?.toString();
    final mapa = (d['mapLink'] ?? '').toString();
    final ini = d['startTime']?.toString() ?? '', fin = d['endTime']?.toString() ?? '';
    final tipo = (d['type'] ?? '').toString();
    final contactos = listaContactos(d['contact']?.toString()).where((n) => !esNA(n)).toList();
    return Padding(
      padding: const EdgeInsets.only(left: 16, bottom: 20),
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(left: -16, top: 9, child: Container(width: 6, height: 6, decoration: BoxDecoration(color: punto, shape: BoxShape.circle))),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
            esNA(loc) ? Text('Sin dirección', style: ts(MediaQuery.sizeOf(context).width < 768 ? 14 : 16, w: w5, c: p.tenue, st: FontStyle.italic)) : Text('${loc ?? ''} ${d['altura'] ?? ''}'.trim(), style: ts(MediaQuery.sizeOf(context).width < 768 ? 14 : 16, w: w7, c: p.fuerte)),
            if (mapa.isNotEmpty)
              Pulsable(
                onTap: () => abrirLink(mapa),
                tooltip: 'Abrir Mapa',
                builder: (c, h) => Padding(padding: const EdgeInsets.only(left: 4), child: Icono(Ic.pin, size: 16, color: h ? p.azul500 : p.tenue)),
              ),
          ]),
          if ((ini.isNotEmpty && ini != ':') || (fin.isNotEmpty && fin != ':'))
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icono(Ic.reloj, size: 14, color: p.suave),
                const SizedBox(width: 4),
                Text('${formato12h(ini)} - ${formato12h(fin)}', style: ts(12, w: w6, c: p.suave)),
              ]),
            ),
          if (tipo.isNotEmpty || contactos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                if (esNA(tipo)) _naPill(p, 'Tarea: no aplica') else if (tipo.isNotEmpty) Pildora(tipo, mayus: true, radio: 8, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), fondo: p.chip),
                for (final n in contactos) _ChipContacto(registro: registro, nombre: n),
              ]),
            ),
          if (notaConTexto(d['description']?.toString()))
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(border: Border(left: BorderSide(color: p.oscuro ? const Color(0x801E3A8A) : const Color(0xFFBFDBFE), width: 2))),
              child: NotaVista(d['description']?.toString(), size: 14, alto: 1.45),
            ),
        ]),
      ]),
    );
  }

  Widget _naPill(Pal p, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        decoration: BoxDecoration(color: const Color(0x1F71717A), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0x4071717A))),
        child: Text(t, style: ts(11, w: w6, c: p.oscuro ? Z.z400 : Z.z600, h: 1.5)),
      );
}

class _ChipContacto extends StatelessWidget {
  const _ChipContacto({required this.registro, required this.nombre});
  final Registro registro;
  final String nombre;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final c = registro.contactoPorNombre(nombre);
    final tel = (c?['phone'] ?? '').toString();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: p.oscuro ? const Color(0x33581C87) : const Color(0xFFFAF5FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.oscuro ? const Color(0x80581C87) : const Color(0xFFE9D5FF)),
        boxShadow: sombraSm,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icono(Ic.persona, size: 14, color: p.purpura),
        const SizedBox(width: 4),
        Flexible(child: Text(nombre, overflow: TextOverflow.ellipsis, style: ts(12, w: w7, c: p.purpura))),
        if (tel.isNotEmpty) ...[
          const SizedBox(width: 8),
          Pulsable(
            onTap: () => abrirLink('https://wa.me/${tel.replaceAll(RegExp(r'[^0-9+]'), '')}'),
            tooltip: 'WhatsApp: $tel',
            builder: (_, h) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: h ? (p.oscuro ? const Color(0x99064E3B) : const Color(0xFFA7F3D0)) : (p.oscuro ? const Color(0x66064E3B) : const Color(0xFFD1FAE5)), borderRadius: BorderRadius.circular(4)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icono(Ic.telefono, size: 14, color: p.oscuro ? const Color(0xFF34D399) : const Color(0xFF047857)),
                const SizedBox(width: 4),
                Text(tel, style: ts(12, w: w7, c: p.oscuro ? const Color(0xFF34D399) : const Color(0xFF047857))),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}
