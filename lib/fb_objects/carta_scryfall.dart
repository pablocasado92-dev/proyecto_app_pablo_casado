// =====================================================================
// carta_scryfall.dart — MODELO TIPADO DE CARTA DE SCRYFALL API
// ---------------------------------------------------------------------
// Representa los datos públicos devueltos por https://api.scryfall.com
// conservando la imagen íntegra (con artista y copyright visibles)
// conforme a la política de contenido de Wizards / Scryfall.
// =====================================================================

class CartaScryfall {
  final String id;
  final String nombre;
  final String costeMana;
  final String lineaTipo;
  final String textoOracle;
  final String artista;
  final String setCodigo;
  final String setNombre;
  final String rareza;
  final List<String> coloresIdentidad;
  final String? imagenSmallUrl;
  final String? imagenNormalUrl;
  final String? precioEur;
  final Map<String, String> legalidades;

  const CartaScryfall({
    required this.id,
    required this.nombre,
    this.costeMana = '',
    this.lineaTipo = '',
    this.textoOracle = '',
    this.artista = '',
    this.setCodigo = '',
    this.setNombre = '',
    this.rareza = 'common',
    this.coloresIdentidad = const <String>[],
    this.imagenSmallUrl,
    this.imagenNormalUrl,
    this.precioEur,
    this.legalidades = const <String, String>{},
  });

  /// Construye una instancia tipada desde el objeto JSON de Scryfall.
  /// Soporta tanto cartas de una sola cara como cartas de doble cara (`card_faces`).
  factory CartaScryfall.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? imageUris =
        json['image_uris'] as Map<String, dynamic>?;
    String manaCost = (json['mana_cost'] as String?) ?? '';
    String oracleText = (json['oracle_text'] as String?) ?? '';
    String artist = (json['artist'] as String?) ?? '';

    // En cartas de doble cara (MDFC / Transform), image_uris y texto van en card_faces[0]
    final caras = json['card_faces'] as List<dynamic>?;
    if (caras != null && caras.isNotEmpty) {
      final primeraCara = caras.first as Map<String, dynamic>;
      imageUris ??= primeraCara['image_uris'] as Map<String, dynamic>?;
      if (manaCost.isEmpty) {
        manaCost = (primeraCara['mana_cost'] as String?) ?? '';
      }
      if (oracleText.isEmpty) {
        oracleText = caras
            .whereType<Map<String, dynamic>>()
            .map((c) => (c['oracle_text'] as String?) ?? '')
            .where((t) => t.isNotEmpty)
            .join('\n---\n');
      }
      if (artist.isEmpty) {
        artist = (primeraCara['artist'] as String?) ?? '';
      }
    }

    final prices = json['prices'] as Map<String, dynamic>?;
    final rawLegalities = json['legalities'] as Map<String, dynamic>?;
    final legalidadesMap = <String, String>{};
    if (rawLegalities != null) {
      rawLegalities.forEach((key, value) {
        if (value != null) {
          legalidadesMap[key] = value.toString();
        }
      });
    }

    return CartaScryfall(
      id: (json['id'] as String?) ?? '',
      nombre: (json['name'] as String?) ?? 'Carta desconocida',
      costeMana: manaCost,
      lineaTipo: (json['type_line'] as String?) ?? '',
      textoOracle: oracleText,
      artista: artist,
      setCodigo: ((json['set'] as String?) ?? '').toUpperCase(),
      setNombre: (json['set_name'] as String?) ?? '',
      rareza: (json['rarity'] as String?) ?? 'common',
      coloresIdentidad:
          (json['color_identity'] as List<dynamic>?)
              ?.map((e) => e.toString().toUpperCase())
              .toList() ??
          const <String>[],
      imagenSmallUrl: imageUris?['small'] as String?,
      imagenNormalUrl: imageUris?['normal'] as String?,
      precioEur: prices?['eur']?.toString(),
      legalidades: legalidadesMap,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': nombre,
      'mana_cost': costeMana,
      'type_line': lineaTipo,
      'oracle_text': textoOracle,
      'artist': artista,
      'set': setCodigo.toLowerCase(),
      'set_name': setNombre,
      'rarity': rareza,
      'color_identity': coloresIdentidad,
      'image_uris': {
        if (imagenSmallUrl != null) 'small': imagenSmallUrl,
        if (imagenNormalUrl != null) 'normal': imagenNormalUrl,
      },
      'prices': {
        if (precioEur != null) 'eur': precioEur,
      },
      'legalities': legalidades,
    };
  }

  /// Indica si la carta es legal en un formato dado (ej. 'commander', 'modern')
  bool esLegalEn(String formato) {
    final clave = formato.trim().toLowerCase();
    return legalidades[clave] == 'legal' || legalidades[clave] == 'restricted';
  }
}
