// =====================================================================================
//  AGENDA — todos los datos de Calendario JB y lo que se puede hacer con ellos
// =====================================================================================
//  · Eventos (trabajos, personales, cumpleaños, recordatorios), contactos, lugares, «hechos»
//    (lo que quedó de los trabajos terminados, 30 días) y feriados agregados a mano.
//  · Se guarda sola en cada cambio (lib/datos/almacen.dart) y se sincroniza elemento por elemento
//    con el otro aparato (lib/datos/red.dart + sincro.dart): cada cosa tiene su «marca» (hora del
//    último cambio) y lo borrado queda anotado en [borrados] para no resucitar.
//  · LA AGENDA ES PARA EL MOMENTO (pedido de Javier): un trabajo hecho se BORRA del calendario
//    (queda una línea en «Hechos» 30 días, para acordarse qué cobró) y lo borrado va a la papelera
//    30 días. Así nunca se junta una agenda inmensa de trabajos viejos.
//  · «¿Qué pasó?» ([paraRevisar]): un trabajo de una sola vez cuya hora ya pasó y sigue en el
//    calendario. Se contesta en lib/ui/revisar.dart: Lo hice (¿cobraste?) / Pasó para otro día /
//    Se canceló.
//  · Contactos y lugares: se APRENDEN solos de cada trabajo que guardás (como los frecuentes de
//    Serie JB, con el mismo formato) y se pueden traer de un respaldo de Serie JB o Presupuestos.
// =====================================================================================

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'almacen.dart';
import 'feriados.dart';
import 'modelo.dart';

const tipoRespaldo = 'calendario_jb_v1';

/// Lo que se ve en un día: un evento (en ese día) o una fecha fija (feriado / especial).
class Ocurrencia {
  Ocurrencia.deEvento(this.dia, Evento e)
      : evento = e,
        fija = null;
  Ocurrencia.deFecha(this.dia, FechaFija f)
      : fija = f,
        evento = null;
  final DateTime dia;
  final Evento? evento;
  final FechaFija? fija;

  String get titulo {
    final e = evento;
    if (e == null) return fija!.nombre;
    if (e.tipo == TipoEvento.cumple && e.anioNacimiento > 0) return '${e.titulo} (cumple ${dia.year - e.anioNacimiento})';
    if (e.tipo == TipoEvento.fecha && e.anioNacimiento > 0 && dia.year > e.anioNacimiento) {
      final n = dia.year - e.anioNacimiento;
      return '${e.titulo} (${n == 1 ? '1 año' : '$n años'})';
    }
    return e.titulo;
  }

  /// Para ordenar dentro del día: feriados arriba, después todo el día, después por hora.
  int get orden {
    if (fija != null) return fija!.clase == ClaseFecha.especial ? 1 : 0;
    final m = minutosDe(evento!.horaInicio);
    return m == null ? 2 : 10 + m;
  }

  DateTime get inicio => evento?.inicioEn(dia) ?? dia;
}

class Agenda extends ChangeNotifier {
  Agenda({this.almacen});
  final Almacen? almacen;

  // ── Datos ──
  final eventos = <String, Evento>{};
  List<Contacto> contactos = [];
  List<Lugar> lugares = [];
  List<Hecho> hechos = [];
  /// Feriados agregados a mano o importados (los de fábrica están en feriados.dart).
  List<FechaFija> feriadosExtra = [];
  int savedAt = 0;
  String? avisoInicio;

  // ── Preferencias de ESTE aparato (no viajan) ──
  String modoTema = 'auto';
  bool verEspeciales = true;
  /// Aviso que se propone al crear un evento (minutos antes).
  int avisoPorDefecto = 60;
  /// Lo de la agenda que ya pasó se borra solo a los tantos días (0 = nunca). Mientras tanto se ve
  /// en gris con un ✓.
  int diasBorrar = 7;
  /// La semana empieza el domingo (como Google Calendar) o el lunes. Viaja al widget.
  bool semanaDomingo = true;
  /// Celular: la notificación fija que mantiene la app despierta (lib/datos/sistema.dart).
  bool siempreActiva = true;
  /// Celular: traer lo que se agenda en Google Calendar (Gemini) y de qué calendarios.
  bool googleActivo = false;
  List<String> googleCalendarios = [];
  /// Lo que entra de Google, ¿como qué tipo?
  TipoEvento tipoGoogle = TipoEvento.trabajo;
  /// «Prompt para la IA» (lib/datos/ia.dart): las instrucciones editadas a mano ('' = las
  /// originales) y si el prompt lleva los contactos / los lugares.
  String promptPropio = '';
  bool iaContactos = true, iaLugares = true;

  /// Lo que entró de Google: id del evento en Calendario JB → «huella de Google|modificado de la
  /// copia». Viaja a la PC (así la PC no lo vuelve a crear) y sirve para saber si Javier tocó la
  /// copia (entonces Google ya no la pisa).
  Map<String, String> google = {};

  // ── Sincronización ──
  Map<String, int> marcas = {};
  Map<String, Map<String, dynamic>> borrados = {};

  /// Cuántas veces se importó un respaldo (Serie JB, lib/serie/frecuentes_calendario.dart: después
  /// de importar se UNEN los contactos con las otras secciones, en vez de tomar lo que faltó como
  /// borrado).
  int importaciones = 0;
  List<Map<String, dynamic>> historial = [];
  Map<String, String> _huellas = {};
  static const diasPapelera = 30, diasHechos = 30, maxHistorial = 60;
  static int Function() reloj = () => DateTime.now().millisecondsSinceEpoch;

  int _cambios = 0;
  int get numeroCambios => _cambios;

  // ===================================================================================
  //  ABRIR / GUARDAR
  // ===================================================================================

