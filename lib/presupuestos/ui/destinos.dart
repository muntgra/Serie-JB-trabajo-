// =====================================================================================
//  DESTINOS — clic en un dato de la vista previa → el campo que lo edita (goTo del HTML)
// =====================================================================================
//  Cada campo del formulario se anota acá con su «destino» (ver lib/datos/hoja.dart: 'k:client.name',
//  'item:N:price', 'extra:N:text'...), su llave (para desplazar la pantalla hasta él) y su foco.
//  [ir] abre «Mis datos» si hace falta, desplaza suave hasta el campo, pone el cursor al final y lo
//  RESALTA un momento (anillo azul, ~2 s): así se ve enseguida qué se está editando.
// =====================================================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class Destino {
  Destino(this.llave, this.foco, this.controller);
  final GlobalKey llave;
  final FocusNode foco;
  final TextEditingController? controller;
}

class Destinos extends ChangeNotifier {
  final _m = <String, Destino>{};

  /// El destino resaltado ahora (o null).
  String? resaltado;
  Timer? _t;

  /// La pantalla lo pone: abre «Mis datos» si está cerrado.
  VoidCallback? abrirMisDatos;
  /// La pantalla lo pone (celular): vuelve al formulario si se está mirando la vista previa.
  VoidCallback? antesDeIr;

  void anotar(String spec, Destino d) => _m[spec] = d;
  void olvidar(String spec, Destino d) {
    if (identical(_m[spec], d)) _m.remove(spec);
  }

  bool existe(String spec) => _m.containsKey(spec);

  Future<void> ir(String spec) async {
    antesDeIr?.call();
    if (spec.startsWith('k:me.')) {
      abrirMisDatos?.call();
      // (esperar a que se dibuje «Mis datos» abierto)
      await WidgetsBinding.instance.endOfFrame;
    }
    final d = _m[spec];
    final ctx = d?.llave.currentContext;
    if (d == null || ctx == null || !ctx.mounted) return;
    await Scrollable.ensureVisible(ctx, alignment: 0.35, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    d.foco.requestFocus();
    final c = d.controller;
    if (c != null) c.selection = TextSelection.collapsed(offset: c.text.length);
    resaltar(spec);
  }

  void resaltar(String spec) {
    _t?.cancel();
    resaltado = spec;
    notifyListeners();
    _t = Timer(const Duration(milliseconds: 2200), () {
      resaltado = null;
      notifyListeners();
    });
  }

  /// ¿El campo [spec] (o, con [prefijo], cualquiera que empiece así) está resaltado?
  bool estaResaltado(String spec, {bool prefijo = false}) {
    final r = resaltado;
    if (r == null) return false;
    return prefijo ? r.startsWith(spec) : r == spec;
  }

  /// ¿Ctrl (o ⌘) apretado? Ctrl + clic sobre un link de la vista previa lo abre en vez de editar.
  static bool get conCtrl => HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }
}
