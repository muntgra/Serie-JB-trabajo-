// =====================================================================================
//  PAPELERA (☰ → Papelera) — la misma idea que la del Registro de Trabajo JB
// =====================================================================================
//  Los movimientos borrados (en este aparato o en el otro, si están sincronizados) de los
//  últimos 180 días, el más reciente primero. Cada uno se abre para ver todo lo que tenía y se
//  puede RESTAURAR (vuelve tal cual, también al otro aparato) o BORRAR DEFINITIVAMENTE (se va
//  para siempre de los dos). Abajo, «Vaciar papelera».
//  La lógica está en Gastos (papelera, restaurarBorrado, borrarDefinitivo, vaciarPapelera).
// =====================================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/gastos.dart';
import '../datos/util.dart';
import 'desc_vista.dart';
import 'estilo.dart';
import 'iconos.dart';
import '../../serie/movimiento.dart';

Future<void> abrirPapelera(BuildContext context, Gastos s) => abrirVentana<void>(context, cerrarAfuera: true, builder: (c) => _Papelera(s: s));

class _Papelera extends StatefulWidget {
  const _Papelera({required this.s});
  final Gastos s;
  @override
  State<_Papelera> createState() => _PapeleraState();
}

class _PapeleraState extends State<_Papelera> {
  final _abiertas = <String>{};

  @override
  void initState() {
    super.initState();
    widget.s.addListener(_cambio); // (lo que llega de la sincronización se ve al momento)
  }

  @override
  void dispose() {
    widget.s.removeListener(_cambio);
    super.dispose();
  }

  void _cambio() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final s = widget.s;
    final lista = s.papelera();
    String cuantos(int n) => '$n ${n == 1 ? 'movimiento' : 'movimientos'}';
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).pop()},
      child: MarcoVentana(
        titulo: 'Papelera',
        icono: Ic.tacho,
        colorIcono: p.rojo,
        ancho: 600,
        cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Movimientos borrados en los últimos ${Gastos.diasBorrados} días. Tocá uno para ver todo lo que tenía.', style: ts(13, c: p.suave, h: 1.4)),
          const SizedBox(height: 16),
          if (lista.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 28), child: Center(child: Text('La papelera está vacía.', style: ts(14, c: p.tenue))))
          else
            for (final (clave, hora, m) in lista)
              _Item(
                s: s,
                mov: m,
                hora: hora,
                abierta: _abiertas.contains(clave),
                alAlternar: () => setState(() => _abiertas.contains(clave) ? _abiertas.remove(clave) : _abiertas.add(clave)),
                alRestaurar: () {
                  if (s.restaurarBorrado(clave)) aviso(context, m['k'] == 'g' ? 'Gasto restaurado' : 'Ingreso restaurado');
                },
                alBorrar: () async {
                  if (!await confirmar(context, 'Borrar definitivamente', 'Este movimiento se borra para siempre, también del otro aparato si están sincronizados. No se puede deshacer.')) return;
                  s.borrarDefinitivo(clave);
                },
              ),
        ]),
        pie: lista.isEmpty
            ? null
            : Row(children: [
                Expanded(child: Text(cuantos(lista.length), style: ts(13, w: w6, c: p.suave))),
                BotonCaja('Vaciar papelera', tipo: 'rojo', icono: Ic.tacho, onTap: () async {
                  if (!await confirmar(context, 'Vaciar la papelera', 'Se ${lista.length == 1 ? 'borra para siempre 1 movimiento' : 'borran para siempre ${cuantos(lista.length)}'}, también del otro aparato si están sincronizados. No se puede deshacer.')) return;
                  s.vaciarPapelera();
                }),
              ]),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.s, required this.mov, required this.hora, required this.abierta, required this.alAlternar, required this.alRestaurar, required this.alBorrar});
  final Gastos s;
  final Mov mov;
  final int hora;
  final bool abierta;
  final VoidCallback alAlternar, alRestaurar, alBorrar;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final chico = MediaQuery.sizeOf(context).width < 600;
    final k = mov['k'] as String;
    final c = s.catOf(k, mov['c']);
    final f = parseISO('${mov['d']}');
    final fecha = f == null ? '${mov['d']}' : '${dias[diaSemana(f)]} ${f.day} de ${meses[f.month - 1].toLowerCase()} de ${f.year}';
    final t = '${mov['t'] ?? ''}'.trim();
    final monto = Gastos.monto(mov);
    final botones = [
      BotonCaja('Restaurar', tipo: 'secundario', icono: Ic.restaurar, tamTexto: 13, onTap: alRestaurar),
      BotonCaja('Borrar definitivamente', tipo: 'rojo', icono: Ic.tacho, tamTexto: 13, onTap: alBorrar),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(16), border: Border.all(color: abierta ? p.rojo.withValues(alpha: 0.4) : p.bordeSuave)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Pulsable(
          onTap: alAlternar,
          builder: (cx, h) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(children: [
              Container(width: 5, height: 38, decoration: BoxDecoration(color: colorDe(c['color'] as String?), borderRadius: BorderRadius.circular(4))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.isEmpty ? (k == 'g' ? 'Gasto sin descripción' : 'Ingreso sin descripción') : t, maxLines: abierta ? 3 : 1, overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.fuerte)),
                  const SizedBox(height: 2),
                  Text('${k == 'g' ? 'Gasto' : 'Ingreso'} · ${c['name']} · $fecha', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, c: p.suave)),
                  const SizedBox(height: 2),
                  Text('Borrado el ${fmtSaved(hora)}', style: ts(11, c: p.tenue)),
                ]),
              ),
              const SizedBox(width: 10),
              Text(money(monto), style: ts(14, w: w8, c: k == 'g' ? p.fuerte : p.verde)),
              const SizedBox(width: 6),
              Icono(abierta ? Ic.arriba : Ic.abajo, size: 18, color: h ? p.fuerte : p.suave),
            ]),
          ),
        ),
        // (abrir / cerrar con una animación suave, no de golpe)
        AnimatedSize(
          duration: ritmo(context, Ritmo.desplegar),
          curve: Ritmo.crece,
          alignment: Alignment.topCenter,
          child: !abierta
              ? const SizedBox(width: double.infinity)
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(height: 1, color: p.borde),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if ((mov['hr'] ?? '').toString().isNotEmpty) Text('Hora: ${mov['hr']}', style: ts(12.5, w: w6, c: p.suave)),
              if (t.isNotEmpty) ...[
                const SizedBox(height: 6),
                DescVista(mov, estilo: ts(13.5, c: p.medio, h: 1.4), maxLineas: null),
              ],
              const SizedBox(height: 16),
              if (chico)
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [botones[0], const SizedBox(height: 8), botones[1]])
              else
                Row(children: [Expanded(child: botones[0]), const SizedBox(width: 10), Expanded(child: botones[1])]),
            ]),
          ),
              ]),
        ),
      ]),
    );
  }
}
