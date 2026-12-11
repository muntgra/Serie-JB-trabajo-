// =====================================================================================
//  LISTA — la pantalla de inicio: TODOS los presupuestos
// =====================================================================================
//  Es lo primero que se ve al abrir la app. Desde acá se abre cualquier presupuesto para verlo
//  o editarlo (un clic / un toque), se crea uno nuevo, se busca y se filtra.
//
//    · Arriba, 4 tarjetas: lo presupuestado y lo aceptado ESTE MES (por la fecha del presupuesto),
//      los que esperan respuesta (Enviados) y los que falta mandar (Borradores). Las dos últimas
//      filtran la lista al tocarlas.
//    · Filtros por estado (con cuántos hay de cada uno) y el buscador: busca en el trabajo, el
//      cliente, la dirección, el teléfono, la descripción, los ítems y el total (sin importar
//      tildes ni mayúsculas; varias palabras = tienen que estar todas). Enter abre el primero.
//    · Agrupados por MES (el más nuevo arriba), cada mes con su total presupuestado y aceptado.
//    · Cada presupuesto: fecha, trabajo, cliente · dirección, su estado (tocándolo se cambia), el
//      total y ⋯ con más acciones (también clic derecho en la PC o mantener apretado en el
//      celular): abrir, descargar el PDF, imprimir, nuevo a partir de este, exportar su .json,
//      eliminar (va a la papelera y se puede deshacer).
//  PC: filas de tabla dentro de tarjetas por mes. Celular: una tarjeta por presupuesto.
//  La lista se dibuja de a pedazos (ListView.builder): anda igual con miles de presupuestos.
// =====================================================================================

import 'dart:io';

import 'package:flutter/material.dart';

import '../datos/editor.dart';
import '../datos/presupuesto.dart';
import 'acciones.dart';
import 'estados.dart';
import 'estilo.dart';
import 'iconos.dart';

const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

/// «diciembre 2026» a partir de «2026-12».
String nombreMes(String ym) {
  final m = int.tryParse(ym.length >= 7 ? ym.substring(5, 7) : '') ?? 0;
  return m < 1 || m > 12 ? ym : '${_meses[m - 1]} ${ym.substring(0, 4)}';
}

/// Título para mostrar: el trabajo; si no tiene, el cliente; si no, «Presupuesto sin título».
String tituloDe(Presupuesto p) {
  final t = (p.job['title'] ?? '').trim();
  if (t.isNotEmpty) return t;
  final c = (p.client['name'] ?? '').trim();
  return c.isNotEmpty ? 'Presupuesto para $c' : 'Presupuesto sin título';
}

String _monto(double v) => fmtMoney(v).isEmpty ? '\$0' : fmtMoney(v);

/// Lo que eligió el usuario en la lista (sobrevive a entrar y salir de un presupuesto).
class FiltroLista extends ChangeNotifier {
  String estado = 'todos';
  final buscar = TextEditingController();
  final focoBuscar = FocusNode(debugLabel: 'buscar');
  FiltroLista() {
    buscar.addListener(notifyListeners);
  }
  void ponerEstado(String e) {
    estado = estado == e ? 'todos' : e;
    notifyListeners();
  }

  /// Sin filtro ni búsqueda.
  void reiniciar() {
    estado = 'todos';
    buscar.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    buscar.dispose();
    focoBuscar.dispose();
    super.dispose();
  }
}

/// Acciones de un presupuesto (el ⋯ de la lista y el menú del editor).
Future<void> accionesDe(BuildContext ancla, BuildContext pantalla, Editor ed, Presupuesto x, {Offset? punto, required void Function(Presupuesto) alAbrir, bool enEditor = false}) async {
  final pc = !Platform.isAndroid;
  final a = await menuOpciones<String>(ancla, [
    if (!enEditor) const OpcionMenu('abrir', 'Abrir', icono: Ic.editar),
    const OpcionMenu('pdf', 'Descargar el PDF', icono: Ic.descargar),
    if (pc) const OpcionMenu('imprimir', 'Imprimir', icono: Ic.impresora),
    const OpcionMenu('estado', 'Cambiar el estado', icono: IcG.tag),
    const OpcionMenu('desde', 'Nuevo a partir de este', icono: Ic.copiar, ayuda: 'Mismo trabajo e ítems, otro cliente'),
    const OpcionMenu('json', 'Exportar su .json', icono: IcG.braces, ayuda: 'Solo este, en el formato del HTML'),
    const OpcionMenu('eliminar', 'Eliminar', icono: Ic.tacho, peligro: true, separador: true),
  ], titulo: tituloDe(x), punto: punto);
  if (a == null || !pantalla.mounted) return;
  switch (a) {
    case 'abrir':
      alAbrir(x);
    case 'pdf':
      await descargarPdf(pantalla, ed, x);
    case 'imprimir':
      await imprimir(pantalla, ed, x);
    case 'estado':
      if (!ancla.mounted) return;
      final e = await menuOpciones<String>(ancla, opcionesEstado(x.estado, Pal.de(ancla)), titulo: 'Estado del presupuesto', punto: punto);
      if (e != null) ed.cambiarEstado(x, e);
    case 'desde':
      alAbrir(ed.nuevoDesde(x));
    case 'json':
      await exportarJsonDe(pantalla, ed, x);
    case 'eliminar':
      eliminarConDeshacer(pantalla, ed, x);
  }
}

