// =====================================================================================
//  PAPELERA GENERAL DE SERIE JB (dic 2026)
// =====================================================================================
//  Un solo lugar para ver TODO lo borrado en las cuatro secciones (pantalla general →
//  «Compartido por las tres» → Papelera). Cada sección sigue teniendo su papelera de siempre
//  (y sus datos no cambian): esto solo la JUNTA y la ordena por cuándo se borró, con la marca de
//  la sección de cada cosa:
//    · Registro de Trabajo → jornadas  (Registro.papelera / restaurarBorrado / borrarDefinitivo)
//    · Registro de Gastos  → movimientos (Gastos.papelera / restaurarBorrado / borrarDefinitivo)
//    · Presupuestos        → presupuestos (Editor.papelera / restaurar / eliminarDefinitivo)
//    · Calendario JB       → lo de la agenda (Agenda.papelera / restaurar / borrarDefinitivo)
//  Se puede filtrar por sección, RESTAURAR (vuelve tal cual estaba; si están sincronizados,
//  vuelve también en el otro aparato) o BORRAR PARA SIEMPRE (pregunta antes). Lo borrado hace más
//  de 180 días se va solo, como en cada sección.
// =====================================================================================

import 'package:flutter/material.dart';

import '../calendario/datos/agenda.dart' as ca;
import '../gastos/datos/gastos.dart';
import '../presupuestos/datos/editor.dart';
import '../presupuestos/ui/estilo.dart' show abrirVentana;
import '../presupuestos/ui/iconos.dart' show Icono, IcG;
import '../trabajo/datos/registro.dart';
import 'cambiar.dart';
import 'detalle_aviso.dart' show plataAviso;
import 'inicio_serie.dart' show PalSerie, fechaCorta;
import 'secciones.dart';

/// Una cosa borrada, de cualquier sección.
class Borrado {
  Borrado({required this.seccion, required this.hora, required this.titulo, required this.detalle, required this.restaurar, required this.borrar});
  final Seccion seccion;
  /// Cuándo se borró (ms).
  final int hora;
  final String titulo, detalle;
  final VoidCallback restaurar, borrar;
}

/// Todo lo que está en las tres papeleras, lo borrado más recientemente primero.
List<Borrado> papeleraGeneral(Registro r, Gastos g, Editor e, [ca.Agenda? a]) {
  final l = <Borrado>[];
  String t(Object? x) => '${x ?? ''}'.trim();
  for (final (clave, hora, j) in r.papelera()) {
    final lugar = [t(j['location']), t(j['altura'])].where((x) => x.isNotEmpty).join(' ');
    final cobro = (j['income'] as num?)?.round() ?? 0;
    l.add(Borrado(
      seccion: Seccion.trabajo,
      hora: hora,
      titulo: 'Jornada del ${fechaCorta(t(j['date']))}${t(j['profile']).isEmpty ? '' : ' · ${t(j['profile'])}'}',
      detalle: [if (lugar.isNotEmpty) lugar, if (t(j['contact']).isNotEmpty) t(j['contact']), if (j['noCharge'] == true) 'sin cargo' else if (cobro > 0) plataAviso(cobro)].join(' · '),
      restaurar: () => r.restaurarBorrado(clave),
      borrar: () => r.borrarDefinitivo(clave),
    ));
  }
  for (final (clave, hora, m) in g.papelera()) {
    final ingreso = m['k'] == 'i';
    final lista = ingreso ? g.srcs : g.cats;
    final cat = t(lista.where((c) => c['id'] == m['c']).firstOrNull?['name']);
    final texto = t(m['t']).split('\n').first;
    l.add(Borrado(
      seccion: Seccion.gastos,
      hora: hora,
      titulo: '${ingreso ? 'Ingreso' : 'Gasto'} de ${plataAviso(((m['a'] as num?) ?? 0).round())}',
      detalle: [fechaCorta(t(m['d'])), if (cat.isNotEmpty) cat, if (texto.isNotEmpty) texto].join(' · '),
      restaurar: () => g.restaurarBorrado(clave),
      borrar: () => g.borrarDefinitivo(clave),
    ));
  }
  for (final x in e.papelera) {
    final p = x.p;
    final titulo = t(p.job['title']);
    l.add(Borrado(
      seccion: Seccion.presupuestos,
      hora: x.eliminado,
      titulo: titulo.isEmpty ? 'Presupuesto sin título' : 'Presupuesto «$titulo»',
      detalle: [if (t(p.client['name']).isNotEmpty) t(p.client['name']), if (t(p.client['address']).isNotEmpty) t(p.client['address']), if (p.total.round() > 0) plataAviso(p.total.round())].join(' · '),
      restaurar: () => e.restaurar(p.id),
      borrar: () => e.eliminarDefinitivo(p.id),
    ));
  }
  if (a != null) {
    for (final (clave, hora, ev) in a.papelera()) {
      l.add(Borrado(
        seccion: Seccion.calendario,
        hora: hora,
        titulo: ev.titulo.isEmpty ? 'Algo del calendario' : '«${ev.titulo}»',
        detalle: [fechaCorta(ev.fecha), if (!ev.todoElDia && ev.horaInicio.isNotEmpty) ev.horaInicio, if (ev.contacto.isNotEmpty) ev.contacto, if (ev.importe > 0) plataAviso(ev.importe)].join(' · '),
        restaurar: () => a.restaurar(clave),
        borrar: () => a.borrarDefinitivo(clave),
      ));
    }
  }
  l.sort((x, y) => y.hora.compareTo(x.hora));
  return l;
}