  void abrir() {
    final a = almacen;
    if (a == null) {
      cargar(null);
      return;
    }
    final (d, aviso) = a.leer();
    avisoInicio = aviso;
    final p = a.leerPrefs();
    final t = p['tema'];
    modoTema = (t == 'light' || t == 'dark') ? t as String : 'auto';
    verEspeciales = p['especiales'] != false;
    final av = p['avisoPorDefecto'];
    avisoPorDefecto = av is num && av >= 0 && av <= 60 * 24 * 7 ? av.toInt() : 60;
    semanaDomingo = p['semanaDomingo'] != false;
    final db = p['diasBorrar'];
    diasBorrar = db is num && db >= 0 && db <= 365 ? db.toInt() : 7;
    siempreActiva = p['siempreActiva'] != false;
    googleActivo = p['googleActivo'] == true;
    googleCalendarios = [if (p['googleCalendarios'] is List) for (final x in p['googleCalendarios'] as List) '$x'];
    promptPropio = p['promptPropio'] is String ? p['promptPropio'] as String : '';
    iaContactos = p['iaContactos'] != false;
    iaLugares = p['iaLugares'] != false;
    tipoGoogle = TipoEvento.de(p['tipoGoogle'] ?? 'trabajo');
    cargar(d);
    if (_limpiarViejos()) guardarAhora();
    limpiarPasados();
  }

  void cargar(Map<String, dynamic>? d) {
    eventos.clear();
    contactos = [];
    lugares = [];
    hechos = [];
    feriadosExtra = [];
    google = {};
    marcas = {};
    borrados = {};
    historial = [];
    savedAt = 0;
    if (d != null) {
      for (final x in (d['eventos'] is List ? d['eventos'] as List : const [])) {
        final e = Evento.leer(x);
        if (e != null) eventos[e.id] = e;
      }
      contactos = (d['contactos'] is List ? d['contactos'] as List : const []).map(Contacto.leer).whereType<Contacto>().toList();
      lugares = (d['lugares'] is List ? d['lugares'] as List : const []).map(Lugar.leer).whereType<Lugar>().toList();
      hechos = (d['hechos'] is List ? d['hechos'] as List : const []).map(Hecho.leer).whereType<Hecho>().toList();
      feriadosExtra = (d['feriados'] is List ? d['feriados'] as List : const []).map(FechaFija.leer).whereType<FechaFija>().toList();
      if (d['google'] is Map) {
        for (final e in (d['google'] as Map).entries) {
          if (idValido.hasMatch('${e.key}') && e.value is String) google['${e.key}'] = e.value as String;
        }
      }
      savedAt = d['savedAt'] is num ? (d['savedAt'] as num).toInt() : 0;
      final sy = d['sync'] is Map ? d['sync'] as Map : null;
      if (sy != null) {
        if (sy['marcas'] is Map) {
          for (final e in (sy['marcas'] as Map).entries) {
            if (e.value is num) marcas['${e.key}'] = (e.value as num).toInt();
          }
        }
        if (sy['borrados'] is Map) {
          for (final e in (sy['borrados'] as Map).entries) {
            if (e.value is Map && (e.value as Map)['t'] is num) borrados['${e.key}'] = Map<String, dynamic>.from(e.value as Map);
          }
        }
        if (sy['historial'] is List) historial = [for (final h in sy['historial'] as List) if (h is Map) Map<String, dynamic>.from(h)];
      }
      if (sy == null && savedAt > 0) {
        for (final k in elementos().keys) {
          marcas[k] = savedAt;
        }
      }
    }
    _huellas = {for (final e in elementos().entries) e.key: jsonEncode(e.value)};
  }

  /// Lo que se guarda y se exporta.
  Map<String, dynamic> snapshot({int? ahora, bool conSync = true}) => {
        'type': tipoRespaldo,
        'app': 'Calendario JB - Javier Boccanera',
        'savedAt': ahora ?? savedAt,
        'eventos': [for (final e in _ordenados()) e.toJson()],
        'contactos': [for (final c in contactos) c.toJson()],
        'lugares': [for (final l in lugares) l.toJson()],
        'hechos': [for (final h in hechos) h.toJson()],
        'feriados': [for (final f in feriadosExtra) f.toJson()],
        if (google.isNotEmpty) 'google': google,
        if (conSync) 'sync': {'version': 1, 'marcas': marcas, 'borrados': borrados, 'historial': historial},
      };

  List<Evento> _ordenados() => eventos.values.toList()..sort((a, b) => '${a.fecha}${a.horaInicio}'.compareTo('${b.fecha}${b.horaInicio}'));

  /// El respaldo .json (sin la parte de la sincronización).
  String respaldoTexto() => const JsonEncoder.withIndent(' ').convert(snapshot(ahora: DateTime.now().millisecondsSinceEpoch, conSync: false));

  Timer? _tGuardar;
  bool sucio = false;

  /// Cada cambio: marca, avisa a la pantalla y guarda (juntando los cambios seguidos).
  void marcarCambio() {
    refrescarMarcas();
    _cambios++;
    sucio = true;
    notifyListeners();
    _tGuardar?.cancel();
    _tGuardar = Timer(const Duration(milliseconds: 300), guardarAhora);
  }

  Future<void> guardarAhora() async {
    _tGuardar?.cancel();
    final a = almacen;
    if (a == null) {
      sucio = false;
      return;
    }
    try {
      savedAt = DateTime.now().millisecondsSinceEpoch;
      final d = snapshot();
      a.escribir(jsonEncode(d), d);
      sucio = false;
    } catch (_) {}
  }

