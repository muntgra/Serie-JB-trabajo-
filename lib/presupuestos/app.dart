// =====================================================================================
//  SECCIÓN «PRESUPUESTOS» DENTRO DE SERIE JB
// =====================================================================================
//  Es lo que antes era la raíz de la app suelta (AppPresupuestos, en su lib/main.dart), sin lo que
//  ahora hace Serie JB para las tres secciones juntas (ventana, una sola copia abierta, cierre,
//  guardado al pasar al fondo; ver lib/serie/marco.dart). Lo que queda acá es lo de esta sección:
//    · su tema (claro / oscuro / automático por la hora, el mismo de siempre);
//    · su propio Navigator: las ventanitas y diálogos de la sección se abren DENTRO de la sección
//      (como antes dentro de su app), así sus reglas («solo con la pantalla principal al frente»,
//      «hay algo abierto») siguen funcionando igual;
//    · la intro animada (solo si se abrió Serie JB directo en esta sección).
//  La pantalla (Inicio) y todo lo demás de lib/presupuestos/ es el código de la app suelta.
// =====================================================================================

import 'dart:async';

import 'package:flutter/material.dart';

import 'datos/red.dart';
import 'datos/editor.dart';
import 'ui/desplazamiento.dart';
import 'ui/estilo.dart';
import 'ui/inicio.dart';
import 'ui/intro.dart';
import 'ui/navegacion.dart';

class SeccionPresupuestos extends StatefulWidget {
  const SeccionPresupuestos({super.key, required this.editor, this.sincro, required this.nav, this.inicio, this.intro = false, this.alTema});
  /// La pantalla principal de la sección (Serie JB la usa para «Ver sus presupuestos» desde la
  /// pantalla general).
  final GlobalKey<InicioState>? inicio;
  final Editor editor;
  final Sincronizador? sincro;
  /// El Navigator de la sección (Serie JB lo usa para el «atrás» del celular y para saber si hay
  /// algo abierto antes de cerrar).
  final GlobalKey<NavigatorState> nav;
  /// Mostrar la intro animada (solo si Serie JB se abrió directo en esta sección).
  final bool intro;
  /// Avisa si el tema de la sección quedó oscuro (para la barra de Windows / del celular).
  final ValueChanged<bool>? alTema;

  @override
  State<SeccionPresupuestos> createState() => _SeccionPresupuestosState();
}

class _SeccionPresupuestosState extends State<SeccionPresupuestos> {
  // Los dos temas se arman UNA sola vez (armarlos en cada cambio redibujaba toda la app).
  late final ThemeData _claro = temaPresupuestos(Brightness.light), _oscuro = temaPresupuestos(Brightness.dark);
  final _heroes = MaterialApp.createMaterialHeroController();
  String? _modoVisto;
  bool _oscuroVisto = false;
  // Tema automático (según la hora): se revisa cada minuto; la sección se redibuja solo cuando
  // pasa de claro a oscuro o al revés (a las 7:00 y a las 19:00).
  Timer? _tHora;

  @override
  void initState() {
    super.initState();
    _modoVisto = widget.editor.modoTema;
    _oscuroVisto = Editor.temaOscuro(_modoVisto!);
    _tHora = Timer.periodic(const Duration(minutes: 1), (_) => _cambio());
    widget.editor.addListener(_cambio);
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.alTema?.call(_oscuroVisto));
  }

  @override
  void dispose() {
    widget.editor.removeListener(_cambio);
    _tHora?.cancel();
    super.dispose();
  }

  void _cambio() {
    if (!mounted) return;
    final modo = widget.editor.modoTema;
    final oscuro = Editor.temaOscuro(modo);
    if (modo == _modoVisto && oscuro == _oscuroVisto) return;
    setState(() {
      _modoVisto = modo;
      _oscuroVisto = oscuro;
    });
    widget.alTema?.call(oscuro);
  }

  @override
  Widget build(BuildContext context) {
    return HeroControllerScope(
      controller: _heroes,
      child: AnimatedTheme(
        data: _oscuroVisto ? _oscuro : _claro,
        duration: const Duration(milliseconds: 200),
        child: ScrollConfiguration(
          // rueda del mouse suave y rueda del medio (desplazamiento automático) en todas las listas
          behavior: const ComportamientoDesplazamiento(),
          child: ScaffoldMessenger(
            child: IntroGate(
              saltear: !widget.intro,
              // (botones Atrás / Adelante del mouse, como en la app suelta: ui/navegacion.dart)
              child: BotonesMouse(
                child: Navigator(
                  key: widget.nav,
                  onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => Inicio(key: widget.inicio, editor: widget.editor, sincro: widget.sincro)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El tema (claro u oscuro) de Presupuestos: colores de las apps JB y la barra de desplazamiento al ras.
ThemeData temaPresupuestos(Brightness b) {
  final oscuro = b == Brightness.dark;
  final base = ThemeData(brightness: b, useMaterial3: true, fontFamily: fuente);
  return base.copyWith(
    scaffoldBackgroundColor: oscuro ? const Color(0xFF09090B) : const Color(0xFFF5F5F7),
    colorScheme: base.colorScheme.copyWith(primary: oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB), onPrimary: Z.blanco, surface: oscuro ? Z.z900 : Z.blanco),
    textSelectionTheme: TextSelectionThemeData(selectionColor: oscuro ? const Color(0x8C3B82F6) : const Color(0x553B82F6), selectionHandleColor: const Color(0xFF3B82F6), cursorColor: oscuro ? Z.blanco : Z.z900),
    // Barra de desplazamiento PEGADA al borde derecho (sin margen): se agarra aunque el mouse esté al
    // ras del borde de la ventana o llegue rápido. Al pasar el mouse se ensancha y se oscurece un poco.
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.resolveWith((e) => e.contains(WidgetState.hovered) || e.contains(WidgetState.dragged) ? 12 : 8),
      radius: const Radius.circular(10),
      crossAxisMargin: 0,
      mainAxisMargin: 2,
      interactive: true,
      thumbColor: WidgetStateProperty.resolveWith((e) => e.contains(WidgetState.hovered) || e.contains(WidgetState.dragged) ? (oscuro ? Z.b(0.32) : Z.n(0.38)) : (oscuro ? Z.b(0.18) : Z.n(0.22))),
    ),
    tooltipTheme: TooltipThemeData(decoration: BoxDecoration(color: oscuro ? Z.z700 : Z.z800, borderRadius: BorderRadius.circular(8)), textStyle: ts(12, w: w5, c: Z.blanco)),
    datePickerTheme: DatePickerThemeData(backgroundColor: oscuro ? Z.z900 : Z.blanco, surfaceTintColor: Colors.transparent),
  );
}