/// «hace 3 horas», «ayer», «hace 12 días»
String haceCuanto(int ms, [DateTime? ahora]) {
  final d = (ahora ?? DateTime.now()).difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 1) return 'recién';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  if (d.inHours < 24) return 'hace ${d.inHours} ${d.inHours == 1 ? 'hora' : 'horas'}';
  if (d.inDays == 1) return 'ayer';
  return 'hace ${d.inDays} días';
}

Future<void> abrirPapeleraSerie(BuildContext context, Registro r, Gastos g, Editor e, [ca.Agenda? a]) =>
    abrirVentana<void>(context, cerrarAfuera: true, builder: (c) => _VentanaPapelera(r: r, g: g, e: e, a: a));

class _VentanaPapelera extends StatefulWidget {
  const _VentanaPapelera({required this.r, required this.g, required this.e, this.a});
  final Registro r;
  final Gastos g;
  final Editor e;
  final ca.Agenda? a;
  @override
  State<_VentanaPapelera> createState() => _VentanaPapeleraState();
}

class _VentanaPapeleraState extends State<_VentanaPapelera> {
  /// null = todas las secciones.
  Seccion? _filtro;

  TextStyle _ts(double s, {FontWeight w = FontWeight.w400, Color? c, double h = 1.35}) => TextStyle(fontFamily: 'Inter', fontSize: s, fontWeight: w, color: c, height: h, decoration: TextDecoration.none);