  void guardarPrefs() => almacen?.escribirPrefs({
        ...?almacen?.leerPrefs(),
        'tema': modoTema,
        'especiales': verEspeciales,
        'avisoPorDefecto': avisoPorDefecto,
        'semanaDomingo': semanaDomingo,
        'diasBorrar': diasBorrar,
        'siempreActiva': siempreActiva,
        'googleActivo': googleActivo,
        'googleCalendarios': googleCalendarios,
        'tipoGoogle': tipoGoogle.name,
        'promptPropio': promptPropio,
        'iaContactos': iaContactos,
        'iaLugares': iaLugares,
      });

  /// «Prompt para la IA»: guardar las instrucciones editadas ('' = volver a las originales) y qué
  /// listas lleva.
  void cambiarPromptIA({String? propio, bool? contactos, bool? lugares}) {
    if (propio != null) promptPropio = propio;
    if (contactos != null) iaContactos = contactos;
    if (lugares != null) iaLugares = lugares;
    guardarPrefs();
    notifyListeners();
  }

  void cambiarDiasBorrar(int d) {
    diasBorrar = d;
    guardarPrefs();
    limpiarPasados();
    notifyListeners();
  }

  void cambiarSemana(bool domingo) {
    semanaDomingo = domingo;
    guardarPrefs();
    notifyListeners();
  }

  void cambiarSiempreActiva(bool si) {
    siempreActiva = si;
    guardarPrefs();
    notifyListeners();
  }

  void cambiarGoogle({bool? activo, List<String>? calendarios, TipoEvento? tipo}) {
    if (activo != null) googleActivo = activo;
    if (calendarios != null) googleCalendarios = calendarios;
    if (tipo != null) tipoGoogle = tipo;
    guardarPrefs();
    notifyListeners();
  }

  void elegirTema(String m) {
    modoTema = m;
    guardarPrefs();
    notifyListeners();
  }

  void cambiarEspeciales(bool v) {
    verEspeciales = v;
    guardarPrefs();
    notifyListeners();
  }

  void cambiarAvisoPorDefecto(int m) {
    avisoPorDefecto = m;
    guardarPrefs();
    notifyListeners();
  }

  /// Vuelve a leer el archivo si lo cambió otro (no pasa normalmente; por las dudas).
  bool recargarSiCambioAfuera() {
    final a = almacen;
    if (a == null || !a.cambioAfuera()) return false;
    final (d, _) = a.leer();
    if (d == null) return false;
    cargar(d);
    _cambios++;
    notifyListeners();
    return true;
  }

  /// Hechos de más de 30 días y lo borrado de más de 30 días se van solos. true si sacó algo.
  bool _limpiarViejos() {
    final limite = DateTime.now().millisecondsSinceEpoch - diasHechos * 86400000;
    final antes = hechos.length;
    hechos.removeWhere((h) => h.cuando < limite);
    final limB = DateTime.now().millisecondsSinceEpoch - diasPapelera * 86400000;
    var cambio = hechos.length != antes;
    borrados.updateAll((k, b) {
      if (k.startsWith('e:') && b['v'] != null && (b['t'] as num) < limB) {
        cambio = true;
        return {'t': b['t'], 'purgado': true};
      }
      return b;
    });
    // (las marcas de lo purgado hace más de un año ya no hacen falta)
    final limP = DateTime.now().millisecondsSinceEpoch - 365 * 86400000;
    borrados.removeWhere((k, b) => b['v'] == null && (b['t'] as num) < limP);
    if (cambio) refrescarMarcas();
    return cambio;
  }

  // ===================================================================================
  //  SINCRONIZACIÓN (mismo esquema que Serie JB)
  // ===================================================================================

  Map<String, Object?> elementos() => {
        for (final e in eventos.values) 'e:${e.id}': e.toJson(),
        for (final c in contactos) 'c:${c.id}': c.toJson(),
        for (final l in lugares) 'l:${l.id}': l.toJson(),
        for (final h in hechos) 'h:${h.id}': h.toJson(),
        for (final f in feriadosExtra) 'f:${f.fecha}|${f.nombre}': f.toJson(),
        for (final g in google.entries) 'g:${g.key}': {'h': g.value},
      };

  void refrescarMarcas([int? ahora]) {
    final t = ahora ?? reloj();
    final nuevas = <String, String>{};
    elementos().forEach((k, v) {
      final h = jsonEncode(v);
      nuevas[k] = h;
      if (_huellas[k] != h) {
        marcas[k] = t;
        borrados.remove(k);
      }
    });
    for (final k in _huellas.keys) {
      if (nuevas.containsKey(k)) continue;
      // los eventos quedan en la PAPELERA con todo lo que tenían; lo demás, solo la hora
      // (los eventos quedan en la papelera con todo; de contactos y lugares se guarda qué eran
      // para no volver a «aprenderlos» solos)
      borrados[k] = {'t': t, if (k.startsWith('e:') || k.startsWith('c:') || k.startsWith('l:')) 'v': jsonDecode(_huellas[k]!)};
      marcas.remove(k);
    }
    _huellas = nuevas;
  }

  bool get virgen => eventos.isEmpty && contactos.isEmpty && lugares.isEmpty && borrados.isEmpty && marcas.values.every((m) => m == 0);

  Map<String, dynamic> estadoSincro() {
    refrescarMarcas();
    return {
      'items': {for (final e in elementos().entries) e.key: {'m': marcas[e.key] ?? 0, 'v': e.value}},
      'borrados': borrados,
      'historial': historial,
      if (virgen) 'virgen': true,
    };
  }

