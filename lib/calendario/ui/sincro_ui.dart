// =====================================================================================
//  LA VENTANA DE LA SINCRONIZACIÓN (PC ↔ celular por el Wi-Fi de la casa)
// =====================================================================================
//  PC: se activa y muestra un QR (y un código de 6 números, por si la cámara no anda).
//  Celular: se escanea el QR (o se busca la PC en la red y se escribe el código) y listo: quedan
//  conectados para siempre. Después todo es automático: lo que cambiás en uno aparece en el otro.
//  Desconectar NO borra nada: cada uno se queda con todo lo suyo.
//  (El motor está en lib/datos/red.dart, el mismo de las apps JB.)
// =====================================================================================

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../datos/red.dart';
import '../datos/sincro.dart';
import 'estilo.dart';

/// Serie JB (lib/serie/sincro_serie.dart): si una sincronización borraría muchas cosas del
/// Calendario de golpe, pregunta (con la ventana del Calendario).
Future<bool> confirmarBorradosGrandes(BuildContext context, ResultadoFusion r) => confirmar(context, '¿Borrar muchas cosas del Calendario?',
    'Esta sincronización borraría varias cosas de golpe (${r.enA.texto()}). Si no lo hiciste a propósito (por ejemplo, importaste un respaldo viejo), cancelá. Si confirmás, antes queda una copia.',
    si: 'Sincronizar igual', peligro: true);

Future<void> abrirSincro(BuildContext context, Sincronizador s) => abrirVentana(context, ancho: 560, builder: (_) => _Sincro(s: s));

/// El puntito de color del estado (gris apagada / verde al día / ámbar esperando).
Color colorEstado(Pal p, EstadoSincro e) => switch (e) {
      EstadoSincro.alDia => const Color(0xFF10B981),
      EstadoSincro.esperando => const Color(0xFFF59E0B),
      _ => p.apagado,
    };

String textoEstado(Sincronizador s) {
  final otro = s.esServidor ? 'el celular' : 'la PC';
  return switch (s.estado) {
    EstadoSincro.apagada => 'Apagada',
    EstadoSincro.sinConectar => 'Activada · falta conectar $otro',
    EstadoSincro.alDia => 'Al día con ${s.otro?.nombre ?? otro}',
    EstadoSincro.esperando => s.problema ?? s.errorServidor ?? 'Esperando a ${s.otro?.nombre ?? otro}',
  };
}

class _Sincro extends StatefulWidget {
  const _Sincro({required this.s});
  final Sincronizador s;
  @override
  State<_Sincro> createState() => _SincroState();
}

class _SincroState extends State<_Sincro> {
  Timer? _t;
  List<String> _ips = [];
  List<PcEncontrada>? _encontradas;
  bool _buscando = false;
  String? _mensaje;

  Sincronizador get s => widget.s;

  @override
  void initState() {
    super.initState();
    s.addListener(_c);
    s.preguntar ??= _preguntar;
    Sincronizador.misDirecciones().then((v) => mounted ? setState(() => _ips = v) : null);
    _t = Timer.periodic(const Duration(seconds: 20), (_) => _c());
  }

  @override
  void dispose() {
    if (s.preguntar == _preguntar) s.preguntar = null;
    s.removeListener(_c);
    _t?.cancel();
    super.dispose();
  }

  void _c() => mounted ? setState(() {}) : null;

  Future<bool> _preguntar(ResultadoFusion r) async {
    if (!mounted) return false;
    return confirmar(context, '¿Borrar muchas cosas?', 'Esta sincronización borraría varias cosas de golpe (${r.enA.texto()}). ¿Seguro? Antes se guarda una copia.', si: 'Sincronizar igual', peligro: true);
  }

  Future<void> _escanear() async {
    final link = await Navigator.of(context).push<Uri>(MaterialPageRoute(builder: (_) => const _Escaner()));
    if (link == null || !mounted) return;
    final err = await s.conectarConLink(link);
    if (mounted) setState(() => _mensaje = err ?? '¡Listo! Quedaron conectados.');
  }

  Future<void> _buscar() async {
    setState(() {
      _buscando = true;
      _encontradas = null;
    });
    final l = await s.buscar();
    if (mounted) {
      setState(() {
        _buscando = false;
        _encontradas = l;
      });
    }
  }