  Future<bool> _confirmar(String titulo, String texto, String boton) async {
    final p = PalSerie.de(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: p.tarjeta,
        title: Text(titulo, style: _ts(17, w: FontWeight.w800, c: p.fuerte)),
        content: Text(texto, style: _ts(14, c: p.suave, h: 1.45)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)), onPressed: () => Navigator.pop(d, true), child: Text(boton)),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final angosto = MediaQuery.sizeOf(context).width < 640;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.r, widget.g, widget.e, ?widget.a]),
      builder: (c, _) {
        final todo = papeleraGeneral(widget.r, widget.g, widget.e, widget.a);
        int n(Seccion s) => todo.where((b) => b.seccion == s).length;
        final lista = _filtro == null ? todo : todo.where((b) => b.seccion == _filtro).toList();
        Widget chip(Seccion? s, String texto, int cuantos) {
          final on = _filtro == s;
          return ChoiceChip(
            selected: on,
            showCheckmark: false,
            avatar: s == null ? null : IconoSeccion(s, size: 18),
            label: Text('$texto · $cuantos', style: _ts(12.5, w: on ? FontWeight.w700 : FontWeight.w500, c: on ? Colors.white : p.suave)),
            selectedColor: const Color(0xFF2563EB),
            backgroundColor: p.tarjeta,
            side: BorderSide(color: on ? Colors.transparent : p.borde),
            onSelected: (_) => setState(() => _filtro = s),
          );
        }

        return Material(
          type: MaterialType.transparency,
          child: Container(
            constraints: BoxConstraints(maxWidth: 760, maxHeight: MediaQuery.sizeOf(context).height * 0.86),
            decoration: BoxDecoration(
              color: p.fondo,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: p.borde),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: p.oscuro ? 0.5 : 0.18), blurRadius: 40, offset: const Offset(0, 16))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 10, 6),
                child: Row(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: const Color(0xFFEF4444).withValues(alpha: p.oscuro ? 0.16 : 0.1), borderRadius: BorderRadius.circular(12)),
                    child: const Center(child: Icono(IcG.trash, size: 20, color: Color(0xFFEF4444))),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Papelera general', style: _ts(18, w: FontWeight.w800, c: p.fuerte)),
                      Text('Lo borrado en todas las secciones (últimos 180 días)', maxLines: 2, style: _ts(12.5, c: p.tenue)),
                    ]),
                  ),
                  IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: Icon(Icons.close_rounded, color: p.tenue), tooltip: 'Cerrar'),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  chip(null, 'Todo', todo.length),
                  chip(Seccion.trabajo, angosto ? 'Trabajo' : 'Registro de Trabajo', n(Seccion.trabajo)),
                  chip(Seccion.gastos, angosto ? 'Gastos' : 'Registro de Gastos', n(Seccion.gastos)),
                  chip(Seccion.presupuestos, 'Presupuestos', n(Seccion.presupuestos)),
                  if (widget.a != null) chip(Seccion.calendario, 'Calendario', n(Seccion.calendario)),
                ]),
              ),
              Container(height: 1, color: p.borde),
              Flexible(
                child: lista.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
                        child: Text(_filtro == null ? 'La papelera está vacía.' : 'No hay nada borrado en ${_filtro!.nombre}.', textAlign: TextAlign.center, style: _ts(14, c: p.tenue)),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: lista.length,
                        separatorBuilder: (_, __) => Container(height: 1, color: p.borde, margin: const EdgeInsets.only(left: 62)),
                        itemBuilder: (c, i) => _Fila(
                          b: lista[i],
                          angosto: angosto,
                          alBorrar: () async {
                            if (await _confirmar('¿Borrar para siempre?', '«${lista[i].titulo}» se borra del todo (de ${lista[i].seccion.nombre}). No se puede deshacer.', 'Borrar para siempre')) lista[i].borrar();
                          },
                        ),
                      ),
              ),
              if (lista.isNotEmpty) ...[
                Container(height: 1, color: p.borde),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(children: [
                    Expanded(child: Text('Restaurar devuelve cada cosa a su sección, tal cual estaba.', style: _ts(12, c: p.tenue))),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: const Color(0xFFDC2626)),
                      onPressed: () async {
                        final cuantos = lista.length;
                        final donde = _filtro == null ? 'de todas las secciones' : 'de ${_filtro!.nombre}';
                        if (!await _confirmar('¿Vaciar la papelera?', 'Se borran para siempre $cuantos ${cuantos == 1 ? 'cosa' : 'cosas'} $donde. No se puede deshacer.', 'Vaciar')) return;
                        if (_filtro == null || _filtro == Seccion.trabajo) widget.r.vaciarPapelera();
                        if (_filtro == null || _filtro == Seccion.gastos) widget.g.vaciarPapelera();
                        if (_filtro == null || _filtro == Seccion.presupuestos) widget.e.vaciarPapelera();
                        if (_filtro == null || _filtro == Seccion.calendario) widget.a?.vaciarPapelera();
                      },
                      icon: const Icon(Icons.delete_forever_rounded, size: 18),
                      label: Text(_filtro == null ? 'Vaciar todo' : 'Vaciar esta sección'),
                    ),
                  ]),
                ),
              ],
            ]),
          ),
        );
      },
    );
  }
}

class _Fila extends StatefulWidget {
  const _Fila({required this.b, required this.angosto, required this.alBorrar});
  final Borrado b;
  final bool angosto;
  final VoidCallback alBorrar;
  @override
  State<_Fila> createState() => _FilaState();
}

class _FilaState extends State<_Fila> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final b = widget.b;
    TextStyle ts(double s, {FontWeight w = FontWeight.w400, Color? c}) => TextStyle(fontFamily: 'Inter', fontSize: s, fontWeight: w, color: c, height: 1.35);
    final color = switch (b.seccion) { Seccion.trabajo => const Color(0xFF3B82F6), Seccion.gastos => const Color(0xFF10B981), Seccion.calendario => const Color(0xFF0EA5E9), _ => const Color(0xFFF59E0B) };
    final acciones = Row(mainAxisSize: MainAxisSize.min, children: [
      TextButton.icon(onPressed: b.restaurar, icon: const Icon(Icons.restore_rounded, size: 18), label: const Text('Restaurar')),
      IconButton(onPressed: widget.alBorrar, tooltip: 'Borrar para siempre', icon: Icon(Icons.delete_forever_rounded, size: 20, color: p.tenue)),
    ]);
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        color: _h ? p.tarjetaHover : Colors.transparent,
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          IconoSeccion(b.seccion, size: 32),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(color: color.withValues(alpha: p.oscuro ? 0.18 : 0.1), borderRadius: BorderRadius.circular(6)),
                  child: Text(b.seccion.corto.toUpperCase(), style: ts(10, w: FontWeight.w800, c: color)),
                ),
                const SizedBox(width: 8),
                Text(haceCuanto(b.hora), style: ts(11.5, c: p.tenue)),
              ]),
              const SizedBox(height: 3),
              Text(b.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: FontWeight.w700, c: p.fuerte)),
              if (b.detalle.isNotEmpty) Text(b.detalle, maxLines: widget.angosto ? 2 : 1, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.tenue)),
              if (widget.angosto) Align(alignment: Alignment.centerRight, child: acciones),
            ]),
          ),
          if (!widget.angosto) acciones,
        ]),
      ),
    );
  }
}