  void aplicarEstadoSincro(Map<String, dynamic> est) {
    final items = <String, Map>{
      if (est['items'] is Map)
        for (final e in (est['items'] as Map).entries)
          if (e.value is Map && (e.value as Map)['m'] is num && (e.value as Map)['v'] is Map) '${e.key}': e.value as Map,
    };
    List<Object?> de(String pre) => [for (final e in items.entries) if (e.key.startsWith(pre)) e.value['v']];
    cargar({
      'type': tipoRespaldo,
      'savedAt': savedAt,
      'eventos': de('e:'),
      'contactos': de('c:'),
      'lugares': de('l:'),
      'hechos': de('h:'),
      'feriados': de('f:'),
      'google': {
        for (final e in items.entries)
          if (e.key.startsWith('g:') && (e.value['v'] as Map)['h'] is String) e.key.substring(2): (e.value['v'] as Map)['h'],
      },
      'sync': {
        'marcas': {for (final e in items.entries) e.key: (e.value['m'] as num).toInt()},
        'borrados': est['borrados'] is Map ? est['borrados'] : {},
        'historial': est['historial'] is List ? est['historial'] : [],
      },
    });
    _cambios++;
    sucio = true;
    notifyListeners();
    guardarAhora();
  }

  // ===================================================================================
  //  CONSULTAS
  // ===================================================================================

  /// Feriados y fechas especiales de un día.
  List<FechaFija> fechasDe(DateTime d) {
    final iso = isoDia(d);
    return [
      for (final f in feriadosDeFabrica) if (f.fecha == iso) f,
      for (final f in feriadosExtra) if (f.fecha == iso) f,
      if (verEspeciales)
        for (final f in especialesDe(d.year)) if (f.fecha == iso) f,
    ];
  }

  bool esFeriado(DateTime d) => fechasDe(d).any((f) => f.clase != ClaseFecha.especial);

  /// Todo lo de un día, ordenado.
  List<Ocurrencia> delDia(DateTime d) {
    final dia = DateTime(d.year, d.month, d.day);
    final l = <Ocurrencia>[
      for (final f in fechasDe(dia)) Ocurrencia.deFecha(dia, f),
      for (final e in eventos.values) if (e.caeEl(dia)) Ocurrencia.deEvento(dia, e),
    ];
    l.sort((a, b) => a.orden.compareTo(b.orden));
    return l;
  }

  /// Lo que viene: desde ahora, los próximos [dias] días (sin las fechas especiales).
  List<Ocurrencia> proximos({int dias = 30, DateTime? ahora, bool conFeriados = true}) {
    final h = ahora ?? DateTime.now();
    final hoy = DateTime(h.year, h.month, h.day);
    final out = <Ocurrencia>[];
    for (var i = 0; i <= dias; i++) {
      final d = DateTime(hoy.year, hoy.month, hoy.day + i);
      for (final o in delDia(d)) {
        if (o.fija != null && (!conFeriados || o.fija!.clase == ClaseFecha.especial)) continue;
        // (hoy: lo que ya terminó no es «lo que viene»)
        if (i == 0 && o.evento != null && !o.evento!.todoElDia && o.evento!.finEn(d).isBefore(h)) continue;
        out.add(o);
      }
    }
    return out;
  }

  /// ¿Ya pasó? (lo de la agenda, de una sola vez, cuya hora de fin ya pasó: se muestra en gris
  /// con un ✓). Lo «para recordar» nunca «pasa».
  static bool yaPaso(Ocurrencia o, DateTime ahora) {
    final e = o.evento;
    if (e == null || e.permanente) return false;
    return e.todoElDia ? o.dia.isBefore(DateTime(ahora.year, ahora.month, ahora.day)) : !e.finEn(o.dia).isAfter(ahora);
  }

  /// LO QUE SE BORRA SOLO: lo de la agenda (de una sola vez, trabajos incluidos) que pasó hace más
  /// de [diasBorrar] días (va a la papelera 30 días, por las dudas). La agenda es para acordarse:
  /// lo que queda va al Registro de Trabajo. Devuelve cuántos se sacaron.
  int limpiarPasados({DateTime? ahora}) {
    if (diasBorrar <= 0) return 0;
    final h = ahora ?? DateTime.now();
    final limite = DateTime(h.year, h.month, h.day - diasBorrar + 1);
    final viejos = [
      for (final e in eventos.values)
        if (!e.permanente && (diaDe(e.fecha)?.isBefore(limite) ?? false)) e.id,
    ];
    for (final id in viejos) {
      eventos.remove(id);
    }
    if (viejos.isNotEmpty) marcarCambio();
    return viejos.length;
  }

  /// «¿Qué pasó?»: trabajos de una sola vez cuya hora ya pasó (los últimos 60 días).
  List<Ocurrencia> paraRevisar({DateTime? ahora}) {
    final h = ahora ?? DateTime.now();
    final out = <Ocurrencia>[];
    for (final e in eventos.values) {
      if (e.tipo != TipoEvento.trabajo || e.repetir != Repetir.nunca) continue;
      final d = diaDe(e.fecha);
      if (d == null || h.difference(d).inDays > 60) continue;
      if (e.finEn(d).isBefore(h)) out.add(Ocurrencia.deEvento(d, e));
    }
    out.sort((a, b) => a.inicio.compareTo(b.inicio));
    return out;
  }

  /// Cuántas cosas hay cada día de un mes (para los puntitos del calendario).
  Map<int, List<Ocurrencia>> delMes(int anio, int mes) {
    final dias = DateTime(anio, mes + 1, 0).day;
    return {for (var d = 1; d <= dias; d++) d: delDia(DateTime(anio, mes, d))};
  }

  // ===================================================================================
  //  CAMBIOS
  // ===================================================================================

  void guardarEvento(Evento e) {
    // (siempre mayor que antes: así se nota que se tocó, aunque sea en el mismo milisegundo)
    final ahora = DateTime.now().millisecondsSinceEpoch;
    e.modificado = ahora > e.modificado ? ahora : e.modificado + 1;
    eventos[e.id] = e;
    aprenderDe(e);
    marcarCambio();
  }

