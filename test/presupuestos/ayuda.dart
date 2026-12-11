// AYUDA PARA LAS PRUEBAS: la app armada como en main.dart y una base de datos INVENTADA con
// varios presupuestos (distintos meses y estados) a partir de test/datos/ejemplo.json.
// Nada de datos reales: clientes, direcciones y teléfonos son de mentira.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/presupuesto.dart';
import 'package:serie_jb/presupuestos/datos/red.dart';
import 'package:serie_jb/presupuestos/app.dart' show temaPresupuestos;
import 'package:serie_jb/presupuestos/ui/inicio.dart';
import 'package:serie_jb/presupuestos/ui/navegacion.dart';

Widget app(Editor ed, GlobalKey<InicioState> k, {Sincronizador? sincro}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: temaPresupuestos(Brightness.light),
      darkTheme: temaPresupuestos(Brightness.dark),
      themeMode: ed.modoTema == 'dark' ? ThemeMode.dark : ThemeMode.light,
      locale: const Locale('es', 'AR'),
      supportedLocales: const [Locale('es', 'AR'), Locale('es'), Locale('en')],
      localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      home: Inicio(key: k, editor: ed, sincro: sincro),
      // (como en main.dart: los botones Atrás / Adelante del mouse)
      builder: (c, child) => BotonesMouse(child: child!),
    );

Map<String, dynamic> ejemploJson() => jsonDecode(File('test/presupuestos/datos/ejemplo.json').readAsStringSync()) as Map<String, dynamic>;

Presupuesto ejemploP() => leerPresupuesto(ejemploJson())!.p;

/// El ejemplo ABIERTO en el editor (como antes: para probar el editor).
Editor ejemploAbierto([String modo = 'light']) {
  final ed = Editor(inicial: ejemploP())..modoTema = modo;
  return ed;
}

/// Una base de datos inventada: 9 presupuestos en 3 meses (este y los dos anteriores), con todos
/// los estados. Las fechas dependen de HOY (así las tarjetas de «este mes» tienen algo).
Editor baseDeEjemplo([String modo = 'light']) {
  final ed = Editor()..modoTema = modo;
  final hoy = DateTime.now();
  DateTime dia(int mesesAtras, int d) => DateTime(hoy.year, hoy.month - mesesAtras, d.clamp(1, 28));
  final datos = [
    (0, 3, 'Instalación de tira LED en la cocina', 'Clienta Inventada', 'Calle Falsa 123 4B', 'enviado', null),
    (0, 2, 'Cambio de tablero y disyuntor', 'Cliente de Prueba', 'Avenida Siempreviva 742', 'aceptado', '245.000'),
    (0, 1, 'Agregar dos tomacorrientes en el living', 'Vecina del Ejemplo', 'Pasaje Imaginario 55', 'borrador', '62.000'),
    (1, 24, 'Recableado completo del departamento', 'Consorcio Ficticio', 'Calle Inventada 1000 2A', 'terminado', '980.000'),
    (1, 18, 'Colocación de ventilador de techo', 'Señor de Mentira', 'Diagonal Falsa 77', 'terminado', '48.000'),
    (1, 9, 'Iluminación del patio', 'Clienta Inventada', 'Calle Falsa 123 4B', 'rechazado', '130.000'),
    (1, 4, 'Revisión de cortocircuito', 'Cliente de Prueba', 'Avenida Siempreviva 742', 'terminado', '35.000'),
    (2, 20, 'Puesta a tierra y jabalina', 'Empresa Imaginaria SRL', 'Ruta Inventada km 5', 'aceptado', '310.000'),
    (2, 11, 'Cambio de luminarias del pasillo', 'Consorcio Ficticio', 'Calle Inventada 1000', 'pausado', '96.500'),
  ];
  for (final (i, (atras, d, titulo, cliente, dir, estado, precio)) in datos.indexed) {
    final p = ejemploP();
    p.id = 'ejemplo-$i';
    p.job['title'] = titulo;
    p.job['date'] = isoDia(dia(atras, d));
    p.client['name'] = cliente;
    p.client['address'] = dir;
    p.estado = estado;
    if (precio != null) {
      p.items
        ..clear()
        ..addAll([Item(desc: 'Mano de obra', price: precio), Item(desc: 'Viático', price: '8.000')]);
    }
    p.creado = p.modificado = dia(atras, d).millisecondsSinceEpoch + i;
    ed.lista.add(p);
  }
  ed.misDatos = Map.of(ed.lista.first.me);
  ed.marcaDatos = 1;
  // los contactos y lugares frecuentes, como los arma la app con los presupuestos
  ed.aprenderTodo();
  return ed;
}