/// Elimina (a la papelera) con «Deshacer» en el aviso.
void eliminarConDeshacer(BuildContext pantalla, Editor ed, Presupuesto x) {
  final id = x.id;
  final tenia = x.tieneContenido;
  ed.eliminar(x);
  if (!tenia) return;
  avisoAccion(pantalla, 'Se fue a la papelera: ${tituloDe(x)}', 'Deshacer', () => ed.restaurar(id));
}

class ListaPresupuestos extends StatefulWidget {
  const ListaPresupuestos({super.key, required this.editor, required this.filtro, required this.alAbrir, required this.alNuevo});
  final Editor editor;
  final FiltroLista filtro;
  final void Function(Presupuesto) alAbrir;
  final VoidCallback alNuevo;

  @override
  State<ListaPresupuestos> createState() => _ListaPresupuestosState();
}

/// Un renglón de la lista ya armada (encabezados, tarjetas, filas...).
typedef _Pieza = Widget Function(BuildContext context);

class _ListaPresupuestosState extends State<ListaPresupuestos> {
  Editor get ed => widget.editor;
  FiltroLista get f => widget.filtro;
  final _scroll = ScrollController();
  // texto donde se busca, por presupuesto (se rehace solo si el presupuesto cambió)
  final _textos = <String, (int, String)>{};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String _texto(Presupuesto p) {
    final ya = _textos[p.id];
    if (ya != null && ya.$1 == p.modificado) return ya.$2;
    final t = normal([
      ...p.client.values,
      p.job['title'],
      p.job['description'],
      fechaLarga(p.job['date']),
      for (final i in p.items) i.desc,
      fmtMoney(p.total),
      p.total.toStringAsFixed(0),
      nombreEstado(p.estado),
    ].whereType<String>().join(' '));
    _textos[p.id] = (p.modificado, t);
    return t;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([ed, f]), builder: (c, _) => _armar(c));