  /// Borra un evento (va a la papelera 30 días). Devuelve el borrado, para «Deshacer».
  Evento? borrarEvento(String id) {
    final e = eventos.remove(id);
    if (e != null) marcarCambio();
    return e;
  }

  void deshacerBorrado(Evento e) {
    eventos[e.id] = e;
    marcarCambio();
  }

  /// Trabajo hecho: se anota en «Hechos» (30 días) y SE BORRA del calendario.
  void marcarHecho(Evento e, {int cobro = 0, bool cobrado = true, String nota = ''}) {
    hechos.insert(
        0,
        Hecho(
          titulo: e.titulo,
          fecha: e.fecha,
          lugar: e.lugarTexto,
          contacto: e.contacto,
          cobro: cobro,
          cobrado: cobrado,
          nota: nota,
        ));
    eventos.remove(e.id);
    // (lo hecho no va a la papelera: ya quedó en «Hechos»)
    refrescarMarcas();
    final b = borrados['e:${e.id}'];
    if (b != null) borrados['e:${e.id}'] = {'t': b['t'], 'purgado': true};
    marcarCambio();
  }

  void quitarHecho(Hecho h) {
    hechos.removeWhere((x) => x.id == h.id);
    marcarCambio();
  }

  void cambiarHecho(Hecho h, {required bool cobrado, int? cobro}) {
    h.cobrado = cobrado;
    if (cobro != null) h.cobro = cobro;
    marcarCambio();
  }

  /// Pasó para otro día.
  void reprogramar(Evento e, DateTime dia, {String? horaInicio, String? horaFin}) {
    e.fecha = isoDia(dia);
    if (horaInicio != null) e.horaInicio = horaInicio;
    if (horaFin != null) e.horaFin = horaFin;
    guardarEvento(e);
  }

  /// La papelera: eventos borrados (los más recientes primero).
  List<(String, int, Evento)> papelera() {
    final out = <(String, int, Evento)>[];
    borrados.forEach((k, b) {
      if (!k.startsWith('e:') || b['v'] is! Map) return;
      final e = Evento.leer(b['v']);
      if (e != null) out.add((k, (b['t'] as num).toInt(), e));
    });
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return out;
  }

  bool restaurar(String clave) {
    final b = borrados[clave];
    if (b == null || b['v'] is! Map) return false;
    final e = Evento.leer(b['v']);
    if (e == null) return false;
    e.modificado = DateTime.now().millisecondsSinceEpoch;
    eventos[e.id] = e;
    marcarCambio();
    return true;
  }

  void borrarDefinitivo(String clave) {
    final b = borrados[clave];
    if (b == null) return;
    borrados[clave] = {'t': b['t'], 'purgado': true};
    marcarCambio();
  }

  void vaciarPapelera() {
    var n = 0;
    borrados.updateAll((k, b) {
      if (!k.startsWith('e:') || b['v'] == null) return b;
      n++;
      return {'t': b['t'], 'purgado': true};
    });
    if (n > 0) marcarCambio();
  }

  // ── Feriados agregados ──
  void agregarFeriado(FechaFija f) {
    if (feriadosExtra.any((x) => x.fecha == f.fecha && x.nombre == f.nombre)) return;
    feriadosExtra.add(f);
    feriadosExtra.sort((a, b) => a.fecha.compareTo(b.fecha));
    marcarCambio();
  }

  void quitarFeriado(FechaFija f) {
    feriadosExtra.removeWhere((x) => x.fecha == f.fecha && x.nombre == f.nombre);
    marcarCambio();
  }

  // ===================================================================================
  //  CONTACTOS Y LUGARES (se aprenden solos de los trabajos)
  // ===================================================================================

  Lugar? lugarDe(String calle, String altura) {
    final k = claveLugar(calle, altura);
    return lugares.where((l) => l.clave == k).firstOrNull;
  }

  Contacto? contactoPorNombre(String nombre) {
    final n = normal(nombre);
    if (n.isEmpty) return null;
    return contactos.where((c) => normal(c.nombre) == n).firstOrNull;
  }

  /// Un trabajo nuevo con un lugar o un contacto que no estaban: quedan guardados (sin pisar lo
  /// que ya tenían: solo se completa lo que faltaba).
  /// ¿Ese contacto / lugar se eliminó a mano? (entonces no se vuelve a aprender solo)
  bool _eliminado(String prefijo, bool Function(Map v) igual) => borrados.entries.any((b) => b.key.startsWith(prefijo) && b.value['v'] is Map && igual(b.value['v'] as Map));

  void aprenderDe(Evento e) {
    if (e.tipo == TipoEvento.cumple || e.tipo == TipoEvento.fecha) return;
    if (e.tieneLugar && e.altura.trim().isNotEmpty) {
      final l = lugarDe(e.calle, e.altura);
      if (l == null && _eliminado('l:', (v) => claveLugar('${v['calle'] ?? ''}', '${v['altura'] ?? ''}') == claveLugar(e.calle, e.altura))) {
        // (eliminado a mano: no vuelve)
      } else if (l == null) {
        lugares.add(Lugar(calle: e.calle.trim(), altura: e.altura.trim(), link: e.link.trim()));
      } else if (l.link.isEmpty && e.link.trim().isNotEmpty) {
        l.link = e.link.trim();
        l.modificado = DateTime.now().millisecondsSinceEpoch;
      }
    }
    if (e.contacto.trim().isNotEmpty) {
      final c = contactoPorNombre(e.contacto);
      if (c == null && _eliminado('c:', (v) => normal('${v['nombre'] ?? ''}') == normal(e.contacto))) {
        // (eliminado a mano: no vuelve)
      } else if (c == null) {
        contactos.add(Contacto(
          nombre: e.contacto.trim(),
          telefono: e.telefono.trim(),
          direcciones: [if (e.tieneLugar) Direccion(calle: e.calle.trim(), altura: e.altura.trim())],
        ));
      } else {
        var cambio = false;
        if (c.telefono.isEmpty && e.telefono.trim().isNotEmpty) {
          c.telefono = e.telefono.trim();
          cambio = true;
        }
        if (e.tieneLugar && !c.direcciones.any((d) => d.clave == claveLugar(e.calle, e.altura))) {
          c.direcciones.add(Direccion(calle: e.calle.trim(), altura: e.altura.trim()));
          cambio = true;
        }
        if (cambio) c.modificado = DateTime.now().millisecondsSinceEpoch;
      }
    }
  }

