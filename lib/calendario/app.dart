// =====================================================================================
//  SECCIÓN «CALENDARIO JB» DENTRO DE SERIE JB
// =====================================================================================
//  Es lo que en la app suelta Calendario JB era su raíz (CalendarioApp, lib/ui/app.dart), sin lo
//  que ahora hace Serie JB para todas las secciones juntas (lib/serie/marco.dart):
//    · la ventana de la PC, el ícono junto al reloj y «Salir»;
//    · una sola copia abierta, el «atrás» del celular, guardar al pasar al fondo;
//    · la sincronización (una sola, desde la pantalla general);
//    · el AVISO GRANDE de la agenda (lib/calendario/ui/alerta.dart): lo pone el marco ARRIBA DE
//      TODO, así aparece aunque estés en Gastos o en la pantalla general.
//  Lo que queda acá es lo de esta sección:
//    · su tema (claro / oscuro / automático por la hora: claro de 7 a 19, como en la app suelta);
//    · su propio Navigator (sus ventanas y diálogos se abren DENTRO de la sección);
//    · la animación de inicio del calendario (solo si Serie JB se abrió directo en esta sección).
//  La pantalla (Inicio) y todo lo demás de lib/calendario/ es el código de la app suelta.
// =====================================================================================

import 'dart:async';

import 'package:flutter/material.dart';

import 'datos/agenda.dart';
import 'datos/recordatorios.dart';
import 'datos/red.dart';
import 'datos/sistema.dart';
import 'ui/estilo.dart';
import 'ui/inicio.dart';
import 'ui/intro.dart';

class SeccionCalendario extends StatefulWidget {
  const SeccionCalendario({super.key, required this.agenda, this.sincro, this.recordatorios, this.sistema, required this.nav, this.intro = false, this.alTema, this.ahora});
  final Agenda agenda;
  final Sincronizador? sincro;
  final Recordatorios? recordatorios;
  final Sistema? sistema;
  /// El Navigator de la sección (Serie JB lo usa para el «atrás» del celular y para saber si hay
  /// algo abierto antes de cerrar).
  final GlobalKey<NavigatorState> nav;
  /// Mostrar la animación de inicio (solo si Serie JB se abrió directo en esta sección).
  final bool intro;
  /// Avisa si el tema de la sección quedó oscuro (para la barra de Windows / del celular).
  final ValueChanged<bool>? alTema;
  /// Pruebas: la fecha y hora «de ahora».
  final DateTime? ahora;

  /// ¿Oscuro, según el modo elegido y la hora? (automático: claro de 7:00 a 18:59)
  static bool temaOscuro(String modo, [DateTime? ahora]) {
    final h = (ahora ?? DateTime.now()).hour;
    return switch (modo) {
      'light' => false,
      'dark' => true,
      _ => h < 7 || h >= 19,
    };
  }

  @override
  State<SeccionCalendario> createState() => _SeccionCalendarioState();
}

class _SeccionCalendarioState extends State<SeccionCalendario> {
  late final ThemeData _claro = temaDe(false), _oscuro = temaDe(true);
  final _heroes = MaterialApp.createMaterialHeroController();
  String? _modoVisto;
  bool _oscuroVisto = false;
  late bool _intro = widget.intro;
  Timer? _tHora;

  @override
  void initState() {
    super.initState();
    _modoVisto = widget.agenda.modoTema;
    _oscuroVisto = SeccionCalendario.temaOscuro(_modoVisto!, widget.ahora);
    _tHora = Timer.periodic(const Duration(minutes: 1), (_) => _cambio());
    widget.agenda.addListener(_cambio);
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.alTema?.call(_oscuroVisto));
  }

  @override
  void dispose() {
    widget.agenda.removeListener(_cambio);
    _tHora?.cancel();
    super.dispose();
  }

  void _cambio() {
    if (!mounted) return;
    final modo = widget.agenda.modoTema;
    final oscuro = SeccionCalendario.temaOscuro(modo, widget.ahora);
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
        child: ScaffoldMessenger(
          child: Stack(children: [
            Navigator(
              key: widget.nav,
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => Inicio(agenda: widget.agenda, sincro: widget.sincro, recordatorios: widget.recordatorios, sistema: widget.sistema, ahora: widget.ahora),
              ),
            ),
            if (_intro) Positioned.fill(child: IntroCalendario(hoy: widget.ahora, alTerminar: () => setState(() => _intro = false))),
          ]),
        ),
      ),
    );
  }
}