  Widget _armar(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final pc = ancho >= 768;
    final todos = [...ed.lista]..sort((a, b) {
        final c = (b.job['date'] ?? '').compareTo(a.job['date'] ?? '');
        return c != 0 ? c : b.creado.compareTo(a.creado);
      });

    // ── números ──
    final cuenta = {for (final (k, _) in estados) k: 0};
    for (final x in todos) {
      cuenta[x.estado] = (cuenta[x.estado] ?? 0) + 1;
    }
    final mes = isoDia(DateTime.now()).substring(0, 7);
    final delMes = todos.where((x) => (x.job['date'] ?? '').startsWith(mes)).toList();
    double suma(Iterable<Presupuesto> l) => l.fold(0.0, (a, x) => a + x.total);
    final presupuestadoMes = delMes.where((x) => x.estado != 'rechazado');
    final aceptadoMes = delMes.where((x) => x.estado == 'aceptado' || x.estado == 'terminado');
    final enviados = todos.where((x) => x.estado == 'enviado');

    // ── filtro ──
    final palabras = normal(f.buscar.text).split(' ').where((w) => w.isNotEmpty).toList();
    final vista = todos.where((x) {
      if (f.estado != 'todos' && x.estado != f.estado) return false;
      if (palabras.isEmpty) return true;
      final t = _texto(x);
      return palabras.every(t.contains);
    }).toList();

    final piezas = <_Pieza>[];
    final margen = pc ? 32.0 : 16.0;

    if (todos.isEmpty) {
      return _Vacio(alNuevo: widget.alNuevo, editor: ed);
    }

    // tarjetas de resumen
    final tarjetas = [
      _Tarjeta(titulo: 'Presupuestado en ${_meses[DateTime.now().month - 1]}', valor: _monto(suma(presupuestadoMes)), detalle: '${presupuestadoMes.length} ${presupuestadoMes.length == 1 ? 'presupuesto' : 'presupuestos'}', icono: IcG.doc, color: p.azul),
      _Tarjeta(titulo: 'Aceptado en ${_meses[DateTime.now().month - 1]}', valor: _monto(suma(aceptadoMes)), detalle: '${aceptadoMes.length} ${aceptadoMes.length == 1 ? 'trabajo' : 'trabajos'}', icono: IcG.check, color: colorEstado('terminado', p)),
      _Tarjeta(titulo: 'Esperando respuesta', valor: '${enviados.length}', detalle: enviados.isEmpty ? 'Ninguno enviado' : _monto(suma(enviados)), icono: IcG.clock, color: colorEstado('enviado', p), activo: f.estado == 'enviado', onTap: () => f.ponerEstado('enviado')),
      _Tarjeta(titulo: 'Por mandar', valor: '${cuenta['borrador']}', detalle: 'Borradores', icono: Ic.lapiz, color: colorEstado('borrador', p), activo: f.estado == 'borrador', onTap: () => f.ponerEstado('borrador')),
    ];
    piezas.add((c) => Padding(
          padding: EdgeInsets.fromLTRB(0, pc ? 28 : 16, 0, pc ? 24 : 16),
          child: ancho >= 1000
              ? Row(children: [
                  for (final (i, t) in tarjetas.indexed) ...[if (i > 0) const SizedBox(width: 14), Expanded(child: t)],
                ])
              : Column(children: [
                  Row(children: [Expanded(child: tarjetas[0]), const SizedBox(width: 10), Expanded(child: tarjetas[1])]),
                  const SizedBox(height: 10),
                  Row(children: [Expanded(child: tarjetas[2]), const SizedBox(width: 10), Expanded(child: tarjetas[3])]),
                ]),
        ));

    // filtros + buscador
    // (Enter en el buscador abre el primero que coincide: buscar y abrir sin tocar el mouse)
    piezas.add((c) => _BarraFiltros(filtro: f, cuenta: cuenta, total: todos.length, pc: pc, ancho: ancho, alEnviar: () {
          if (vista.isNotEmpty) widget.alAbrir(vista.first);
        }));

    if (vista.isEmpty) {
      piezas.add((c) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Column(children: [
              Icono(IcG.search, size: 28, color: p.tenue),
              const SizedBox(height: 10),
              Text(palabras.isNotEmpty ? 'Nada coincide con «${f.buscar.text.trim()}»' : 'No hay presupuestos en «${nombreEstado(f.estado)}»', textAlign: TextAlign.center, style: ts(14, w: w6, c: p.suave)),
              const SizedBox(height: 12),
              Pulsable(
                onTap: f.reiniciar,
                builder: (c, h) => Text('Ver todos', style: ts(13, w: w7, c: p.azul, deco: h ? TextDecoration.underline : null)),
              ),
            ]),
          ));
    } else {
      // agrupados por mes
      final grupos = <String, List<Presupuesto>>{};
      for (final x in vista) {
        grupos.putIfAbsent((x.job['date'] ?? '').length >= 7 ? x.job['date']!.substring(0, 7) : '', () => []).add(x);
      }
      for (final g in grupos.entries) {
        final l = g.value;
        final pres = suma(l.where((x) => x.estado != 'rechazado'));
        final acep = suma(l.where((x) => x.estado == 'aceptado' || x.estado == 'terminado'));
        piezas.add((c) => _CabeceraMes(mes: g.key, cantidad: l.length, presupuestado: pres, aceptado: acep, pc: pc));
        for (final (i, x) in l.indexed) {
          final primero = i == 0, ultimo = i == l.length - 1;
          piezas.add((c) => pc
              ? _Fila(key: ValueKey(x.id), x: x, editor: ed, pantalla: context, primero: primero, ultimo: ultimo, alAbrir: widget.alAbrir)
              : _TarjetaCelular(key: ValueKey(x.id), x: x, editor: ed, pantalla: context, alAbrir: widget.alAbrir));
        }
      }
    }
    piezas.add((c) => SizedBox(height: pc ? 48 : 110));

