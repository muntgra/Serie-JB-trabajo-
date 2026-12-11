// =====================================================================================
//  PIEZAS DE SERIE JB QUE USAN LAS SECCIONES
// =====================================================================================
//  · [IconoSeccion]: el ícono de cada sección (el de su app de siempre) o el logo de Serie JB.
//  · [CambiarSeccion]: la fila «Serie JB» que va arriba del menú ☰ de cada sección en el
//    CELULAR (en la PC está la barra de la izquierda). Es lo único que se le agregó a las
//    pantallas de las apps: un renglón para saltar a la pantalla general o a otra sección.
// =====================================================================================

import 'package:flutter/material.dart';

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

/// ¿Se muestra la fila del menú? Solo en el celular y solo adentro de Serie JB.
bool get hayCambiarSeccion => esCelular && serie != null;

/// Fila «Serie JB» del menú ☰ (celular): Inicio · Trabajo · Gastos · Presupuestos.
class CambiarSeccion extends StatelessWidget {
  const CambiarSeccion({super.key, required this.aca, this.antes});
  /// La sección donde está este menú (queda marcada).
  final Seccion aca;
  /// Lo que hay que hacer antes de irse (cerrar el menú).
  final VoidCallback? antes;

  @override
  Widget build(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final borde = oscuro ? const Color(0x1FFFFFFF) : const Color(0x14000000);
    final fondo = oscuro ? const Color(0xFF131315) : const Color(0xFFFFFFFF);
    final tenue = oscuro ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
    final fuerte = oscuro ? const Color(0xFFFAFAFA) : const Color(0xFF18181B);
    Widget opcion(Seccion s) {
      final on = s == aca;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: s == Seccion.inicio ? 'Pantalla general de Serie JB' : s.nombre,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: on
                ? null
                : () {
                    antes?.call();
                    serie?.irA(s);
                  },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: on ? (oscuro ? const Color(0x263B82F6) : const Color(0xFFDBEAFE)) : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                IconoSeccion(s, size: 30),
                const SizedBox(height: 4),
                Text(s.corto, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? (oscuro ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8)) : tenue)),
              ]),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(16), border: Border.all(color: borde)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(left: 10, bottom: 6),
          child: Text('Serie JB', style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: fuerte.withValues(alpha: 0.55))),
        ),
        Row(children: [for (final s in Seccion.values) opcion(s)]),
      ]),
    );
  }
}
