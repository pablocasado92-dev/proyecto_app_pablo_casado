// =====================================================================
// scryfall_admin.dart — CLIENTE HTTP PARA LA API PÚBLICA DE SCRYFALL
// ---------------------------------------------------------------------
// Gestiona las peticiones REST contra https://api.scryfall.com sin clave,
// aplicando las cabeceras requeridas (User-Agent y Accept) y timeouts.
// =====================================================================
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../fb_objects/carta_scryfall.dart';

/// Excepción tipada para errores de red o respuestas HTTP no válidas en Scryfall
class ScryfallApiException implements Exception {
  final String mensaje;
  final int? statusCode;
  final bool esReintentable;

  const ScryfallApiException(
    this.mensaje, {
    this.statusCode,
    this.esReintentable = false,
  });

  @override
  String toString() =>
      'ScryfallApiException(${statusCode ?? "red"}): $mensaje';
}

class ScryfallAdmin {
  /// URL base configurable por compilación (--dart-define=SCRYFALL_BASE_URL=...)
  static const String defaultBaseUrl = String.fromEnvironment(
    'SCRYFALL_BASE_URL',
    defaultValue: 'https://api.scryfall.com',
  );

  final String baseUrl;
  final http.Client _client;
  final bool _poseeCliente;
  final Duration timeoutPeticion;

  ScryfallAdmin({
    http.Client? client,
    this.baseUrl = defaultBaseUrl,
    this.timeoutPeticion = const Duration(seconds: 12),
  }) : _client = client ?? http.Client(),
       _poseeCliente = client == null;

  /// Cabeceras exigidas por la guía oficial de Scryfall API.
  /// En Web no se fuerza User-Agent porque el navegador gestiona esa cabecera por CORS.
  Map<String, String> get cabecerasScryfall => {
    'Accept': 'application/json;q=0.9,*/*;q=0.8',
    if (!kIsWeb) 'User-Agent': 'ProyectoAppPabloCasadoMTG/1.0.0',
  };

  /// Limpia el nombre de una línea de mazo (ej. "4 Lightning Bolt" -> "Lightning Bolt")
  static String limpiarNombreLineaMazo(String linea) {
    var limpia = linea.trim();
    if (limpia.isEmpty || limpia.startsWith('//') || limpia.startsWith('#')) {
      return '';
    }
    // Quitar cantidad inicial ("4 ", "1x ")
    limpia = limpia.replaceFirst(RegExp(r'^\d+x?\s+', caseSensitive: false), '');
    // Quitar código de set y número de coleccionista al final si viene exportado de Arena/Moxfield (" (2XM) 117")
    limpia = limpia.replaceFirst(RegExp(r'\s*\([A-Za-z0-9]+\)\s*\d*.*$'), '');
    return limpia.trim();
  }

  /// Extrae la lista de nombres únicos de cartas a partir del texto plano de un Mazo
  static List<String> extraerNombresUnicosDeTexto(String textoMazo) {
    final vistos = <String>{};
    final resultado = <String>[];
    for (final linea in textoMazo.split('\n')) {
      final nombre = limpiarNombreLineaMazo(linea);
      if (nombre.isEmpty) continue;
      final clave = nombre.toLowerCase();
      if (vistos.add(clave)) {
        resultado.add(nombre);
      }
    }
    return resultado;
  }

  /// Busca una carta individual por nombre exacto o aproximado (`fuzzy`).
  /// Retorna `null` si la carta no existe (HTTP 404).
  Future<CartaScryfall?> buscarCartaPorNombre(
    String nombreCarta, {
    bool exacta = false,
  }) async {
    final limpio = limpiarNombreLineaMazo(nombreCarta);
    if (limpio.isEmpty) return null;

    final parametro = exacta ? 'exact' : 'fuzzy';
    final uri = Uri.parse('$baseUrl/cards/named').replace(
      queryParameters: {parametro: limpio},
    );

    try {
      final response = await _client
          .get(uri, headers: cabecerasScryfall)
          .timeout(timeoutPeticion);

      if (response.statusCode == 200) {
        final mapa = jsonDecode(response.body) as Map<String, dynamic>;
        return CartaScryfall.fromJson(mapa);
      }

      if (response.statusCode == 404) {
        return null;
      }

      final reintentable =
          response.statusCode == 429 || response.statusCode >= 500;
      throw ScryfallApiException(
        'Respuesta inesperada de Scryfall (${response.statusCode})',
        statusCode: response.statusCode,
        esReintentable: reintentable,
      );
    } on TimeoutException {
      throw const ScryfallApiException(
        'Tiempo de espera agotado al consultar Scryfall',
        esReintentable: true,
      );
    }
  }

  /// Obtiene sugerencias rápidas de nombres de cartas (`/cards/autocomplete`)
  Future<List<String>> autocompletarNombres(String consulta) async {
    final texto = consulta.trim();
    if (texto.length < 2) return const <String>[];

    final uri = Uri.parse('$baseUrl/cards/autocomplete').replace(
      queryParameters: {'q': texto},
    );

    final response = await _client
        .get(uri, headers: cabecerasScryfall)
        .timeout(timeoutPeticion);

    if (response.statusCode != 200) {
      throw ScryfallApiException(
        'Error en autocompletado (${response.statusCode})',
        statusCode: response.statusCode,
        esReintentable:
            response.statusCode == 429 || response.statusCode >= 500,
      );
    }

    final mapa = jsonDecode(response.body) as Map<String, dynamic>;
    final lista = (mapa['data'] as List<dynamic>?) ?? const <dynamic>[];
    return lista.map((e) => e.toString()).toList();
  }

  /// Cierra el cliente HTTP subyacente cuando se libera el servicio
  void dispose() {
    if (_poseeCliente) {
      _client.close();
    }
  }
}