    return Scrollbar(
      controller: _scroll,
      child: ListView.builder(
        key: const PageStorageKey('lista'),
        controller: _scroll,
        padding: EdgeInsets.symmetric(horizontal: margen),
        itemCount: piezas.length,
        itemBuilder: (c, i) => Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1180), child: piezas[i](c))),
      ),
    );
  }
}

/// Una de las 4 tarjetas de arriba.
class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.titulo, required this.valor, required this.detalle, required this.icono, required this.color, this.onTap, this.activo = false});
  final String titulo, valor, detalle;
  final List<String> icono;
  final Color color;
  final VoidCallback? onTap;
  final bool activo;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final pc = MediaQuery.sizeOf(context).width >= 768;
    Widget caja(bool h) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.all(pc ? 18 : 14),
          decoration: BoxDecoration(
            color: activo ? color.withValues(alpha: p.oscuro ? 0.12 : 0.07) : (h ? p.tarjetaHover : p.tarjeta),
            borderRadius: BorderRadius.circular(pc ? 18 : 16),
            border: Border.all(color: activo ? color.withValues(alpha: 0.5) : (p.oscuro ? Z.b(0.07) : Z.n(0.07))),
            boxShadow: pc ? null : sombraSm,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: EdgeInsets.all(pc ? 7 : 6),
                decoration: BoxDecoration(color: color.withValues(alpha: p.oscuro ? 0.15 : 0.10), borderRadius: BorderRadius.circular(9)),
                child: Icono(icono, size: pc ? 16 : 14, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(titulo, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(pc ? 12.5 : 11.5, w: w6, c: p.suave, h: 1.2))),
            ]),
            SizedBox(height: pc ? 12 : 10),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(valor, maxLines: 1, style: ts(pc ? 24 : 19, w: w8, c: p.fuerte, ls: -0.4))),
            const SizedBox(height: 2),
            Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(pc ? 12 : 11, c: p.suave)),
          ]),
        );
    if (onTap == null) return caja(false);
    return Pulsable(onTap: onTap, tooltip: activo ? 'Ver todos' : 'Ver solo estos', builder: (c, h) => caja(h));
  }
}

/// Filtros por estado y buscador.
class _BarraFiltros extends StatelessWidget {
  const _BarraFiltros({required this.filtro, required this.cuenta, required this.total, required this.pc, required this.ancho, required this.alEnviar});
  final FiltroLista filtro;
  final VoidCallback alEnviar;
  final Map<String, int> cuenta;
  final int total;
  final bool pc;
  final double ancho;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Widget chip(String k, String texto, int n, Color? color) {
      final on = filtro.estado == k;
      return Pulsable(
        onTap: () => filtro.ponerEstado(k),
        builder: (c, h) => AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(horizontal: pc ? 12 : 11, vertical: pc ? 7 : 8),
          decoration: BoxDecoration(
            color: on ? p.principal : (h ? p.hover : (p.oscuro ? Z.b(0.03) : Z.blanco)),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? p.principal : p.borde),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (color != null) ...[Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)), const SizedBox(width: 7)],
            Text(texto, style: ts(12.5, w: w7, c: on ? p.sobrePrincipal : p.medio)),
            const SizedBox(width: 6),
            Text('$n', style: ts(12, w: w6, c: on ? p.sobrePrincipal.withValues(alpha: 0.7) : p.tenue)),
          ]),
        ),
      );
    }

    final chips = [
      chip('todos', 'Todos', total, null),
      for (final (k, n) in estados) chip(k, n, cuenta[k] ?? 0, colorEstado(k, p)),
    ];
    final buscador = Campo(
      controller: filtro.buscar,
      focusNode: filtro.focoBuscar,
      hint: pc ? 'Buscar cliente, dirección, trabajo, monto…  (Ctrl+F)' : 'Buscar cliente, dirección, trabajo…',
      onSubmitted: (_) => alEnviar(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
      prefijo: Padding(padding: const EdgeInsets.only(left: 14), child: Icono(IcG.search, size: 17, color: p.tenue)),
      sufijo: ListenableBuilder(
        listenable: filtro.buscar,
        builder: (c, _) => filtro.buscar.text.isEmpty
            ? const SizedBox.shrink()
            : Padding(padding: const EdgeInsets.only(right: 4), child: BotonIcono(IcG.x, size: 16, padding: 6, radius: 8, tooltip: 'Borrar la búsqueda', onTap: filtro.buscar.clear)),
      ),
    );
    if (ancho >= 1180) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(child: Wrap(spacing: 8, runSpacing: 8, children: chips)),
          const SizedBox(width: 16),
          SizedBox(width: 380, child: buscador),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        buscador,
        const SizedBox(height: 12),
        // (celular: los filtros se deslizan de costado, en una sola fila)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [for (final (i, c) in chips.indexed) ...[if (i > 0) const SizedBox(width: 8), c]]),
        ),
      ]),
    );
  }
}