  void guardarContacto(Contacto c) {
    c.modificado = DateTime.now().millisecondsSinceEpoch;
    final i = contactos.indexWhere((x) => x.id == c.id);
    if (i < 0) {
      contactos.add(c);
    } else {
      contactos[i] = c;
    }
    marcarCambio();
  }

  void eliminarContacto(Contacto c) {
    contactos.removeWhere((x) => x.id == c.id);
    marcarCambio();
  }

  /// Los contactos que tienen una dirección en ese lugar.
  List<Contacto> contactosEn(Lugar l) => [for (final c in contactos) if (c.direcciones.any((d) => d.clave == l.clave)) c];

  /// Lo que hay en la agenda con ese contacto / en ese lugar (para las ventanas de Serie JB).
  List<Evento> eventosDe(Contacto c) => [for (final e in eventos.values) if (normal(e.contacto) == normal(c.nombre)) e];
  List<Evento> eventosEn(Lugar l) => [for (final e in eventos.values) if (e.tieneLugar && claveLugar(e.calle, e.altura) == l.clave) e];

  /// Guarda un lugar. Si se corrigió la calle o la altura ([claveVieja]), las direcciones de sus
  /// contactos se corrigen con él (como en Serie JB).
  void guardarLugar(Lugar l, {String? claveVieja}) {
    if (claveVieja != null && claveVieja != l.clave) {
      for (final c in contactos) {
        for (final d in c.direcciones) {
          if (d.clave == claveVieja) {
            d
              ..calle = l.calle
              ..altura = l.altura;
            c.modificado = DateTime.now().millisecondsSinceEpoch;
          }
        }
      }
    }
    l.modificado = DateTime.now().millisecondsSinceEpoch;
    final i = lugares.indexWhere((x) => x.id == l.id);
    if (i < 0) {
      lugares.add(l);
    } else {
      lugares[i] = l;
    }
    marcarCambio();
  }

  void eliminarLugar(Lugar l) {
    lugares.removeWhere((x) => x.id == l.id);
    marcarCambio();
  }

  // ===================================================================================
  //  GOOGLE CALENDAR (lo que se agenda con Gemini) — solo en el celular
  // ===================================================================================

  /// Trae los eventos de Google Calendar entre [desde] y [hasta] (vienen de
  /// android/.../CalendarioGoogle.kt). Reglas:
  ///  · uno nuevo → se crea en Calendario JB (como [tipoGoogle], con el aviso de siempre);
  ///  · uno que cambió en Google → se actualiza, SALVO que Javier haya tocado la copia en
  ///    Calendario JB (entonces manda lo de JB);
  ///  · uno que se borró en Google → se saca, salvo que la copia se haya tocado;
  ///  · uno que se borró o se marcó «hecho» en Calendario JB NO vuelve a entrar.
  /// Nunca se cambia nada en Google. Devuelve cuántas cosas cambiaron.
  int importarGoogle(List<Map> lista, {required DateTime desde, required DateTime hasta}) {
    var n = 0;
    final antes = jsonEncode(google);
    final vistos = <String>{};
    for (final m in lista) {
      final gid = '${m['id'] ?? ''}'.replaceAll(RegExp(r'[^0-9A-Za-z]'), '');
      final ini = m['inicio'], fin = m['fin'];
      final titulo = '${m['titulo'] ?? ''}'.trim();
      if (gid.isEmpty || ini is! num || titulo.isEmpty) continue;
      final todoElDia = m['todoElDia'] == true;
      // (los de todo el día vienen en hora UTC)
      final i = todoElDia ? DateTime.fromMillisecondsSinceEpoch(ini.toInt(), isUtc: true) : DateTime.fromMillisecondsSinceEpoch(ini.toInt());
      final f = fin is num ? (todoElDia ? DateTime.fromMillisecondsSinceEpoch(fin.toInt(), isUtc: true) : DateTime.fromMillisecondsSinceEpoch(fin.toInt())) : i;
      String hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
      final fecha = isoDia(DateTime(i.year, i.month, i.day));
      // los que se repiten vienen uno por día: cada día es un evento aparte
      final id = m['repite'] == true ? 'g${gid}_${fecha.replaceAll('-', '')}' : 'g$gid';
      if (!idValido.hasMatch(id)) continue;
      vistos.add(id);
      final mismoDia = f.year == i.year && f.month == i.month && f.day == i.day;
      final datos = {
        'titulo': titulo,
        'fecha': fecha,
        'hi': todoElDia ? '' : hhmm(i),
        'hf': todoElDia || !mismoDia || !f.isAfter(i) ? '' : hhmm(f),
        'lugar': '${m['lugar'] ?? ''}'.trim(),
        'notas': '${m['notas'] ?? ''}'.trim(),
      };
      final huella = sha1.convert(utf8.encode(jsonEncode(datos))).toString().substring(0, 12);
      final reg = google[id];
      final e = eventos[id];
      void llenar(Evento x) {
        x
          ..titulo = titulo.length > 200 ? titulo.substring(0, 200) : titulo
          ..fecha = fecha
          ..horaInicio = datos['hi']!
          ..horaFin = datos['hf']!
          ..calle = datos['lugar']!.length > 120 ? datos['lugar']!.substring(0, 120) : datos['lugar']!
          ..altura = ''
          ..notas = datos['notas']!.length > 2000 ? datos['notas']!.substring(0, 2000) : datos['notas']!;
      }

      if (reg == null) {
        if (borrados.containsKey('e:$id') || e != null) {
          google[id] = '$huella|0';
          continue;
        }
        final nuevo = Evento(id: id, tipo: tipoGoogle == TipoEvento.cumple ? TipoEvento.personal : tipoGoogle, fecha: fecha, avisos: [avisoPorDefecto]);
        llenar(nuevo);
        eventos[id] = nuevo;
        aprenderDe(nuevo);
        google[id] = '$huella|${nuevo.modificado}';
        n++;
        continue;
      }
      final partes = reg.split('|');
      if (partes.first == huella) continue;
      if (e != null && partes.length > 1 && partes[1] == '${e.modificado}') {
        llenar(e);
        e.modificado = DateTime.now().millisecondsSinceEpoch;
        google[id] = '$huella|${e.modificado}';
        n++;
      } else {
        google[id] = '$huella|${partes.length > 1 ? partes[1] : '0'}';
      }
    }
    // lo que ya no está en Google (dentro de las fechas que se miraron)
    final d0 = isoDia(desde), d1 = isoDia(hasta);
    for (final id in google.keys.toList()) {
      if (vistos.contains(id)) continue;
      final e = eventos[id];
      if (e == null) {
        // (ya no está ni en Google ni en Calendario JB: no hace falta acordarse)
        google.remove(id);
        continue;
      }
      if (e.fecha.compareTo(d0) < 0 || e.fecha.compareTo(d1) > 0) continue;
      final partes = google[id]!.split('|');
      if (partes.length > 1 && partes[1] == '${e.modificado}') {
        eventos.remove(id);
        n++;
      }
      google.remove(id);
    }
    if (n > 0 || jsonEncode(google) != antes) marcarCambio();
    return n;
  }

