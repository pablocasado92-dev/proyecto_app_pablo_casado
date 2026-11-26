// =====================================================================
// scryfall_admin.dart — CLIENTE HTTP PARA LA API PÚBLICA DE SCRYFALL
// ---------------------------------------------------------------------
// Gestiona las peticiones REST contra https://api.scryfall.com sin clave,
// aplicando las cabeceras requeridas (User-Agent y Accept), timeouts y
// decodificación de respuestas JSON grandes mediante Isolate.run (Bloque 1).
// =====================================================================
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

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

/// Token cooperativo para abortar la petición HTTP y descartar resultados
/// si el usuario cierra la pantalla antes de que termine la carga (Bloque 1).
class TokenCancelacionScryfall {
  bool _cancelado = false;
  void Function()? _alCancelar;

  bool get cancelado => _cancelado;

  void vincularAccionCancelacion(void Function() accion) {
    if (_cancelado) {
      accion();
    } else {
      _alCancelar = accion;
    }
  }

  void cancelar() {
    if (_cancelado) return;
    _cancelado = true;
    _alCancelar?.call();
    _alCancelar = null;
  }
}

/// Resultado interno devuelto desde el Isolate secundario al hilo principal.
/// Solo contiene tipos puros de Dart transferibles con Isolate.exit.
class ResultadoParseoCatalogo {
  final List<CartaScryfall> cartas;
  final int totalCartasScryfall;
  final bool hayMasPaginas;
  final int tiempoJsonMicros;

  const ResultadoParseoCatalogo({
    required this.cartas,
    required this.totalCartasScryfall,
    required this.hayMasPaginas,
    required this.tiempoJsonMicros,
  });

  double get tiempoJsonMs => tiempoJsonMicros / 1000.0;
}

/// Métricas completas de una descarga de catálogo (Bloque 1: HTTP vs jsonDecode)
class ResultadoCatalogoScryfall {
  final List<CartaScryfall> cartas;
  final int totalCartasScryfall;
  final bool hayMasPaginas;
  final int bytesRecibidos;
  final int tiempoHttpMicros;
  final int tiempoJsonMicros;
  final bool ejecutadoEnIsolate;
  final String trazaCicloIsolate;

  const ResultadoCatalogoScryfall({
    required this.cartas,
    required this.totalCartasScryfall,
    required this.hayMasPaginas,
    required this.bytesRecibidos,
    required this.tiempoHttpMicros,
    required this.tiempoJsonMicros,
    required this.ejecutadoEnIsolate,
    required this.trazaCicloIsolate,
  });

  double get tiempoHttpMs => tiempoHttpMicros / 1000.0;
  double get tiempoJsonMs => tiempoJsonMicros / 1000.0;
}