class _CabeceraMes extends StatelessWidget {
  const _CabeceraMes({required this.mes, required this.cantidad, required this.presupuestado, required this.aceptado, required this.pc});
  final String mes;
  final int cantidad;
  final double presupuestado, aceptado;
  final bool pc;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(pc ? 6 : 4, pc ? 26 : 22, pc ? 6 : 4, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(nombreMes(mes).toUpperCase(), style: ts(pc ? 12.5 : 12, w: w8, c: p.fuerte, ls: 1)),
        const SizedBox(width: 10),
        Text('$cantidad', style: ts(12, w: w6, c: p.tenue)),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: _monto(presupuestado), style: ts(12.5, w: w7, c: p.medio)),
              if (aceptado > 0) ...[
                TextSpan(text: pc ? '   ·   aceptado ' : '  ·  ', style: ts(12, c: p.tenue)),
                TextSpan(text: _monto(aceptado), style: ts(12.5, w: w7, c: colorEstado('terminado', p))),
              ],
            ]),
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ]),
    );
  }
}

String _cliente(Presupuesto x) => [x.client['name'], x.client['address']].map((s) => (s ?? '').trim()).where((s) => s.isNotEmpty).join('  ·  ');

/// PC: una fila de la tabla del mes.
class _Fila extends StatelessWidget {
  const _Fila({super.key, required this.x, required this.editor, required this.pantalla, required this.primero, required this.ultimo, required this.alAbrir});
  final Presupuesto x;
  final Editor editor;
  final BuildContext pantalla;
  final bool primero, ultimo;
  final void Function(Presupuesto) alAbrir;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final d = DateTime.tryParse(x.job['date'] ?? '');
    final radio = BorderRadius.vertical(top: Radius.circular(primero ? 16 : 0), bottom: Radius.circular(ultimo ? 16 : 0));
    final linea = _cliente(x);
    final ancho = MediaQuery.sizeOf(context).width;
    final borde = p.oscuro ? Z.b(0.07) : Z.n(0.07);
    return GestureDetector(
      onSecondaryTapUp: (e) => accionesDe(context, pantalla, editor, x, punto: e.globalPosition, alAbrir: alAbrir),
      child: Pulsable(
        onTap: () => alAbrir(x),
        builder: (c, h) => AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          // (los bordes visibles son todos del MISMO color: Flutter no dibuja esquinas redondeadas
          // con bordes de distintos colores; la línea entre filas va adentro, aparte)
          decoration: BoxDecoration(
            color: h ? p.tarjetaHover : p.tarjeta,
            borderRadius: radio,
            border: Border(
              left: BorderSide(color: borde),
              right: BorderSide(color: borde),
              top: primero ? BorderSide(color: borde) : BorderSide.none,
              bottom: ultimo ? BorderSide(color: borde) : BorderSide.none,
            ),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!primero) Container(height: 1, margin: const EdgeInsets.only(left: 78, right: 16), color: p.bordeLinea),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 10, 12),
              child: Row(children: [
            // fecha
            SizedBox(
              width: 46,
              child: Column(children: [
                Text(d == null ? '—' : d.day.toString().padLeft(2, '0'), style: ts(18, w: w8, c: p.fuerte, h: 1.1)),
                Text(d == null ? '' : _dias[d.weekday - 1], style: ts(11, w: w6, c: p.tenue)),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tituloDe(x), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, w: w7, c: (x.job['title'] ?? '').trim().isEmpty ? p.suave : p.fuerte)),
                if (linea.isNotEmpty) ...[const SizedBox(height: 2), Text(linea, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.suave))],
              ]),
            ),
            const SizedBox(width: 12),
            SizedBox(width: 128, child: Align(alignment: Alignment.centerLeft, child: ChipEstado(x.estado, alCambiar: (e) => editor.cambiarEstado(x, e)))),
            if (ancho >= 1000) SizedBox(width: 34, child: x.pdf > 0 ? Tooltip(message: 'Ya se descargó el PDF', child: Icono(IcG.doc, size: 16, color: p.tenue)) : null),
            SizedBox(
              width: 132,
              child: Text(_monto(x.total), textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, w: w7, c: x.estado == 'rechazado' ? p.tenue : p.fuerte, deco: x.estado == 'rechazado' ? TextDecoration.lineThrough : null)),
            ),
            const SizedBox(width: 6),
            Builder(builder: (ancla) => BotonIcono(const ['M5 12h.01M12 12h.01M19 12h.01'], size: 20, padding: 8, radius: 10, tooltip: 'Más acciones', onTap: () => accionesDe(ancla, pantalla, editor, x, alAbrir: alAbrir))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Celular: una tarjeta por presupuesto.
class _TarjetaCelular extends StatelessWidget {
  const _TarjetaCelular({super.key, required this.x, required this.editor, required this.pantalla, required this.alAbrir});
  final Presupuesto x;
  final Editor editor;
  final BuildContext pantalla;
  final void Function(Presupuesto) alAbrir;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final linea = _cliente(x);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onLongPress: () => accionesDe(context, pantalla, editor, x, alAbrir: alAbrir),
        child: Pulsable(
          onTap: () => alAbrir(x),
          builder: (c, h) => AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
            decoration: BoxDecoration(color: h ? p.tarjetaHover : p.tarjeta, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.oscuro ? Z.b(0.07) : Z.n(0.07)), boxShadow: sombraSm),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(tituloDe(x), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(15, w: w7, c: (x.job['title'] ?? '').trim().isEmpty ? p.suave : p.fuerte, h: 1.25))),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(_monto(x.total), style: ts(15, w: w8, c: x.estado == 'rechazado' ? p.tenue : p.fuerte, deco: x.estado == 'rechazado' ? TextDecoration.lineThrough : null)),
                ),
              ]),
              if (linea.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3, right: 8), child: Text(linea, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.suave))),
              const SizedBox(height: 8),
              Row(children: [
                ChipEstado(x.estado, chica: true, alCambiar: (e) => editor.cambiarEstado(x, e)),
                const SizedBox(width: 10),
                Text(fechaLarga(x.job['date']), style: ts(12, w: w5, c: p.tenue)),
                if (x.pdf > 0) ...[const SizedBox(width: 8), Icono(IcG.doc, size: 14, color: p.tenue)],
                const Spacer(),
                Builder(builder: (ancla) => BotonIcono(const ['M5 12h.01M12 12h.01M19 12h.01'], size: 22, padding: 8, radius: 10, tooltip: 'Más acciones', onTap: () => accionesDe(ancla, pantalla, editor, x, alAbrir: alAbrir))),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// La primera vez (no hay ningún presupuesto): bienvenida con los dos caminos.
class _Vacio extends StatelessWidget {
  const _Vacio({required this.alNuevo, required this.editor});
  final VoidCallback alNuevo;
  final Editor editor;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final papelera = editor.enPapelera;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 500),
          padding: const EdgeInsets.fromLTRB(28, 34, 28, 28),
          decoration: BoxDecoration(color: p.tarjeta, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.oscuro ? Z.b(0.07) : Z.n(0.07)), boxShadow: sombraSm),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF27272A), Color(0xFF000000)]),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0x803F3F46)),
                boxShadow: sombraMd,
              ),
              alignment: Alignment.center,
              child: const Logo(size: 44),
            ),
            const SizedBox(height: 22),
            Text('Todavía no hay presupuestos', textAlign: TextAlign.center, style: ts(21, w: w7, c: p.fuerte)),
            const SizedBox(height: 8),
            Text(
              'Todos quedan guardados acá adentro, solos. Empezá uno nuevo, o traé tu respaldo .json (o varios .json a la vez).',
              textAlign: TextAlign.center,
              style: ts(14, c: p.suave, h: 1.5),
            ),
            const SizedBox(height: 26),
            BotonCaja('Nuevo presupuesto', icono: Ic.mas, grande: true, expandir: true, onTap: alNuevo),
            const SizedBox(height: 10),
            BotonCaja('Importar .json', icono: Ic.subir, tipo: 'secundario', expandir: true, onTap: () => importar(context, editor)),
            if (papelera > 0) ...[
              const SizedBox(height: 18),
              Text('Hay $papelera en la papelera (menú de las tres rayitas, «Papelera»).', style: ts(12.5, c: p.tenue)),
            ],
          ]),
        ),
      ),
    );
  }
}