  // ===================================================================================
  //  IMPORTAR
  // ===================================================================================

  /// Lee un .json: un respaldo de Calendario JB, uno de Serie JB / Presupuestos (trae sus
  /// contactos y lugares) o una lista de feriados. [reemplazar]: solo para el de Calendario JB.
  /// Devuelve qué entró, en palabras, o lanza FormatException si no se entiende.
  String importar(String texto, {bool reemplazar = false}) {
    // (AUDITORÍA dic 2026: la cuenta de importaciones sube ANTES de tocar nada. Serie JB
    //  —lib/serie/frecuentes_calendario.dart— escucha cada cambio: si la cuenta subía después,
    //  el primer aviso de «Reemplazar» se tomaba como contactos BORRADOS a mano y se borraban
    //  también en Presupuestos y en Trabajo. Con la cuenta ya subida, después de importar se
    //  UNEN, que nunca borra.)
    importaciones++;
    try {
      return _importar(texto, reemplazar: reemplazar);
    } finally {
      notifyListeners();
    }
  }

  /// El MISMO evento ya agendado con otro id (mismo tipo, mismo título —sin importar mayúsculas
  /// ni acentos—, misma hora y el mismo día; o el mismo día del año, si se repite todos los
  /// años). Lo usan «Importar → Sumar» y «Pegar de la IA» para no duplicar.
  Evento? equivalente(Evento e) {
    final t = normal(e.titulo);
    String diaDelAnio(String f) => f.length >= 10 ? f.substring(5, 10) : f;
    for (final x in eventos.values) {
      if (x.id == e.id || x.tipo != e.tipo || x.repetir != e.repetir || x.horaInicio != e.horaInicio || normal(x.titulo) != t) continue;
      if (x.fecha == e.fecha) return x;
      if (x.repetir == Repetir.anual && diaDelAnio(x.fecha) == diaDelAnio(e.fecha)) return x;
    }
    return null;
  }

