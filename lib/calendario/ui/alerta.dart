// =====================================================================================
//  EL AVISO GRANDE (cuando llega la hora de algo, con la app a la vista)
// =====================================================================================
//  Una tarjeta arriba a la derecha (arriba de todo en el celular): ícono de campana que se sacude,
//  el título, cuándo y dónde, y «Listo». Mientras haya alguno abierto, en la PC suena la alarma de
//  Windows (se corta con «Listo» o solo, al minuto). Varios avisos se apilan.
//  Reemplaza al cartel negro de abajo que usaba antes (Javier: «muy feo»).
// =====================================================================================

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../datos/recordatorios.dart';
import 'estilo.dart';

class Alertas extends StatefulWidget {
  const Alertas({super.key, required this.avisos});
  final ValueNotifier<List<Aviso>> avisos;
  @override
  State<Alertas> createState() => _AlertasState();
}

class _AlertasState extends State<Alertas> {
  Timer? _silencio;

  @override
  void initState() {
    super.initState();
    widget.avisos.addListener(_cambio);
  }

  @override
  void dispose() {
    widget.avisos.removeListener(_cambio);
    _silencio?.cancel();
    super.dispose();
  }

  void _cambio() {
    if (!mounted) return;
    setState(() {});
    _silencio?.cancel();
    if (widget.avisos.value.isEmpty) {
      Recordatorios.callar();
    } else {
      // (la alarma no suena para siempre: al minuto se calla, la tarjeta queda)
      _silencio = Timer(const Duration(minutes: 1), Recordatorios.callar);
    }
  }

  void _listo(Aviso a) => widget.avisos.value = [for (final x in widget.avisos.value) if (x != a) x];

  @override
  Widget build(BuildContext context) {
    final l = widget.avisos.value;
    if (l.isEmpty) return const SizedBox.shrink();
    final ancho = MediaQuery.sizeOf(context).width;
    final cel = ancho < 640;
    return Positioned(
      top: MediaQuery.paddingOf(context).top + (cel ? 8 : 18),
      right: cel ? 8 : 18,
      left: cel ? 8 : null,
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          width: cel ? null : 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final a in l.take(3)) Padding(padding: const EdgeInsets.only(bottom: 10), child: TarjetaAviso(key: ObjectKey(a), aviso: a, alListo: () => _listo(a))),
            if (l.length > 3) Text('y ${l.length - 3} más', textAlign: TextAlign.right, style: ts(12, w: FontWeight.w600, c: Colors.white70)),
          ]),
        ),
      ),
    );
  }
}

class TarjetaAviso extends StatefulWidget {
  const TarjetaAviso({super.key, required this.aviso, required this.alListo});
  final Aviso aviso;
  final VoidCallback alListo;
  @override
  State<TarjetaAviso> createState() => _TarjetaAvisoState();
}

class _TarjetaAvisoState extends State<TarjetaAviso> with TickerProviderStateMixin {
  late final AnimationController _entra = AnimationController(vsync: this, duration: const Duration(milliseconds: 420))..forward();
  late final AnimationController _campana = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _entra.dispose();
    _campana.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.aviso;
    final ahora = a.titulo.startsWith('¡Ahora!');
    final color = a.titulo.contains('🎂') ? const Color(0xFFDB2777) : (ahora ? const Color(0xFFEF4444) : const Color(0xFF2563EB));
    return AnimatedBuilder(
      animation: Listenable.merge([_entra, _campana]),
      builder: (context, _) {
        final t = Curves.easeOutBack.transform(_entra.value);
        // la campana se sacude en el primer tercio de cada vuelta
        final c = _campana.value;
        final giro = c < 0.35 ? math.sin(c / 0.35 * math.pi * 6) * 0.35 * (1 - c / 0.35) : 0.0;
        final pulso = 0.5 + 0.5 * math.sin(c * math.pi * 2);
        return Opacity(
          opacity: _entra.value,
          child: Transform.translate(
            offset: Offset(40 * (1 - t), 0),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
              decoration: BoxDecoration(
                color: const Color(0xFF18181B),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color.withValues(alpha: 0.45 + 0.4 * pulso), width: 1.5),
                boxShadow: [
                  BoxShadow(color: color.withValues(alpha: 0.25 + 0.2 * pulso), blurRadius: 30, spreadRadius: 1),
                  BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 24, offset: const Offset(0, 10)),
                ],
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 14)]),
                  child: Transform.rotate(angle: giro, child: const Icon(Icons.notifications_active_rounded, color: Colors.white, size: 26)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(ahora ? 'ES AHORA' : 'AVISO', style: ts(11, w: FontWeight.w800, c: color, ls: 1.2)),
                    const SizedBox(height: 2),
                    Text(a.titulo.replaceFirst('¡Ahora! ', '').replaceFirst(RegExp(r'^[^\p{L}\p{N}«"]+', unicode: true), ''), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(16, w: FontWeight.w800, c: Colors.white, h: 1.25)),
                    const SizedBox(height: 4),
                    Text(a.texto, maxLines: 3, overflow: TextOverflow.ellipsis, style: ts(13, c: const Color(0xFFD4D4D8), h: 1.35)),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: Tocable(
                          onTap: widget.alListo,
                          radio: 12,
                          borde: false,
                          color: color,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            const Icon(Icons.check_rounded, size: 18, color: Colors.white),
                            const SizedBox(width: 6),
                            Text('Listo', style: ts(14, w: FontWeight.w800, c: Colors.white)),
                          ]),
                        ),
                      ),
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}