  Future<void> _conCodigo(PcEncontrada pc) async {
    final c = TextEditingController();
    final codigo = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Conectar con ${pc.nombre}'),
        content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(hintText: 'El código de 6 números de la PC')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Conectar')),
        ],
      ),
    );
    c.dispose();
    if (codigo == null || codigo.trim().isEmpty) return;
    final err = await s.emparejar(pc, codigo);
    if (mounted) setState(() => _mensaje = err ?? '¡Listo! Quedaron conectados.');
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final col = colorEstado(p, s.estado);
    return Ventana(
      titulo: 'Sincronización',
      subtitulo: 'PC ↔ celular por el Wi-Fi de tu casa, sin cuentas',
      icono: Icons.sync_rounded,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: col.withValues(alpha: p.oscuro ? 0.14 : 0.08), borderRadius: BorderRadius.circular(14), border: Border.all(color: col.withValues(alpha: 0.3))),
          child: Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: col, shape: BoxShape.circle, boxShadow: [BoxShadow(color: col.withValues(alpha: 0.5), blurRadius: 6)])),
            const SizedBox(width: 12),
            Expanded(child: Text(s.haciendo ?? textoEstado(s), style: ts(14, w: FontWeight.w700, c: p.fuerte))),
            Switch(value: s.activa, onChanged: (v) => s.activar(v)),
          ]),
        ),
        if (s.ultimo != null && s.ultimo!.texto.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8, left: 4), child: Text('Última vez (${cuandoEs(DateTime.fromMillisecondsSinceEpoch(s.ultimo!.hora)).toLowerCase()}): ${s.ultimo!.texto}', style: ts(12.5, c: p.tenue))),
        const SizedBox(height: 16),
        if (!s.activa)
          Text(s.esServidor ? 'Activala y escaneá el QR con el celular (en el celular: Ajustes → Sincronización → Escanear QR).' : 'Activala y escaneá el QR que muestra la PC (en la PC: Ajustes → Sincronización).', style: ts(13.5, c: p.suave, h: 1.45))
        else if (s.esServidor) ..._pc(p) else ..._celular(p),
        if (_mensaje != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_mensaje!, style: ts(13.5, w: FontWeight.w600, c: p.azul))),
      ]),
    );
  }

  List<Widget> _pc(Pal p) {
    final link = s.linkConexion(_ips);
    return [
      Center(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.borde)),
          child: QrImageView(data: link, size: 210, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF1D4ED8)), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF18181B))),
        ),
      ),
      const SizedBox(height: 12),
      Center(child: Text('Escanealo con la cámara del celular', style: ts(13.5, w: FontWeight.w600, c: p.suave))),
      const SizedBox(height: 4),
      Center(child: Text('o escribí el código ${s.asegurarCodigo()} · ${_ips.isEmpty ? 'sin red' : _ips.first}', style: ts(12.5, c: p.tenue))),
      const SizedBox(height: 16),
      if (s.pares.isNotEmpty) ...[
        etiqueta(p, 'Conectado con'),
        for (final par in s.pares)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(color: p.hundido, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(Icons.smartphone_rounded, size: 18, color: p.azul),
              const SizedBox(width: 10),
              Expanded(child: Text(par.nombre, style: ts(14, w: FontWeight.w600, c: p.fuerte))),
              TextButton(onPressed: () => s.olvidar(par), child: const Text('Desconectar')),
            ]),
          ),
      ],
    ];
  }

  List<Widget> _celular(Pal p) {
    if (s.pares.isNotEmpty) {
      final par = s.pares.first;
      return [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          decoration: BoxDecoration(color: p.hundido, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Icon(Icons.computer_rounded, size: 20, color: p.azul),
            const SizedBox(width: 10),
            Expanded(child: Text(par.nombre, style: ts(14.5, w: FontWeight.w700, c: p.fuerte))),
            TextButton(onPressed: () => s.olvidar(par), child: const Text('Desconectar')),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Boton('Sincronizar ahora', icono: Icons.sync_rounded, onTap: s.ocupado
              ? null
              : () async {
                  final m = await s.sincronizar(confirmar: _preguntar);
                  if (mounted) setState(() => _mensaje = m);
                }),
        ]),
      ];
    }
    return [
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (Platform.isAndroid) Boton('Escanear el QR de la PC', icono: Icons.qr_code_scanner_rounded, onTap: _escanear),
        Boton(_buscando ? 'Buscando…' : 'Buscar la PC en el Wi-Fi', icono: Icons.wifi_find_rounded, tipo: 'secundario', onTap: _buscando ? null : _buscar),
      ]),
      if (_encontradas != null) ...[
        const SizedBox(height: 12),
        if (_encontradas!.isEmpty) Text('No apareció ninguna PC. ¿Está prendida, con Calendario JB abierto y en el mismo Wi-Fi?', style: ts(13, c: p.tenue)),
        for (final pc in _encontradas!)
          Tocable(
            onTap: () => _conCodigo(pc),
            color: p.hundido,
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Icon(Icons.computer_rounded, color: p.azul),
              const SizedBox(width: 10),
              Expanded(child: Text('${pc.nombre}  ·  ${pc.ip}', style: ts(14, w: FontWeight.w600, c: p.fuerte))),
              Icon(Icons.chevron_right_rounded, color: p.apagado),
            ]),
          ),
      ],
    ];
  }
}

class _Escaner extends StatefulWidget {
  const _Escaner();
  @override
  State<_Escaner> createState() => _EscanerState();
}

class _EscanerState extends State<_Escaner> {
  bool _listo = false;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('Escaneá el QR de la PC')),
      body: MobileScanner(
        onDetect: (cap) {
          if (_listo) return;
          for (final b in cap.barcodes) {
            final v = b.rawValue;
            final u = v == null ? null : Uri.tryParse(v);
            if (u != null && Sincronizador.leerLink(u) != null) {
              _listo = true;
              Navigator.pop(context, u);
              return;
            }
          }
        },
      ),
    );
  }
}
