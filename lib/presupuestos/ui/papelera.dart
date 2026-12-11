// =====================================================================================
//  PAPELERA — lo eliminado, para recuperarlo
// =====================================================================================
//  Eliminar un presupuesto no lo borra: va a la papelera, donde queda 180 días (después se
//  olvida solo). Desde acá se RECUPERA (vuelve a la lista tal cual estaba) o se elimina para
//  siempre. «Vaciar papelera» elimina todo lo de acá para siempre (pide confirmación).
//  (Eliminar para siempre deja una marca sin contenido: así la sincronización no lo trae de vuelta
//  desde el otro aparato.)
// =====================================================================================

import 'package:flutter/material.dart';

import '../datos/editor.dart';
import '../datos/presupuesto.dart';
import 'estados.dart';
import 'estilo.dart';
import 'iconos.dart';
import 'lista.dart' show tituloDe;

Future<void> abrirPapelera(BuildContext context, Editor ed) => abrirVentana<void>(context, cerrarAfuera: true, builder: (c) => _Papelera(editor: ed));

String haceCuanto(int ms) {
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 1) return 'recién';
  if (d.inHours < 1) return 'hace ${d.inMinutes} min';
  if (d.inDays < 1) return 'hace ${d.inHours} h';
  if (d.inDays == 1) return 'ayer';
  return 'hace ${d.inDays} días';
}

class _Papelera extends StatelessWidget {
  const _Papelera({required this.editor});
  final Editor editor;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: editor,
        builder: (context, _) {
          final p = Pal.de(context);
          final l = editor.papelera;
          return MarcoVentana(
            titulo: 'Papelera',
            icono: Ic.tacho,
            colorIcono: p.suave,
            ancho: 560,
            cuerpo: l.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Column(children: [
                      Icono(Ic.tacho, size: 30, color: p.tenue),
                      const SizedBox(height: 10),
                      Text('La papelera está vacía', style: ts(15, w: w7, c: p.medio)),
                      const SizedBox(height: 4),
                      Text('Lo que elimines queda acá 180 días.', textAlign: TextAlign.center, style: ts(13, c: p.suave)),
                    ]),
                  )
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Se guardan 180 días. «Recuperar» lo devuelve a la lista tal cual estaba.', style: ts(13, c: p.suave, h: 1.4)),
                    const SizedBox(height: 14),
                    for (final e in l)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                        decoration: BoxDecoration(color: p.oscuro ? Z.b(0.03) : Z.z50, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borde)),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(tituloDe(e.p), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.fuerte)),
                              const SizedBox(height: 2),
                              Text(
                                [(e.p.client['name'] ?? '').trim(), fmtMoney(e.p.total), 'eliminado ${haceCuanto(e.eliminado)}'].where((x) => x.isNotEmpty).join('  ·  '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ts(12, c: p.suave),
                              ),
                              const SizedBox(height: 6),
                              ChipEstado(e.p.estado, chica: true),
                            ]),
                          ),
                          const SizedBox(width: 8),
                          BotonCaja('Recuperar', tipo: 'secundario', tamTexto: 13, icono: Ic.restaurar, onTap: () {
                            editor.restaurar(e.p.id);
                            aviso(context, 'Recuperado: ${tituloDe(e.p)}');
                          }),
                          const SizedBox(width: 4),
                          BotonIcono(Ic.tacho, size: 18, color: p.rojo400, hoverColor: p.rojo, fondoHover: p.oscuro ? const Color(0x1AEF4444) : const Color(0xFFFEF2F2), tooltip: 'Eliminar para siempre', onTap: () async {
                            if (await confirmar(context, '¿Eliminar para siempre?', '«${tituloDe(e.p)}» no se va a poder recuperar.')) editor.eliminarDefinitivo(e.p.id);
                          }),
                        ]),
                      ),
                  ]),
            pie: l.isEmpty
                ? null
                : Row(children: [
                    Expanded(
                      child: BotonCaja('Vaciar papelera', tipo: 'secundario', onTap: () async {
                        if (await confirmar(context, '¿Vaciar la papelera?', 'Los ${l.length} presupuestos de la papelera se eliminan para siempre.')) editor.vaciarPapelera();
                      }),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: BotonCaja('Listo', onTap: () => Navigator.of(context).maybePop())),
                  ]),
          );
        },
      );
}