/// Función pura de nivel superior ejecutada dentro de `Isolate.run` (Bloque 1).
/// No captura `this` ni referencias a widgets o clientes HTTP para que el
/// isolate secundario pueda finalizar con `Isolate.exit` cerrando su puerto.
ResultadoParseoCatalogo parsearCatalogoJsonPuro(String cuerpoJson) {
  final relojJson = Stopwatch()..start();
  final decoded = jsonDecode(cuerpoJson) as Map<String, dynamic>;
  final rawList = (decoded['data'] as List<dynamic>?) ?? const <dynamic>[];

  final cartas = <CartaScryfall>[];
  for (final item in rawList) {
    if (item is Map<String, dynamic>) {
      cartas.add(CartaScryfall.fromJson(item));
    }
  }
  relojJson.stop();

  return ResultadoParseoCatalogo(
    cartas: cartas,
    totalCartasScryfall: (decoded['total_cards'] as num?)?.toInt() ?? cartas.length,
    hayMasPaginas: (decoded['has_more'] as bool?) ?? false,
    tiempoJsonMicros: relojJson.elapsedMicroseconds,
  );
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

  /// Contador observable de isolates activos lanzados por este servicio.
  /// Permite verificar en pantalla y en tests que al terminar (o cerrar la vista)
  /// vuelve a 0 sin dejar puertos ReceivePort abiertos.
  int _isolatesActivos = 0;
  int get isolatesActivos => _isolatesActivos;

  ScryfallAdmin({
    http.Client? client,
    this.baseUrl = defaultBaseUrl,
    this.timeoutPeticion = const Duration(seconds: 15),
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
    limpia = limpia.replaceFirst(RegExp(r'^\d+x?\s+', caseSensitive: false), '');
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

  // =========================================================================
  // BLOQUE 1 — ESPERAR O CALCULAR (Stopwatch HTTP vs jsonDecode + Isolate.run)
  // =========================================================================

  /// Lanza `Isolate.run` desde un contexto estático limpio (sin `this` ni `IOClient`).
  static Future<ResultadoParseoCatalogo> _decodificarEnIsolateAislado(
    String json,
  ) {
    return Isolate.run(() => parsearCatalogoJsonPuro(json));
  }

  /// Descarga una respuesta grande del buscador de cartas de Scryfall (~175 cartas
  /// completas por página, ~600-900 KB de JSON) midiendo por separado:
  /// 1. [tiempoHttpMicros]: tiempo de E/S de red resuelto con `await` sin bloquear UI.
  /// 2. [tiempoJsonMicros]: tiempo de CPU de `jsonDecode` + construcción de modelos,
  ///    ejecutado en hilo principal o en `Isolate.run` según [usarIsolate].
  Future<ResultadoCatalogoScryfall> descargarCatalogoCartas({
    String query = 'f:commander',
    int pagina = 1,
    bool usarIsolate = true,
    TokenCancelacionScryfall? tokenCancelacion,
    void Function(String evento)? onTrazaCiclo,
  }) async {
    final uri = Uri.parse('$baseUrl/cards/search').replace(
      queryParameters: {
        'q': query,
        'order': 'edhrec',
        'page': pagina.toString(),
      },
    );

    // Si usamos cliente propio y nos pasan token de cancelación, creamos un
    // cliente efímero para poder abortar el socket inmediatamente al cerrar la pantalla.
    final bool usarClienteEfimero = _poseeCliente && tokenCancelacion != null;
    final http.Client clientePeticion = usarClienteEfimero
        ? http.Client()
        : _client;

    if (usarClienteEfimero) {
      tokenCancelacion.vincularAccionCancelacion(() {
        clientePeticion.close();
        onTrazaCiclo?.call('Socket HTTP cerrado al cancelar/salir de la pantalla');
      });
    }

    String cuerpoJson;
    int bytesRecibidos;
    final relojHttp = Stopwatch()..start();

    try {
      onTrazaCiclo?.call('Iniciando GET $uri (espera asíncrona con await)');
      final response = await clientePeticion
          .get(uri, headers: cabecerasScryfall)
          .timeout(timeoutPeticion);
      relojHttp.stop();

      if (tokenCancelacion?.cancelado ?? false) {
        throw const ScryfallApiException('Carga cancelada al cerrar la pantalla');
      }

      if (response.statusCode != 200) {
        throw ScryfallApiException(
          'Error al descargar catálogo (${response.statusCode})',
          statusCode: response.statusCode,
          esReintentable:
              response.statusCode == 429 || response.statusCode >= 500,
        );
      }

      bytesRecibidos = response.bodyBytes.length;
      cuerpoJson = utf8.decode(response.bodyBytes);
    } on TimeoutException {
      relojHttp.stop();
      throw const ScryfallApiException(
        'Tiempo de espera agotado al descargar el catálogo',
        esReintentable: true,
      );
    } on http.ClientException catch (e) {
      relojHttp.stop();
      if (tokenCancelacion?.cancelado ?? false) {
        throw const ScryfallApiException('Carga abortada limpiamente al cerrar vista');
      }
      throw ScryfallApiException('Error de conexión HTTP: ${e.message}', esReintentable: true);
    } finally {
      if (usarClienteEfimero) {
        clientePeticion.close();
      }
    }

    // Fase 2: Decodificación de JSON (cálculo intensivo de CPU)
    final bool ejecutarEnIsolateReal = usarIsolate && !kIsWeb;
    late final ResultadoParseoCatalogo parseo;
    late final String resumenCiclo;

    if (ejecutarEnIsolateReal) {
      _isolatesActivos++;
      final marcaInicio = DateTime.now().toIso8601String();
      onTrazaCiclo?.call(
        '[$marcaInicio] Isolate.run iniciado (isolatesActivos=$_isolatesActivos)',
      );
      try {
        // Llamamos a un método estático que solo recibe el String JSON para evitar
        // que el cierre léxico de Dart capture `this` o el IOClient con sockets activos.
        parseo = await _decodificarEnIsolateAislado(cuerpoJson);
      } finally {
        _isolatesActivos--;
        final marcaFin = DateTime.now().toIso8601String();
        resumenCiclo =
            'Isolate finalizado y ReceivePort cerrado [$marcaInicio -> $marcaFin] · isolatesActivos=$_isolatesActivos';
        onTrazaCiclo?.call(resumenCiclo);
      }
    } else {
      onTrazaCiclo?.call('Ejecutando jsonDecode en el hilo principal (UI isolate)');
      parseo = parsearCatalogoJsonPuro(cuerpoJson);
      resumenCiclo = kIsWeb
          ? 'Ejecutado en hilo principal Web (sin isolates nativos) · isolatesActivos=$_isolatesActivos'
          : 'Ejecutado síncronamente en hilo principal · isolatesActivos=$_isolatesActivos';
      onTrazaCiclo?.call(resumenCiclo);
    }

    if (tokenCancelacion?.cancelado ?? false) {
      throw const ScryfallApiException(
        'Resultado descartado tras cierre de pantalla (isolate ya finalizado)',
      );
    }

    return ResultadoCatalogoScryfall(
      cartas: parseo.cartas,
      totalCartasScryfall: parseo.totalCartasScryfall,
      hayMasPaginas: parseo.hayMasPaginas,
      bytesRecibidos: bytesRecibidos,
      tiempoHttpMicros: relojHttp.elapsedMicroseconds,
      tiempoJsonMicros: parseo.tiempoJsonMicros,
      ejecutadoEnIsolate: ejecutarEnIsolateReal,
      trazaCicloIsolate: resumenCiclo,
    );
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
