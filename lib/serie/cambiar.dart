// =====================================================================================
//  PIEZAS DE SERIE JB QUE USAN LAS SECCIONES
// =====================================================================================
//  · [IconoSeccion]: el ícono de cada sección (el de su app de siempre) o el logo de Serie JB.
//  · [CambiarSeccion]: la fila «Serie JB» que va arriba del menú ☰ de cada sección, en el
//    CELULAR y en la PC (en la PC el menú se abre con ☰ o arrastrando desde el borde izquierdo;
//    antes había pestañas arriba, se sacaron para que la PC sea igual que el celular). Es lo
//    único que se le agregó a las pantallas de las apps: un renglón para saltar a la pantalla
//    general o a otra sección. Muestra el número ámbar de avisos pendientes ([marcasSerie]).
//    En la PC también se pasa con Ctrl + 1 / 2 / 3 / 4 / 5 (marco.dart, _teclasNav).
// =====================================================================================

import 'package:flutter/material.dart';

import 'movimiento.dart';
import 'secciones.dart';

/// Imagen de cada lugar (assets/serie/*.png, los mismos dibujos que los íconos de las apps).
String imagenDe(Seccion s) => 'assets/serie/${s == Seccion.inicio ? 'logo' : s.clave}.png';

class IconoSeccion extends StatelessWidget {
  const IconoSeccion(this.seccion, {super.key, this.size = 28});
  final Seccion seccion;
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(imagenDe(seccion), width: size, height: size, filterQuality: FilterQuality.medium);
}

/// ¿Se muestra la fila del menú? Adentro de Serie JB, en el celular y en la PC.
bool get hayCambiarSeccion => serie != null;

/// Fila «Serie JB» del menú ☰: Inicio · Trabajo · Gastos · Presupuestos · Calendario.
class CambiarSeccion extends StatelessWidget {
  const CambiarSeccion({super.key, required this.aca, this.antes});
  /// La sección donde está este menú (queda marcada).
  final Seccion aca;
  /// Lo que hay que hacer antes de irse (cerrar el menú).
  final VoidCallback? antes;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Map<Seccion, int>>(valueListenable: marcasSerie, builder: (c, m, _) => _fila(c, m));

  Widget _fila(BuildContext context, Map<Seccion, int> marcas) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final borde = oscuro ? const Color(0x1FFFFFFF) : const Color(0x14000000);
    final fondo = oscuro ? const Color(0xFF131315) : const Color(0xFFFFFFFF);
    final tenue = oscuro ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
    final fuerte = oscuro ? const Color(0xFFFAFAFA) : const Color(0xFF18181B);
    Widget opcion(Seccion s) => Expanded(
          child: _Opcion(
            seccion: s,
            on: s == aca,
            marca: marcas[s] ?? 0,
            oscuro: oscuro,
            fondo: fondo,
            tenue: tenue,
            alTocar: () {
              antes?.call();
              serie?.irA(s);
            },
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(16), border: Border.all(color: borde)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(left: 10, bottom: 6),
          child: Row(children: [
            Text('Serie JB', style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: fuerte.withValues(alpha: 0.55))),
            if (!esCelular) ...[
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text('Ctrl + 1 · 2 · 3 · 4 · 5', style: TextStyle(fontFamily: 'Inter', fontSize: 10.5, fontWeight: FontWeight.w500, color: tenue.withValues(alpha: 0.8))),
              ),
            ],
          ]),
        ),
        Row(children: [for (final s in Seccion.values) opcion(s)]),
      ]),
    );
  }
}

/// Una sección de la fila «Serie JB». Al pasar el mouse (PC) se «levanta» como una ventanita:
/// sube un poco, aparece una tarjeta con borde azul y sombra, el ícono crece y sale el nombre
/// completo («Ir a Registro de Gastos»). Así se ve que se puede tocar antes de tocarla. En el
/// celular no hay mouse: se hunde al apretar (AlApretar).
class _Opcion extends StatefulWidget {
  const _Opcion({required this.seccion, required this.on, required this.marca, required this.oscuro, required this.fondo, required this.tenue, required this.alTocar});
  final Seccion seccion;
  final bool on, oscuro;
  final int marca;
  final Color fondo, tenue;
  final VoidCallback alTocar;
  @override
  State<_Opcion> createState() => _OpcionState();
}

class _OpcionState extends State<_Opcion> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.seccion, on = widget.on, oscuro = widget.oscuro;
    final h = _h && !on;
    final azul = oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    final fondoOn = oscuro ? const Color(0x263B82F6) : const Color(0xFFDBEAFE);
    final fondoHover = oscuro ? const Color(0xFF1C1C21) : const Color(0xFFFFFFFF);
    return Semantics(
      button: true,
      selected: on,
      label: s == Seccion.inicio ? 'Pantalla general de Serie JB' : s.nombre,
      child: Tooltip(
        message: on ? 'Estás acá' : (s == Seccion.inicio ? 'Ir a la pantalla general' : 'Ir a ${s.nombre}'),
        waitDuration: const Duration(milliseconds: 450),
        child: MouseRegion(
          cursor: on ? SystemMouseCursors.basic : SystemMouseCursors.click,
          onEnter: (_) => setState(() => _h = true),
          onExit: (_) => setState(() => _h = false),
          child: AlApretar(
            escala: .94,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: on ? null : widget.alTocar,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Ritmo.entra,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(vertical: 8),
                transform: Matrix4.translationValues(0, h ? -3 : 0, 0),
                decoration: BoxDecoration(
                  color: on ? fondoOn : (h ? fondoHover : Colors.transparent),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: h ? azul.withValues(alpha: 0.55) : Colors.transparent, width: 1.2),
                  boxShadow: h ? [BoxShadow(color: azul.withValues(alpha: oscuro ? 0.28 : 0.18), blurRadius: 14, offset: const Offset(0, 6))] : const [],
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Stack(clipBehavior: Clip.none, children: [
                    AnimatedScale(scale: h ? 1.14 : 1, duration: const Duration(milliseconds: 200), curve: Ritmo.entra, child: IconoSeccion(s, size: 30)),
                    if (widget.marca > 0)
                      Positioned(
                        right: -9,
                        top: -5,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 17),
                          height: 17,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(color: const Color(0xFFF59E0B), borderRadius: BorderRadius.circular(9), border: Border.all(color: widget.fondo, width: 1.5)),
                          child: Center(child: Text('${widget.marca}', style: const TextStyle(fontFamily: 'Inter', fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white, height: 1))),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 4),
                  // (cinco en una fila: el nombre se achica un poco si no entra, nunca se corta)
                  FittedBox(fit: BoxFit.scaleDown, child: Text(s.corto,
                      maxLines: 1,
                      style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: on || h ? FontWeight.w700 : FontWeight.w500, color: on || h ? (oscuro ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8)) : widget.tenue))),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
