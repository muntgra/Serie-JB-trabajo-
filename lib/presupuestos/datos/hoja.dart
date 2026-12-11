// =====================================================================================
//  HOJA — UNA sola descripción del presupuesto, para la vista previa y para el PDF
// =====================================================================================
//  (sheetModel del HTML.) La vista previa (lib/ui/hoja_vista.dart) y el PDF (lib/datos/pdf.dart)
//  salen de acá: el contenido nunca se calcula dos veces, así lo que se ve es lo que recibe el
//  cliente. Si se cambia el diseño, se cambia en los dos lugares mirando este mismo modelo.
//  [ir] de cada dato = el campo del formulario que lo edita (clic en la vista previa → goTo):
//    'k:client.name', 'k:me.email', 'k:job.date'…, 'item:N:desc|qty|price' (N = posición real en
//    la lista de ítems) y 'extra:N:text'.
// =====================================================================================

import 'presupuesto.dart';

class LineaHoja {
  const LineaHoja(this.etiqueta, this.valor, this.link, this.ir);
  final String etiqueta, valor, link, ir;
}

class LadoHoja {
  const LadoHoja(this.titulo, this.ir, this.lineas);
  final String titulo, ir;
  final List<LineaHoja> lineas;
}

class ItemHoja {
  const ItemHoja({required this.pos, required this.numero, required this.desc, required this.link, required this.qty, required this.price, required this.total});
  /// Posición real en la lista de ítems (para ir al campo).
  final int pos;
  final int numero;
  final String desc, link;
  final double? qty, price, total;
}

class ExtraHoja {
  const ExtraHoja(this.pos, this.texto, this.link);
  final int pos;
  final String texto, link;
}

class Hoja {
  Hoja(Presupuesto p)
      : trabajo = (p.job['title'] ?? '').trim(),
        fecha = fechaLarga(p.job['date']),
        desc = (p.job['description'] ?? '').trim(),
        total = p.total,
        izquierda = LadoHoja('ELECTRICISTA', 'k:me.name', [
          _l('Nombre', p.me['name'], '', 'k:me.name'),
          _l('Profesión', p.me['profession'], '', 'k:me.profession'),
          _l('Dirección / Zona', p.me['zone'], '', 'k:me.zone'),
          _l('CUIT / DNI', p.me['id'], '', 'k:me.id'),
          _l('Teléfono', p.me['phone'], '', 'k:me.phone'),
          _l('Email', p.me['email'], _mail(p.me['email']), 'k:me.email'),
          _l('Contacto', p.me['contact'], '', 'k:me.contact'),
          // (la matrícula, solo con la casilla «Mostrar mi matrícula» marcada y si está cargada)
          if (p.conMatricula && (p.me['license'] ?? '').trim().isNotEmpty) _l('Matrícula', p.me['license'], p.me['licenseLink'], 'k:me.license'),
        ]),
        derecha = LadoHoja('CLIENTE', 'k:client.name', [
          _l('Nombre', p.client['name'], '', 'k:client.name'),
          _l('Dirección', p.client['address'], (p.client['address'] ?? '').trim().isNotEmpty ? p.client['mapLink'] : '', 'k:client.address'),
          _l('CUIT / DNI', p.client['id'], '', 'k:client.id'),
          _l('Teléfono', p.client['phone'], '', 'k:client.phone'),
          _l('Email', p.client['email'], _mail(p.client['email']), 'k:client.email'),
          _l('Contacto', p.client['contact'], '', 'k:client.contact'),
        ]),
        items = [
          for (final (n, it) in p.itemsUsados.indexed)
            ItemHoja(pos: p.items.indexOf(it), numero: n + 1, desc: it.desc.trim(), link: linkSeguro(it.link), qty: parseQty(it.qty), price: parseMoney(it.price), total: it.total),
        ],
        extras = [for (final e in p.extrasUsados) ExtraHoja(p.extras.indexOf(e), e.text.trim(), linkSeguro(e.link))];

  static const titulo = 'PRESUPUESTO', tituloDesc = 'DESCRIPCIÓN DE LOS SERVICIOS', tituloExtras = 'DATOS EXTRAS';
  static const columnas = ['ID', 'DESCRIPCIÓN', 'CANTIDAD', 'PRECIO', 'TOTAL'];

  final String trabajo, fecha, desc;
  final double total;
  final LadoHoja izquierda, derecha;
  final List<ItemHoja> items;
  final List<ExtraHoja> extras;

  static LineaHoja _l(String etiqueta, String? valor, String? link, String ir) {
    final v = (valor ?? '').trim();
    return LineaHoja(etiqueta, v.isEmpty ? '-' : v, v.isEmpty ? '' : linkSeguro(link), ir);
  }

  static String _mail(String? m) => (m ?? '').trim().isEmpty ? '' : 'mailto:${m!.trim()}';
}
