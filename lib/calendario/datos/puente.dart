// =====================================================================================
//  EL PUENTE DEL CALENDARIO CON EL RESTO DE SERIE JB
// =====================================================================================
//  Lo único que el Calendario le avisa a Serie JB por su cuenta. Lo engancha lib/serie/marco.dart;
//  sin Serie JB (pruebas de la sección sola) queda en null y no pasa nada.
// =====================================================================================

import 'modelo.dart';

/// «¿Qué pasó? → Lo hice» (lib/calendario/ui/revisar.dart): un trabajo terminado, con lo que se
/// cobró, si se cobró o quedaron debiendo, y la nota. Serie JB ofrece anotarlo en el Registro de
/// Trabajo.
void Function(Evento e, int cobro, bool cobrado, String nota)? alHechoEnSerie;
