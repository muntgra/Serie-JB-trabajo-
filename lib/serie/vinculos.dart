// ═══════════════════════════════════════════════════════════════════════════════════════════════
//  VÍNCULOS ENTRE SECCIONES (dic 2026, pedido de Javier: «que en esa ventanita haya una forma de
//  que te lleve directamente a esa jornada»)
//
//  Cuando la APP une dos cosas de secciones distintas, cada una muestra un bloque «Relacionado»
//  con botones que llevan directo a la otra:
//
//    Ingreso en Gastos  ──(«Anotar en Gastos» de un aviso)──►  Jornada de Trabajo
//    Jornada de Trabajo ──(«Anotar en Trabajo» de un presupuesto aceptado)──►  Presupuesto
//    Jornada de Trabajo ──(«Lo hice → Anotar en Trabajo» del Calendario)──►  Hecho del Calendario
//
//  y al revés: la jornada muestra su ingreso en Gastos, el presupuesto su jornada (y el ingreso de
//  esa jornada), el hecho del Calendario su jornada.
//
//  SOLO los vínculos que la app guardó al unirlas (nunca adivinados por parecido), en los datos de
//  siempre, así viajan con la sincronización y con los respaldos .json:
//    · movimiento de Gastos:  'jr'          = id de la jornada            (desde 2026; el ingreso)
//                             'jg'          = id de la jornada            (dic 2026; el gasto de la jornada)
//    · jornada de Trabajo:    'presupuesto' = id del presupuesto          (dic 2026)
//                             'hecho'       = id del hecho del Calendario (dic 2026)
//  Si la otra punta se borró, el botón simplemente no aparece. Fuera de Serie JB (pruebas de cada
//  sección sola) no hay bloque: [vinculosSerie] es null.
// ═══════════════════════════════════════════════════════════════════════════════════════════════
import 'package:flutter/material.dart';

import '../calendario/datos/agenda.dart' as ca;
import '../gastos/datos/gastos.dart';
import '../presupuestos/datos/editor.dart';
import '../presupuestos/datos/presupuesto.dart';
import '../trabajo/datos/registro.dart';

/// Las claves que guarda una jornada (las conserva el formulario de Trabajo al editarla).
const clavesVinculoJornada = ['presupuesto', 'hecho'];

enum TipoVinculo { jornada, movimiento, presupuesto, hecho }

class Vinculo {
  const Vinculo(this.tipo, this.id, this.titulo, this.detalle);
  final TipoVinculo tipo;
  final String id;
  final String titulo, detalle;
}

/// Los vínculos de Serie JB (lo arma el marco; null fuera de Serie JB).
VinculosSerie? vinculosSerie;

class VinculosSerie {
  VinculosSerie({required this.registro, required this.gastos, required this.editor, this.agenda, required this.ir});
  final Registro registro;
  final Gastos gastos;
  final Editor editor;
  final ca.Agenda? agenda;

  /// Lleva a la otra punta (va a esa sección y la abre). Lo pone el marco.
  final void Function(Vinculo v) ir;

  /// Para que los bloques se actualicen si cambia algo en cualquier sección.
  Listenable get cambios => Listenable.merge([registro, gastos, editor, if (agenda != null) agenda]);

  // ── Qué hay en cada punta ──

  Vinculo? _jornada(String? id) {
    final j = id == null ? null : registro.jornadas[id];
    if (j == null) return null;
    final lugar = '${j['location'] ?? ''}'.trim();
    final altura = '${j['altura'] ?? ''}'.trim();
    final donde = lugar.isEmpty || lugar == 'Lugar sin especificar' ? 'Lugar sin especificar' : '$lugar${altura.isEmpty ? '' : ' $altura'}';
    return Vinculo(TipoVinculo.jornada, id!, 'Jornada del ${_dia(j['date'])}', [
      '${j['profile'] ?? ''}'.trim(),
      donde,
      if (Registro.ingreso(j) > 0) _plata(Registro.ingreso(j)),
    ].where((x) => x.isNotEmpty).join(' · '));
  }

  Vinculo _movimiento(Map<String, dynamic> e) {
    final ingreso = e['k'] == 'i';
    final hr = '${e['hr'] ?? ''}';
    return Vinculo(TipoVinculo.movimiento, '${e['id']}', '${ingreso ? 'Ingreso' : 'Gasto'} en Gastos', [
      _plata(Gastos.monto(e)),
      // (con la hora: así se ve enseguida cuándo quedó anotado el cobro)
      '${_dia(e['d'])}${hr.isEmpty ? '' : ' $hr'}',
      '${gastos.catOf('${e['k']}', e['c'])['name'] ?? ''}'.trim(),
    ].where((x) => x.isNotEmpty).join(' · '));
  }

  Vinculo? _presupuesto(String? id) {
    if (id == null) return null;
    for (final x in editor.lista) {
      if (x.id != id) continue;
      final t = '${x.job['title'] ?? ''}'.trim();
      final cliente = '${x.client['name'] ?? ''}'.trim();
      return Vinculo(TipoVinculo.presupuesto, id, t.isEmpty ? 'Presupuesto' : 'Presupuesto «$t»', [
        nombreEstado(x.estado),
        if (cliente.isNotEmpty) cliente,
        if (x.total > 0) _plata(x.total.round()),
      ].join(' · '));
    }
    return null;
  }

  Vinculo? _hecho(String? id) {
    final a = agenda;
    if (id == null || a == null) return null;
    for (final h in a.hechos) {
      if (h.id != id) continue;
      return Vinculo(TipoVinculo.hecho, id, 'Hecho en el Calendario', [h.titulo, _dia(h.fecha), if (h.cobro > 0) _plata(h.cobro)].where((x) => x.isNotEmpty).join(' · '));
    }
    return null;
  }

