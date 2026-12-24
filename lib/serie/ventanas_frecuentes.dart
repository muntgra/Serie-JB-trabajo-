// ═══════════════════════════════════════════════════════════════════════════════════════════
//  UNA SOLA VENTANA DE CONTACTOS Y LUGARES PARA TODA SERIE JB (dic 2026)
// ═══════════════════════════════════════════════════════════════════════════════════════════
//  Javier: «la ventana de contactos no es la misma en las demás aplicaciones; la de Registro de
//  Trabajo es bastante antigua, difícil de ordenar y de editar, y le faltan cosas (la altura
//  aparte). Que haya una sola, no solo estética sino funcional, para todas».
//
//  Antes había TRES ventanas distintas: la de la pantalla general y Presupuestos (lib/presupuestos/
//  ui/frecuentes_ui.dart, la más completa), una copia en el Calendario (lib/calendario/jb/
//  frecuentes_ui.dart) y la vieja de Trabajo (lib/trabajo/ui/ventanas.dart). Ahora la pantalla
//  general, Trabajo, Presupuestos y el Calendario abren LA MISMA: la de lib/presupuestos/ui/
//  frecuentes_ui.dart, con todo lo de cada sección junto:
//    · cuántos presupuestos y trabajos tiene cada contacto / lugar, con «Ver sus presupuestos» y
//      «Ver sus trabajos» (llevan a esa sección ya filtrada, desde donde la abras);
//    · en los LUGARES, lo que antes solo tenía la de Trabajo: la ESQUINA y los ENTORNOS de Trabajo
//      (Tío José, Papá…), que se marcan en el formulario o tocando el punto de color en la ficha.
//  Los datos no cambiaron de lugar: la ventana edita los contactos / lugares de Presupuestos y
//  lib/serie/frecuentes_serie.dart (y frecuentes_calendario.dart) los pasan a Trabajo y al
//  Calendario como siempre. La esquina y los entornos se escriben directo en Trabajo (es el único
//  que los tiene): ver [LugaresTrabajo].
//
//  Lo configura el marco al arrancar ([VentanasFrecuentes.configurar]). Sin configurar (pruebas
//  sueltas de una sección), cada sección sigue abriendo su ventana de antes.
// ═══════════════════════════════════════════════════════════════════════════════════════════
import 'package:flutter/widgets.dart';

import '../presupuestos/datos/editor.dart';
import '../presupuestos/datos/frecuentes.dart' show claveLugar;
import '../presupuestos/ui/frecuentes_ui.dart' as pf;
import '../trabajo/datos/registro.dart';
import '../trabajo/datos/util.dart' show colorDe, nombreLugar, normalizar;

class VentanasFrecuentes {
  static Editor? _editor;
  static Registro? _registro;
  static Future<void> Function(String texto, bool contacto)? _verTrabajos;
  static Future<void> Function(String texto)? _verPresupuestos;

  /// Lo llama el marco de Serie JB (lib/serie/marco.dart) al arrancar.
  static void configurar({required Editor editor, required Registro registro, Future<void> Function(String texto, bool contacto)? verTrabajos, Future<void> Function(String texto)? verPresupuestos}) {
    _editor = editor;
    _registro = registro;
    _verTrabajos = verTrabajos;
    _verPresupuestos = verPresupuestos;
  }

  /// (pruebas) vuelve a como si no estuviera configurado.
  static void olvidar() {
    _editor = null;
    _registro = null;
    _verTrabajos = null;
    _verPresupuestos = null;
  }

  static bool get listas => _editor != null && _registro != null;

  /// La ventana única de Contactos. false si no está configurada (y quien llama abre la suya).
  static bool contactos(BuildContext context) {
    if (!listas) return false;
    pf.abrirContactos(context, _editor!, alVerPresupuestos: _alVerPresupuestos, trabajos: trabajos(contacto: true));
    return true;
  }

  /// La ventana única de Lugares frecuentes. false si no está configurada.
  static bool lugares(BuildContext context) {
    if (!listas) return false;
    pf.abrirLugares(context, _editor!, alVerPresupuestos: _alVerPresupuestos, trabajos: trabajos(contacto: false));
    return true;
  }

  static void Function(String)? get _alVerPresupuestos => _verPresupuestos == null ? null : (t) => _verPresupuestos!(t);

  /// Lo de Registro de Trabajo para las ventanas: cuántos trabajos, cómo ir a verlos y (lugares)
  /// la esquina y los entornos.
  static pf.TrabajosFrecuentes trabajos({required bool contacto}) {
    final r = _registro!;
    return pf.TrabajosFrecuentes(
      deContacto: r.trabajosDeContacto,
      enLugar: (calle, altura) {
        final c = normalizar(calle), a = altura.trim();
        return r.jornadas.values.where((j) => Registro.destinosDe(j).any((d) => normalizar('${d['location'] ?? ''}') == c && '${d['altura'] ?? ''}'.trim() == a)).length;
      },
      alVer: (t) => _verTrabajos?.call(t, contacto),
      lugares: lugaresTrabajo(r),
    );
  }

  /// La esquina y los entornos de los lugares, leídos y escritos en Registro de Trabajo.
  static pf.LugaresTrabajo lugaresTrabajo(Registro r) {
    int indice(String calle, String altura) {
      final k = claveLugar(calle, altura);
      return r.lugares.indexWhere((x) => claveLugar(nombreLugar(x), '${x['altura'] ?? ''}') == k);
    }

    List<String> entornosDe(Map l) => [for (final e in (l['profiles'] is List ? l['profiles'] as List : const [])) '$e'];

    return pf.LugaresTrabajo(
      entornos: () => [for (final e in r.entornos.entries) (e.key, colorDe(e.value))],
      de: (calle, altura) {
        final i = indice(calle, altura);
        if (i < 0) return null;
        final l = r.lugares[i];
        return (calle: '${l['name'] ?? ''}', esquina: '${l['name2'] ?? ''}', entornos: entornosDe(l));
      },
      guardar: ({required calleCompleta, required altura, required calle, required esquina, required entornos}) {
        // (Presupuestos ya guardó el lugar y la sincronización lo pasó a Trabajo con la calle
        // completa: acá se separa la esquina y se marcan sus entornos)
        final i = indice(calleCompleta, altura);
        final base = i >= 0 ? Map<String, dynamic>.from(r.lugares[i]) : <String, dynamic>{'link': '', 'description': ''};
        final orden = r.entornos.keys.where(entornos.contains).toList();
        if (i >= 0 && '${base['name'] ?? ''}' == calle && '${base['name2'] ?? ''}' == esquina && entornosDe(base).join('|') == orden.join('|')) return;
        base
          ..['name'] = calle
          ..['name2'] = esquina
          ..['altura'] = altura
          ..['profiles'] = orden;
        r.guardarLugar(i, base);
      },
      alternar: (calle, altura, entorno) {
        final i = indice(calle, altura);
        if (i >= 0) r.alternarEntornoLugar(i, entorno);
      },
    );
  }
}
