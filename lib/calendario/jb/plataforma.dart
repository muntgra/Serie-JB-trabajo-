// ¿Se usa como celular? (lo mismo que forzarCelular de lib/ui/estilo.dart: las pruebas lo fuerzan).
import 'dart:io';

import '../ui/estilo.dart' show forzarCelular;

bool get esCelular => forzarCelular ?? Platform.isAndroid;