  Iterable<Map<String, dynamic>> _movimientosDe(String jornada) => gastos.entries.where((e) => e['jr'] == jornada || e['jg'] == jornada);
  Iterable<String> _jornadasCon(String clave, String id) => [for (final j in registro.jornadas.values) if (j[clave] == id) '${j['id']}'];

  // ── Lo relacionado con cada cosa ──

  /// Una jornada de Trabajo: su presupuesto, su ingreso en Gastos y su hecho del Calendario.
  List<Vinculo> deJornada(String? id) {
    final j = id == null ? null : registro.jornadas[id];
    if (j == null) return const [];
    final p = _presupuesto(_texto(j['presupuesto'])), h = _hecho(_texto(j['hecho']));
    return [
      if (p != null) p,
      for (final e in _movimientosDe(id!)) _movimiento(e),
      if (h != null) h,
    ];
  }

  /// Un movimiento de Gastos: la jornada que lo generó (y el presupuesto de esa jornada).
  List<Vinculo> deMovimiento(String? id) {
    final e = id == null ? null : gastos.entries.where((x) => x['id'] == id).firstOrNull;
    final jr = e == null ? null : (_texto(e['jr']) ?? _texto(e['jg']));
    final j = _jornada(jr);
    if (j == null) return const [];
    final p = _presupuesto(_texto(registro.jornadas[jr]?['presupuesto']));
    return [j, if (p != null) p];
  }

  /// Un presupuesto: sus jornadas y lo que se anotó en Gastos por ellas.
  List<Vinculo> dePresupuesto(String? id) {
    if (id == null) return const [];
    final js = _jornadasCon('presupuesto', id);
    return [
      for (final j in js) ...[_jornada(j)].whereType<Vinculo>(),
      for (final j in js)
        for (final e in _movimientosDe(j)) _movimiento(e),
    ];
  }

  /// Un hecho del Calendario: su jornada en Trabajo.
  List<Vinculo> deHecho(String? id) => id == null ? const [] : [for (final j in _jornadasCon('hecho', id)) ...[_jornada(j)].whereType<Vinculo>()];

  static String? _texto(Object? v) => v is String && v.isNotEmpty ? v : null;
  static String _dia(Object? iso) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch('${iso ?? ''}');
    return m == null ? '' : '${m.group(3)}/${m.group(2)}/${m.group(1)}';
  }

  static String _plata(num n) => '\$${n.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';
}

/// El bloque «Relacionado» (va arriba en la ventana del movimiento, el formulario de la jornada y
/// el presupuesto). Toma los colores del tema de la sección donde está. Se actualiza solo.
class BloqueVinculos extends StatelessWidget {
  const BloqueVinculos({super.key, required this.de, this.antes, this.espacioArriba = 0, this.espacioAbajo = 0});

  /// Cómo calcular los vínculos (se vuelve a llamar si cambia algo).
  final List<Vinculo> Function(VinculosSerie v) de;

  /// Algo que hacer antes de ir (p. ej. cerrar la ventana donde está el bloque).
  final VoidCallback? antes;

  /// Espacio alrededor (solo cuando hay algo que mostrar; si no, no ocupa nada).
  final double espacioArriba, espacioAbajo;

  @override
  Widget build(BuildContext context) {
    final vs = vinculosSerie;
    if (vs == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: vs.cambios,
      builder: (context, _) {
        final l = de(vs);
        if (l.isEmpty) return const SizedBox.shrink();
        final oscuro = Theme.of(context).brightness == Brightness.dark;
        final azul = oscuro ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
        final borde = oscuro ? const Color(0x3360A5FA) : const Color(0xFFBFDBFE);
        final fondo = oscuro ? const Color(0x143B82F6) : const Color(0xFFEFF6FF);
        final fuerte = oscuro ? const Color(0xFFF4F4F5) : const Color(0xFF18181B);
        final tenue = oscuro ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
        return Container(
          key: const ValueKey('vinculos'),
          margin: EdgeInsets.only(top: espacioArriba, bottom: espacioAbajo),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(16), border: Border.all(color: borde)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(Icons.link_rounded, size: 17, color: azul),
              const SizedBox(width: 6),
              Text('RELACIONADO', style: TextStyle(fontFamily: 'Inter', fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: azul)),
            ]),
            const SizedBox(height: 8),
            for (final v in l)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      antes?.call();
                      vs.ir(v);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Row(children: [
                        Icon(_icono(v.tipo), size: 20, color: azul),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(v.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w700, color: fuerte)),
                            if (v.detalle.isNotEmpty) Text(v.detalle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Inter', fontSize: 12.5, color: tenue)),
                          ]),
                        ),
                        const SizedBox(width: 8),
                        Text(_ir(v.tipo), style: TextStyle(fontFamily: 'Inter', fontSize: 12.5, fontWeight: FontWeight.w700, color: azul)),
                        Icon(Icons.chevron_right_rounded, size: 20, color: azul),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        );
      },
    );
  }

  static IconData _icono(TipoVinculo t) => switch (t) {
        TipoVinculo.jornada => Icons.work_outline_rounded,
        TipoVinculo.movimiento => Icons.account_balance_wallet_outlined,
        TipoVinculo.presupuesto => Icons.request_quote_outlined,
        TipoVinculo.hecho => Icons.event_available_rounded,
      };

  static String _ir(TipoVinculo t) => switch (t) {
        TipoVinculo.jornada => 'Ver en Trabajo',
        TipoVinculo.movimiento => 'Ver en Gastos',
        TipoVinculo.presupuesto => 'Ver presupuesto',
        TipoVinculo.hecho => 'Ver en Calendario',
      };
}