  String _importar(String texto, {bool reemplazar = false}) {
    final Object? d;
    try {
      d = jsonDecode(texto.replaceFirst('\uFEFF', ''));
    } catch (_) {
      throw const FormatException('El archivo no es un .json válido.');
    }
    // lista de feriados: [{fecha, nombre}] o {feriados: [...]} sin eventos
    final listaFer = d is List ? d : (d is Map && d['feriados'] is List && d['eventos'] == null && d['type'] == null ? d['feriados'] as List : null);
    if (listaFer != null) {
      var n = 0;
      for (final x in listaFer.take(500)) {
        final f = FechaFija.leer(x);
        if (f == null || feriadosExtra.any((y) => y.fecha == f.fecha && y.nombre == f.nombre) || feriadosDeFabrica.any((y) => y.fecha == f.fecha && y.nombre == f.nombre)) continue;
        feriadosExtra.add(f);
        n++;
      }
      if (n == 0) throw const FormatException('No había feriados nuevos en el archivo.');
      feriadosExtra.sort((a, b) => a.fecha.compareTo(b.fecha));
      marcarCambio();
      return '$n ${n == 1 ? 'feriado agregado' : 'feriados agregados'}';
    }
    if (d is! Map) throw const FormatException('Ese archivo no es de Calendario JB, Serie JB ni Presupuestos JB.');
    if (d['type'] == tipoRespaldo) {
      try {
        almacen?.copiaAntesDeImportar();
      } catch (_) {}
      if (reemplazar) {
        final antes = Map<String, Object?>.from(elementos());
        cargarSinSync(d.cast<String, dynamic>());
        // (para la sincronización: lo de ahora que no está en el respaldo cuenta como borrado —los
        //  eventos van a la papelera—. Los CONTACTOS y LUGARES no: son de todas las secciones de
        //  Serie JB, y si contaran como «eliminados a mano» ya no volverían a unirse desde
        //  Presupuestos y Trabajo, que los siguen teniendo)
        _huellas = {
          for (final e in antes.entries)
            if (!e.key.startsWith('c:') && !e.key.startsWith('l:')) e.key: jsonEncode(e.value),
        };
        marcarCambio();
        return 'Listo: quedó todo como el respaldo (${eventos.length} ${eventos.length == 1 ? 'evento' : 'eventos'})';
      }
      var ne = 0, nc = 0, iguales = 0;
      for (final x in (d['eventos'] is List ? d['eventos'] as List : const [])) {
        final e = Evento.leer(x);
        if (e == null) continue;
        final ya = eventos[e.id];
        // (el mismo cumpleaños o la misma cita ya cargada a mano, con otro id: no se duplica)
        if (ya == null && equivalente(e) != null) {
          iguales++;
          continue;
        }
        if (ya == null || e.modificado > ya.modificado) {
          eventos[e.id] = e;
          ne++;
        }
      }
      for (final x in (d['hechos'] is List ? d['hechos'] as List : const [])) {
        final h = Hecho.leer(x);
        if (h != null && !hechos.any((y) => y.id == h.id)) hechos.add(h);
      }
      for (final x in (d['feriados'] is List ? d['feriados'] as List : const [])) {
        final f = FechaFija.leer(x);
        if (f != null && !feriadosExtra.any((y) => y.fecha == f.fecha && y.nombre == f.nombre)) feriadosExtra.add(f);
      }
      nc = _sumarFrecuentes(d);
      // (lo que vino de Google Calendar: así no se vuelve a traer como nuevo)
      if (d['google'] is Map) {
        for (final g in (d['google'] as Map).entries) {
          if (idValido.hasMatch('${g.key}') && g.value is String) google.putIfAbsent('${g.key}', () => g.value as String);
        }
      }
      marcarCambio();
      return 'Sumado: $ne ${ne == 1 ? 'evento' : 'eventos'}${nc > 0 ? ' y $nc ${nc == 1 ? 'contacto o lugar' : 'contactos o lugares'}' : ''}${iguales > 0 ? ' ($iguales ya ${iguales == 1 ? 'estaba y no se repitió' : 'estaban y no se repitieron'})' : ''}';
    }
    // Serie JB (los contactos están en su parte de Presupuestos) o Presupuestos JB
    final fuente = d['presupuestos'] is Map ? d['presupuestos'] as Map : d;
    if (fuente['contactos'] is List || fuente['lugares'] is List) {
      try {
        almacen?.copiaAntesDeImportar();
      } catch (_) {}
      final n = _sumarFrecuentes(fuente);
      marcarCambio();
      return n == 0 ? 'Ya tenías todos esos contactos y lugares' : 'Traídos: $n ${n == 1 ? 'contacto o lugar' : 'contactos y lugares'}';
    }
    throw const FormatException('Ese archivo no es de Calendario JB, Serie JB ni Presupuestos JB.');
  }

  /// Suma contactos y lugares (el mismo id o el mismo nombre / dirección: se completa lo que
  /// faltaba; si no, se agrega).
  int _sumarFrecuentes(Map d) {
    var n = 0;
    for (final x in (d['contactos'] is List ? d['contactos'] as List : const []).take(5000)) {
      final c = Contacto.leer(x);
      if (c == null) continue;
      final ya = contactos.where((y) => y.id == c.id || normal(y.nombre) == normal(c.nombre)).firstOrNull;
      if (ya == null) {
        contactos.add(c);
        n++;
      } else {
        var cambio = false;
        if (ya.telefono.isEmpty && c.telefono.isNotEmpty) {
          ya.telefono = c.telefono;
          cambio = true;
        }
        if (ya.email.isEmpty && c.email.isNotEmpty) {
          ya.email = c.email;
          cambio = true;
        }
        // (lo demás que le falte, sin pisar lo que ya tiene)
        if (ya.apellido.isEmpty && c.apellido.isNotEmpty) {
          ya.apellido = c.apellido;
          cambio = true;
        }
        if (ya.cuit.isEmpty && c.cuit.isNotEmpty) {
          ya.cuit = c.cuit;
          cambio = true;
        }
        if (ya.contacto.isEmpty && c.contacto.isNotEmpty) {
          ya.contacto = c.contacto;
          cambio = true;
        }
        if (ya.notas.trim().isEmpty && c.notas.trim().isNotEmpty) {
          ya.notas = c.notas;
          cambio = true;
        }
        for (final dir in c.direcciones) {
          if (!ya.direcciones.any((z) => z.clave == dir.clave)) {
            ya.direcciones.add(dir);
            cambio = true;
          }
        }
        if (cambio) {
          ya.modificado = DateTime.now().millisecondsSinceEpoch;
          n++;
        }
      }
    }
    for (final x in (d['lugares'] is List ? d['lugares'] as List : const []).take(5000)) {
      final l = Lugar.leer(x);
      if (l == null) continue;
      final ya = lugares.where((y) => y.id == l.id || y.clave == l.clave).firstOrNull;
      if (ya == null) {
        lugares.add(l);
        n++;
      } else if (ya.link.isEmpty && l.link.isNotEmpty) {
        ya.link = l.link;
        ya.modificado = DateTime.now().millisecondsSinceEpoch;
        n++;
      }
    }
    return n;
  }

  /// Carga un respaldo SIN tocar las marcas de la sincronización (las recalcula refrescarMarcas).
  void cargarSinSync(Map<String, dynamic> d) {
    final m = marcas, b = borrados, h = historial;
    cargar({...d}..remove('sync'));
    marcas = m;
    borrados = b;
    historial = h;
  }
}
