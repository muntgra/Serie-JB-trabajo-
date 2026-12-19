// =====================================================================================
//  FERIADOS Y FECHAS ESPECIALES DE ARGENTINA
// =====================================================================================
//  · FERIADOS NACIONALES (rojo en el calendario): la lista oficial de cada año, con los
//    trasladables ya en el día en que quedaron (Ley 27.399). Fuente: calendario oficial del
//    Gobierno publicado por argentina.travel (2027) y el decreto de 2026.
//    Los «días no laborables con fines turísticos» (puentes) de 2027 todavía no estaban
//    publicados al hacer esta lista: cuando salgan se agregan en Ajustes → Feriados, a mano o con
//    un .json (cada año se puede traer la lista nueva sin actualizar la app).
//  · FECHAS ESPECIALES (no son feriado, solo para acordarse): Día de la Madre (3.er domingo de
//    octubre), del Padre (3.er domingo de junio), de las Infancias (3.er domingo de agosto),
//    del Amigo, San Valentín, Primavera, Nochebuena y Fin de año. Se calculan solas para
//    cualquier año y se pueden ocultar en Ajustes.
// =====================================================================================

import 'modelo.dart';

enum ClaseFecha { feriado, noLaborable, especial }

class FechaFija {
  const FechaFija(this.fecha, this.nombre, this.clase);
  /// «2027-05-25»
  final String fecha;
  final String nombre;
  final ClaseFecha clase;

  Map<String, dynamic> toJson() => {'fecha': fecha, 'nombre': nombre, 'clase': clase.name};

  static FechaFija? leer(Object? d) {
    if (d is! Map) return null;
    final f = '${d['fecha'] ?? ''}';
    final n = '${d['nombre'] ?? ''}'.trim();
    if (diaDe(f) == null || n.isEmpty || n.length > 120) return null;
    final c = ClaseFecha.values.where((x) => x.name == d['clase']).firstOrNull ?? ClaseFecha.feriado;
    return FechaFija(f, n, c);
  }
}

const _f = ClaseFecha.feriado, _nl = ClaseFecha.noLaborable;

/// Los feriados que vienen con la app.
const feriadosDeFabrica = <FechaFija>[
  // ── 2026 ──
  FechaFija('2026-01-01', 'Año Nuevo', _f),
  FechaFija('2026-02-16', 'Carnaval', _f),
  FechaFija('2026-02-17', 'Carnaval', _f),
  FechaFija('2026-03-23', 'Día no laborable (turístico)', _nl),
  FechaFija('2026-03-24', 'Día de la Memoria por la Verdad y la Justicia', _f),
  FechaFija('2026-04-02', 'Día del Veterano y de los Caídos en Malvinas', _f),
  FechaFija('2026-04-03', 'Viernes Santo', _f),
  FechaFija('2026-05-01', 'Día del Trabajador', _f),
  FechaFija('2026-05-25', 'Revolución de Mayo', _f),
  FechaFija('2026-06-15', 'Paso a la Inmortalidad de Martín Miguel de Güemes', _f),
  FechaFija('2026-06-20', 'Paso a la Inmortalidad de Manuel Belgrano', _f),
  FechaFija('2026-07-09', 'Día de la Independencia', _f),
  FechaFija('2026-07-10', 'Día no laborable (turístico)', _nl),
  FechaFija('2026-08-17', 'Paso a la Inmortalidad de José de San Martín', _f),
  FechaFija('2026-10-12', 'Día del Respeto a la Diversidad Cultural', _f),
  FechaFija('2026-11-23', 'Día de la Soberanía Nacional', _f),
  FechaFija('2026-12-07', 'Día no laborable (turístico)', _nl),
  FechaFija('2026-12-08', 'Inmaculada Concepción de María', _f),
  FechaFija('2026-12-25', 'Navidad', _f),
  // ── 2027 ── (calendario oficial; los turísticos, cuando se publiquen)
  FechaFija('2027-01-01', 'Año Nuevo', _f),
  FechaFija('2027-02-08', 'Carnaval', _f),
  FechaFija('2027-02-09', 'Carnaval', _f),
  FechaFija('2027-03-24', 'Día de la Memoria por la Verdad y la Justicia', _f),
  FechaFija('2027-03-25', 'Jueves Santo (no laborable)', _nl),
  FechaFija('2027-03-26', 'Viernes Santo', _f),
  FechaFija('2027-04-02', 'Día del Veterano y de los Caídos en Malvinas', _f),
  FechaFija('2027-05-01', 'Día del Trabajador', _f),
  FechaFija('2027-05-25', 'Revolución de Mayo', _f),
  FechaFija('2027-06-20', 'Paso a la Inmortalidad de Manuel Belgrano', _f),
  FechaFija('2027-06-21', 'Paso a la Inmortalidad de Martín Miguel de Güemes', _f),
  FechaFija('2027-07-09', 'Día de la Independencia', _f),
  FechaFija('2027-08-16', 'Paso a la Inmortalidad de José de San Martín', _f),
  FechaFija('2027-10-11', 'Día del Respeto a la Diversidad Cultural', _f),
  FechaFija('2027-11-20', 'Día de la Soberanía Nacional', _f),
  FechaFija('2027-12-08', 'Inmaculada Concepción de María', _f),
  FechaFija('2027-12-25', 'Navidad', _f),
];

/// El n-ésimo domingo de un mes («3.er domingo de octubre»).
DateTime enesimoDomingo(int anio, int mes, int n) {
  final primero = DateTime(anio, mes, 1);
  final hasta = (DateTime.sunday - primero.weekday) % 7;
  return DateTime(anio, mes, 1 + hasta + 7 * (n - 1));
}

/// Las fechas especiales de un año (no feriados).
List<FechaFija> especialesDe(int anio) {
  String d(DateTime x) => isoDia(x);
  const e = ClaseFecha.especial;
  return [
    FechaFija('$anio-02-14', 'San Valentín', e),
    FechaFija(d(enesimoDomingo(anio, 6, 3)), 'Día del Padre', e),
    FechaFija('$anio-07-20', 'Día del Amigo', e),
    FechaFija(d(enesimoDomingo(anio, 8, 3)), 'Día de las Infancias', e),
    FechaFija('$anio-09-21', 'Día de la Primavera', e),
    FechaFija(d(enesimoDomingo(anio, 10, 3)), 'Día de la Madre', e),
    FechaFija('$anio-12-24', 'Nochebuena', e),
    FechaFija('$anio-12-31', 'Fin de año', e),
  ];
}
