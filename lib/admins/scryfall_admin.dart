// =====================================================================
// scryfall_admin.dart — CLIENTE HTTP PARA LA API PÚBLICA DE SCRYFALL
// ---------------------------------------------------------------------
// Gestiona las peticiones REST contra https://api.scryfall.com sin clave:
// - Bloque 1: Stopwatch HTTP vs jsonDecode + Isolate.run con cierre limpio.
// - Bloque 2: Pool de K peticiones simultáneas, registro de estados de cada
//   petición (en cola, en curso, terminada, fallida) y reintentos con espera
//   creciente (exponential backoff) para cargar mazos completos con imágenes.
// - Bloque 3: Protección de sección crítica sobre peticiones en vuelo y caché
//   en memoria para evitar peticiones HTTP duplicadas al mismo recurso cuando
//   múltiples componentes solicitan la misma carta o imagen simultáneamente.
// =====================================================================
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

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
/// si el usuario cierra la pantalla antes de que termine la carga (Bloque 1/2).
class TokenCancelacionScryfall {
  bool _cancelado = false;
  final List<void Function()> _acciones = <void Function()>[];

  bool get cancelado => _cancelado;

  void vincularAccionCancelacion(void Function() accion) {
    if (_cancelado) {
      accion();
    } else {
      _acciones.add(accion);
    }
  }

  void cancelar() {
    if (_cancelado) return;
    _cancelado = true;
    for (final accion in _acciones) {
      accion();
    }
    _acciones.clear();
  }
}

/// Resultado interno devuelto desde el Isolate secundario al hilo principal.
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

/// Entrada individual de una baraja extraída del texto plano (nombre + copias)
class EntradaCartaMazo {
  final String nombre;
  final int cantidad;
  final bool esComandante;

  const EntradaCartaMazo({
    required this.nombre,
    required this.cantidad,
    this.esComandante = false,
  });
}

/// Estados posibles de una petición en el pool concurrente (Bloque 2 — RA2.d)
enum EstadoPeticionScryfall {
  enCola,
  enCurso,
  terminada,
  fallida,
}

extension EstadoPeticionScryfallExt on EstadoPeticionScryfall {
  String get etiqueta {
    switch (this) {
      case EstadoPeticionScryfall.enCola:
        return 'en cola';
      case EstadoPeticionScryfall.enCurso:
        return 'en curso';
      case EstadoPeticionScryfall.terminada:
        return 'terminada';
      case EstadoPeticionScryfall.fallida:
        return 'fallida';
    }
  }
}

/// Seguimiento individual de estado, intentos, carta resuelta e historial de una petición
class RegistroPeticionCarta {
  final int indice;
  final EntradaCartaMazo entrada;
  EstadoPeticionScryfall estado;
  int intentos;
  CartaScryfall? carta;
  Uint8List? bytesImagen;
  String? mensajeError;
  final List<String> historialEstados;

  RegistroPeticionCarta({
    required this.indice,
    required this.entrada,
    this.estado = EstadoPeticionScryfall.enCola,
    this.intentos = 0,
    this.carta,
    this.bytesImagen,
    this.mensajeError,
    List<String>? historialEstados,
  }) : historialEstados = historialEstados ?? <String>[];

  void registrarTransicion(
    EstadoPeticionScryfall nuevoEstado,
    int milisegundosDesdeInicio, {
    String detalle = '',
  }) {
    estado = nuevoEstado;
    final sufijo = detalle.isNotEmpty ? ' ($detalle)' : '';
    historialEstados.add(
      '[+${milisegundosDesdeInicio}ms] ${entrada.nombre} -> ${nuevoEstado.etiqueta}$sufijo',
    );
  }
}

/// Resumen completo devuelto al finalizar la carga de un mazo con el pool K
class ResultadoPoolMazo {
  final List<RegistroPeticionCarta> registros;
  final int kSimultaneas;
  final int tiempoMetadatosMicros;
  final int tiempoPoolImagenesMicros;
  final int tiempoTotalMicros;
  final int reintentosRealizados;
  final int peticionesHttpRealizadas;
  final int peticionesEvitadas;

  const ResultadoPoolMazo({
    required this.registros,
    required this.kSimultaneas,
    required this.tiempoTotalMicros,
    required this.reintentosRealizados,
    this.tiempoMetadatosMicros = 0,
    this.tiempoPoolImagenesMicros = 0,
    this.peticionesHttpRealizadas = 0,
    this.peticionesEvitadas = 0,
  });

  double get tiempoMetadatosMs => tiempoMetadatosMicros / 1000.0;
  double get tiempoPoolImagenesMs => tiempoPoolImagenesMicros / 1000.0;
  double get tiempoTotalMs => tiempoTotalMicros / 1000.0;

  int contarPorEstado(EstadoPeticionScryfall buscado) =>
      registros.where((r) => r.estado == buscado).length;
}

/// Función pura de nivel superior ejecutada dentro de `Isolate.run` (Bloque 1).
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
    totalCartasScryfall:
        (decoded['total_cards'] as num?)?.toInt() ?? cartas.length,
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

  int _isolatesActivos = 0;
  int get isolatesActivos => _isolatesActivos;

  // =========================================================================
  // BLOQUE 3 — SECCIÓN CRÍTICA: CACHÉS Y REGISTRO DE PETICIONES EN VUELO
  // =========================================================================
  final Map<String, CartaScryfall> _cacheCartas = <String, CartaScryfall>{};
  final Map<String, Future<CartaScryfall?>> _cartasEnVuelo =
      <String, Future<CartaScryfall?>>{};
  final Map<String, Uint8List> _cacheImagenes = <String, Uint8List>{};
  final Map<String, Future<Uint8List>> _imagenesEnVuelo =
      <String, Future<Uint8List>>{};

  int _peticionesHttpSalientes = 0;
  int _peticionesDeduplicadas = 0;

  /// Número total de llamadas HTTP reales emitidas hacia Scryfall / CDN.
  int get peticionesHttpSalientes => _peticionesHttpSalientes;

  /// Número de peticiones evitadas gracias a la caché o a la unión con una
  /// petición idéntica ya en vuelo (coalescing de sección crítica).
  int get peticionesDeduplicadas => _peticionesDeduplicadas;

  /// Número de peticiones activas compartidas actualmente en vuelo.
  int get peticionesEnVuelo => _cartasEnVuelo.length + _imagenesEnVuelo.length;

  ScryfallAdmin({
    http.Client? client,
    this.baseUrl = defaultBaseUrl,
    this.timeoutPeticion = const Duration(seconds: 15),
  }) : _client = client ?? http.Client(),
       _poseeCliente = client == null;

  /// Cabeceras exigidas por la guía oficial de Scryfall API.
  Map<String, String> get cabecerasScryfall => {
    'Accept': 'application/json;q=0.9,*/*;q=0.8',
    if (!kIsWeb) 'User-Agent': 'ProyectoAppPabloCasadoMTG/1.0.0',
  };

  /// Limpia las cachés en memoria de metadatos e imágenes (y opcionalmente
  /// reinicia los contadores de telemetría HTTP).
  void limpiarCaches({bool reiniciarContadores = false}) {
    _cacheCartas.clear();
    _cacheImagenes.clear();
    if (reiniciarContadores) {
      _peticionesHttpSalientes = 0;
      _peticionesDeduplicadas = 0;
    }
  }

  void _guardarCartaEnCache(CartaScryfall carta, {String? aliasSolicitado}) {
    final claveCompleta = carta.nombre.trim().toLowerCase();
    if (claveCompleta.isNotEmpty) {
      _cacheCartas[claveCompleta] = carta;
      if (claveCompleta.contains(' // ')) {
        for (final cara in claveCompleta.split(' // ')) {
          final caraLimpia = cara.trim();
          if (caraLimpia.isNotEmpty) {
            _cacheCartas[caraLimpia] = carta;
          }
        }
      }
    }
    if (aliasSolicitado != null) {
      final aliasLimpio = aliasSolicitado.trim().toLowerCase();
      if (aliasLimpio.isNotEmpty) {
        _cacheCartas[aliasLimpio] = carta;
      }
    }
  }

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

  /// Parsea el texto de una baraja y su comandante devolviendo entradas únicas
  /// con su número total de copias (`cantidad`) y marcando al comandante primero.
  static List<EntradaCartaMazo> extraerEntradasDeMazo({
    required String listaTexto,
    String? comandante,
  }) {
    final cantidadesPorClave = <String, int>{};
    final nombreOriginalPorClave = <String, String>{};
    String? claveComandante;

    final cmdLimpio = limpiarNombreLineaMazo(comandante ?? '');
    if (cmdLimpio.isNotEmpty) {
      claveComandante = cmdLimpio.toLowerCase();
      nombreOriginalPorClave[claveComandante] = cmdLimpio;
      cantidadesPorClave[claveComandante] = 1;
    }

    for (final lineaBruta in listaTexto.split('\n')) {
      final linea = lineaBruta.trim();
      if (linea.isEmpty || linea.startsWith('//') || linea.startsWith('#')) {
        continue;
      }

      int copias = 1;
      final matchCantidad = RegExp(
        r'^(\d+)x?\s+',
        caseSensitive: false,
      ).firstMatch(linea);
      if (matchCantidad != null) {
        copias = int.tryParse(matchCantidad.group(1)!) ?? 1;
      }

      final nombre = limpiarNombreLineaMazo(linea);
      if (nombre.isEmpty) continue;
      final clave = nombre.toLowerCase();

      nombreOriginalPorClave.putIfAbsent(clave, () => nombre);
      if (clave == claveComandante &&
          !listaTexto.toLowerCase().contains('2 $clave')) {
        // Evitar duplicar al comandante si ya aparece listado como "1 Comandante"
        cantidadesPorClave[clave] = math.max(cantidadesPorClave[clave] ?? 1, copias);
      } else {
        cantidadesPorClave[clave] = (cantidadesPorClave[clave] ?? 0) + copias;
      }
    }

    final entradas = <EntradaCartaMazo>[];
    if (claveComandante != null && cantidadesPorClave.containsKey(claveComandante)) {
      entradas.add(
        EntradaCartaMazo(
          nombre: nombreOriginalPorClave[claveComandante]!,
          cantidad: cantidadesPorClave[claveComandante]!,
          esComandante: true,
        ),
      );
    }

    for (final clave in cantidadesPorClave.keys) {
      if (clave == claveComandante) continue;
      entradas.add(
        EntradaCartaMazo(
          nombre: nombreOriginalPorClave[clave]!,
          cantidad: cantidadesPorClave[clave]!,
        ),
      );
    }

    return entradas;
  }

  // =========================================================================
  // BLOQUE 1 — ESPERAR O CALCULAR (Stopwatch HTTP vs jsonDecode + Isolate.run)
  // =========================================================================

  static Future<ResultadoParseoCatalogo> _decodificarEnIsolateAislado(
    String json,
  ) {
    return Isolate.run(() => parsearCatalogoJsonPuro(json));
  }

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
      _peticionesHttpSalientes++;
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
      throw ScryfallApiException(
        'Error de conexión HTTP: ${e.message}',
        esReintentable: true,
      );
    } finally {
      if (usarClienteEfimero) {
        clientePeticion.close();
      }
    }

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

    for (final carta in parseo.cartas) {
      _guardarCartaEnCache(carta);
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

  // =========================================================================
  // BLOQUE 2 — POOL CONCURRENTE K, ESTADOS Y REINTENTO CON ESPERA CRECIENTE
  // =========================================================================

  /// Resuelve los metadatos de hasta 75 cartas por lote usando el endpoint
  /// oficial por lotes `POST /cards/collection` de Scryfall, reutilizando
  /// antes cualquier carta ya resuelta en `_cacheCartas` (Bloque 3).
  Future<Map<String, CartaScryfall>> resolverColeccionCartas(
    List<EntradaCartaMazo> entradas, {
    TokenCancelacionScryfall? tokenCancelacion,
    bool usarCache = true,
  }) async {
    final mapaPorNombre = <String, CartaScryfall>{};
    if (entradas.isEmpty) return mapaPorNombre;

    final pendientes = <EntradaCartaMazo>[];
    final clavesPendientes = <String>{};

    for (final entrada in entradas) {
      final clave = entrada.nombre.trim().toLowerCase();
      if (clave.isEmpty) continue;

      if (usarCache && _cacheCartas.containsKey(clave)) {
        _peticionesDeduplicadas++;
        mapaPorNombre[clave] = _cacheCartas[clave]!;
      } else if (clavesPendientes.add(clave)) {
        pendientes.add(entrada);
      } else {
        _peticionesDeduplicadas++;
      }
    }

    if (pendientes.isEmpty) return mapaPorNombre;

    const int tamanoMaximoLote = 75;
    final uri = Uri.parse('$baseUrl/cards/collection');
    final cabecerasPost = <String, String>{
      ...cabecerasScryfall,
      'Content-Type': 'application/json; charset=utf-8',
    };

    for (var inicio = 0; inicio < pendientes.length; inicio += tamanoMaximoLote) {
      if (tokenCancelacion?.cancelado ?? false) break;

      if (inicio > 0) {
        // Pausa de cortesía de 100 ms recomendada por Scryfall entre lotes de >75 cartas
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }

      final fin = math.min(inicio + tamanoMaximoLote, pendientes.length);
      final lote = pendientes.sublist(inicio, fin);
      final payload = jsonEncode({
        'identifiers': lote.map((e) => {'name': e.nombre}).toList(),
      });

      _peticionesHttpSalientes++;
      final response = await _client
          .post(uri, headers: cabecerasPost, body: payload)
          .timeout(timeoutPeticion);

      if (tokenCancelacion?.cancelado ?? false) break;

      if (response.statusCode != 200) {
        throw ScryfallApiException(
          'Error al resolver colección de cartas (${response.statusCode})',
          statusCode: response.statusCode,
          esReintentable:
              response.statusCode == 429 || response.statusCode >= 500,
        );
      }

      final cuerpoJson = utf8.decode(response.bodyBytes);
      final ResultadoParseoCatalogo parseo =
          (!kIsWeb && response.bodyBytes.length > 50000)
          ? await _decodificarEnIsolateAislado(cuerpoJson)
          : parsearCatalogoJsonPuro(cuerpoJson);

      for (final carta in parseo.cartas) {
        _guardarCartaEnCache(carta);
        final claveCompleta = carta.nombre.toLowerCase();
        mapaPorNombre.putIfAbsent(claveCompleta, () => carta);
        if (claveCompleta.contains(' // ')) {
          for (final cara in claveCompleta.split(' // ')) {
            final caraLimpia = cara.trim();
            if (caraLimpia.isNotEmpty) {
              mapaPorNombre.putIfAbsent(caraLimpia, () => carta);
            }
          }
        }
      }
    }

    return mapaPorNombre;
  }

  /// Descarga los bytes de la imagen de una carta desde el CDN de imágenes
  /// de Scryfall (`cards.scryfall.io`) protegiendo la sección crítica con
  /// `_imagenesEnVuelo` y `_cacheImagenes` (Bloque 3) para que múltiples
  /// widgets concurrentes compartan una sola petición HTTP.
  Future<Uint8List> descargarBytesImagen(
    String urlImagen, {
    bool usarCache = true,
  }) {
    final claveUrl = urlImagen.trim();

    // Sección crítica síncrona antes del primer await:
    // 1. Si ya está en caché y se permite usarla, devolver sin abrir socket.
    if (usarCache && _cacheImagenes.containsKey(claveUrl)) {
      _peticionesDeduplicadas++;
      return Future<Uint8List>.value(_cacheImagenes[claveUrl]!);
    }

    // 2. Si otro componente ya disparó exactamente esta descarga y sigue en vuelo,
    // compartir el mismo Future en vez de lanzar una segunda petición HTTP.
    final enVueloExistente = _imagenesEnVuelo[claveUrl];
    if (enVueloExistente != null) {
      _peticionesDeduplicadas++;
      return enVueloExistente;
    }

    // 3. Registrar el Future en vuelo síncronamente y limpiarlo siempre al terminar.
    final futuro = _ejecutarDescargaImagenHttp(claveUrl);
    _imagenesEnVuelo[claveUrl] = futuro;
    futuro.whenComplete(() {
      if (identical(_imagenesEnVuelo[claveUrl], futuro)) {
        _imagenesEnVuelo.remove(claveUrl);
      }
    });
    return futuro;
  }

  Future<Uint8List> _ejecutarDescargaImagenHttp(String claveUrl) async {
    final uri = Uri.parse(claveUrl);
    final cabecerasImg = <String, String>{
      'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
      if (!kIsWeb) 'User-Agent': 'ProyectoAppPabloCasadoMTG/1.0.0',
    };

    try {
      _peticionesHttpSalientes++;
      final response = await _client
          .get(uri, headers: cabecerasImg)
          .timeout(timeoutPeticion);

      if (response.statusCode == 200) {
        final bytes = response.bodyBytes;
        _cacheImagenes[claveUrl] = bytes;
        return bytes;
      }

      throw ScryfallApiException(
        'Error al descargar imagen (${response.statusCode})',
        statusCode: response.statusCode,
        esReintentable:
            response.statusCode == 429 || response.statusCode >= 500,
      );
    } on TimeoutException {
      throw const ScryfallApiException(
        'Tiempo agotado descargando imagen de carta',
        esReintentable: true,
      );
    }
  }

  /// Carga todas las cartas de un mazo y sus imágenes limitando la concurrencia
  /// exactamente a [kSimultaneas] trabajadores activos a la vez.
  Future<ResultadoPoolMazo> cargarMazoConPool({
    required List<EntradaCartaMazo> entradas,
    int kSimultaneas = 4,
    int maxReintentos = 4,
    Duration esperaBaseBackoff = const Duration(milliseconds: 400),
    bool descargarImagenes = true,
    bool usarCache = true,
    bool provocarFalloPrueba = false,
    int fallosSimuladosPrimeraCarta = 2,
    TokenCancelacionScryfall? tokenCancelacion,
    void Function(List<RegistroPeticionCarta> registros, int transcurridoMs)?
    onProgreso,
  }) async {
    final kEfectiva = kSimultaneas.clamp(1, 32);
    final relojTotal = Stopwatch()..start();
    final httpIniciales = _peticionesHttpSalientes;
    final evitadasIniciales = _peticionesDeduplicadas;
    int reintentosAcumulados = 0;

    final registros = List<RegistroPeticionCarta>.generate(
      entradas.length,
      (index) {
        final reg = RegistroPeticionCarta(
          indice: index,
          entrada: entradas[index],
        );
        reg.registrarTransicion(EstadoPeticionScryfall.enCola, 0);
        return reg;
      },
    );

    if (entradas.isEmpty) {
      relojTotal.stop();
      return ResultadoPoolMazo(
        registros: registros,
        kSimultaneas: kEfectiva,
        tiempoTotalMicros: relojTotal.elapsedMicroseconds,
        reintentosRealizados: 0,
      );
    }

    onProgreso?.call(registros, relojTotal.elapsedMilliseconds);

    // Fase 1: Resolución por lotes de metadatos (POST /cards/collection)
    final relojMetadatos = Stopwatch()..start();
    Map<String, CartaScryfall> coleccionResuelta = <String, CartaScryfall>{};
    try {
      coleccionResuelta = await resolverColeccionCartas(
        entradas,
        tokenCancelacion: tokenCancelacion,
        usarCache: usarCache,
      );
    } on ScryfallApiException {
      // Si el endpoint de lote fallara temporalmente, cada worker hará fallback individual
      coleccionResuelta = <String, CartaScryfall>{};
    } on http.ClientException {
      coleccionResuelta = <String, CartaScryfall>{};
    }
    relojMetadatos.stop();

    if (tokenCancelacion?.cancelado ?? false) {
      relojTotal.stop();
      return ResultadoPoolMazo(
        registros: registros,
        kSimultaneas: kEfectiva,
        tiempoMetadatosMicros: relojMetadatos.elapsedMicroseconds,
        tiempoTotalMicros: relojTotal.elapsedMicroseconds,
        reintentosRealizados: 0,
        peticionesHttpRealizadas: _peticionesHttpSalientes - httpIniciales,
        peticionesEvitadas: _peticionesDeduplicadas - evitadasIniciales,
      );
    }

    for (final reg in registros) {
      final clave = reg.entrada.nombre.toLowerCase();
      reg.carta = coleccionResuelta[clave];
    }
    onProgreso?.call(registros, relojTotal.elapsedMilliseconds);

    // Fase 2: Pool de K trabajadores concurrentes para imágenes y fallbacks
    final relojPoolImagenes = Stopwatch()..start();
    int siguienteIndice = 0;
    final numTrabajadores = math.min(kEfectiva, entradas.length);

    Future<void> ejecutarTrabajador(int workerId) async {
      while (!(tokenCancelacion?.cancelado ?? false)) {
        final indiceActual = siguienteIndice++;
        if (indiceActual >= registros.length) {
          break;
        }

        final reg = registros[indiceActual];

        for (int intento = 0; intento <= maxReintentos; intento++) {
          if (tokenCancelacion?.cancelado ?? false) return;

          reg.intentos = intento + 1;
          reg.mensajeError = null;
          reg.registrarTransicion(
            EstadoPeticionScryfall.enCurso,
            relojTotal.elapsedMilliseconds,
            detalle: 'worker #$workerId · intento ${reg.intentos}',
          );
          onProgreso?.call(registros, relojTotal.elapsedMilliseconds);

          try {
            // Fallo provocado deliberadamente para demostrar estado fallida + backoff
            if (provocarFalloPrueba &&
                indiceActual == 0 &&
                intento < fallosSimuladosPrimeraCarta) {
              await Future<void>.delayed(const Duration(milliseconds: 50));
              throw const ScryfallApiException(
                'Fallo temporal provocado (503 Service Unavailable)',
                statusCode: 503,
                esReintentable: true,
              );
            }

            CartaScryfall? carta = reg.carta;
            carta ??= await buscarCartaPorNombre(
              reg.entrada.nombre,
              exacta: false,
              usarCache: usarCache,
            );

            if (tokenCancelacion?.cancelado ?? false) return;

            if (carta == null) {
              reg.mensajeError = 'No encontrada en Scryfall (404)';
              reg.registrarTransicion(
                EstadoPeticionScryfall.fallida,
                relojTotal.elapsedMilliseconds,
                detalle: '404 definitivo',
              );
              onProgreso?.call(registros, relojTotal.elapsedMilliseconds);
              break;
            }

            reg.carta = carta;
            final urlImagen = carta.imagenNormalUrl ?? carta.imagenSmallUrl;
            if (descargarImagenes && urlImagen != null && urlImagen.isNotEmpty) {
              final bytes = await descargarBytesImagen(
                urlImagen,
                usarCache: usarCache,
              );
              if (tokenCancelacion?.cancelado ?? false) return;
              reg.bytesImagen = bytes;
            }

            reg.registrarTransicion(
              EstadoPeticionScryfall.terminada,
              relojTotal.elapsedMilliseconds,
              detalle: 'worker #$workerId · intento ${reg.intentos}',
            );
            onProgreso?.call(registros, relojTotal.elapsedMilliseconds);
            break;
          } on ScryfallApiException catch (e) {
            final puedeReintentar = e.esReintentable && intento < maxReintentos;
            final esperaMs = esperaBaseBackoff.inMilliseconds * (1 << intento);

            reg.mensajeError = puedeReintentar
                ? '${e.mensaje} · reintento en ${esperaMs}ms'
                : e.mensaje;
            reg.registrarTransicion(
              EstadoPeticionScryfall.fallida,
              relojTotal.elapsedMilliseconds,
              detalle: puedeReintentar
                  ? 'reintentando tras ${esperaMs}ms'
                  : 'sin más reintentos',
            );
            onProgreso?.call(registros, relojTotal.elapsedMilliseconds);

            if (!puedeReintentar) {
              break;
            }

            reintentosAcumulados++;
            await Future<void>.delayed(Duration(milliseconds: esperaMs));
          } on http.ClientException catch (e) {
            final puedeReintentar = intento < maxReintentos;
            final esperaMs = esperaBaseBackoff.inMilliseconds * (1 << intento);
            reg.mensajeError = puedeReintentar
                ? 'Error de red · reintento en ${esperaMs}ms'
                : 'Error de red: ${e.message}';
            reg.registrarTransicion(
              EstadoPeticionScryfall.fallida,
              relojTotal.elapsedMilliseconds,
              detalle: puedeReintentar
                  ? 'reintentando tras ${esperaMs}ms'
                  : 'agotado',
            );
            onProgreso?.call(registros, relojTotal.elapsedMilliseconds);

            if (!puedeReintentar) {
              break;
            }

            reintentosAcumulados++;
            await Future<void>.delayed(Duration(milliseconds: esperaMs));
          }
        }
      }
    }

    await Future.wait(
      List<Future<void>>.generate(
        numTrabajadores,
        (i) => ejecutarTrabajador(i + 1),
      ),
    );

    relojPoolImagenes.stop();
    relojTotal.stop();
    return ResultadoPoolMazo(
      registros: registros,
      kSimultaneas: kEfectiva,
      tiempoMetadatosMicros: relojMetadatos.elapsedMicroseconds,
      tiempoPoolImagenesMicros: relojPoolImagenes.elapsedMicroseconds,
      tiempoTotalMicros: relojTotal.elapsedMicroseconds,
      reintentosRealizados: reintentosAcumulados,
      peticionesHttpRealizadas: _peticionesHttpSalientes - httpIniciales,
      peticionesEvitadas: _peticionesDeduplicadas - evitadasIniciales,
    );
  }

  /// Busca una carta individual por nombre exacto o aproximado (`fuzzy`).
  /// Protege la sección crítica con `_cartasEnVuelo` y `_cacheCartas` (Bloque 3)
  /// para evitar llamadas HTTP repetidas si varios widgets piden el mismo comandante.
  Future<CartaScryfall?> buscarCartaPorNombre(
    String nombreCarta, {
    bool exacta = false,
    bool usarCache = true,
  }) {
    final limpio = limpiarNombreLineaMazo(nombreCarta);
    if (limpio.isEmpty) return Future<CartaScryfall?>.value(null);

    final claveNombre = limpio.toLowerCase();
    final claveVuelo = '${exacta ? "exact" : "fuzzy"}:$claveNombre';

    // Sección crítica síncrona antes del primer await:
    // 1. Acierto en caché de metadatos ya resueltos.
    if (usarCache && _cacheCartas.containsKey(claveNombre)) {
      _peticionesDeduplicadas++;
      return Future<CartaScryfall?>.value(_cacheCartas[claveNombre]);
    }

    // 2. Coalescing: si hay una petición idéntica en vuelo, reutilizar su Future.
    final enVueloExistente = _cartasEnVuelo[claveVuelo];
    if (enVueloExistente != null) {
      _peticionesDeduplicadas++;
      return enVueloExistente;
    }

    // 3. Registrar síncronamente la nueva petición en vuelo y limpiarla al concluir.
    final futuro = _ejecutarBusquedaCartaHttp(
      limpio,
      exacta: exacta,
      claveSolicitada: claveNombre,
    );
    _cartasEnVuelo[claveVuelo] = futuro;
    futuro.whenComplete(() {
      if (identical(_cartasEnVuelo[claveVuelo], futuro)) {
        _cartasEnVuelo.remove(claveVuelo);
      }
    });
    return futuro;
  }

  Future<CartaScryfall?> _ejecutarBusquedaCartaHttp(
    String nombreLimpio, {
    required bool exacta,
    required String claveSolicitada,
  }) async {
    final parametro = exacta ? 'exact' : 'fuzzy';
    final uri = Uri.parse('$baseUrl/cards/named').replace(
      queryParameters: {parametro: nombreLimpio},
    );

    try {
      _peticionesHttpSalientes++;
      final response = await _client
          .get(uri, headers: cabecerasScryfall)
          .timeout(timeoutPeticion);

      if (response.statusCode == 200) {
        final mapa = jsonDecode(response.body) as Map<String, dynamic>;
        final carta = CartaScryfall.fromJson(mapa);
        _guardarCartaEnCache(carta, aliasSolicitado: claveSolicitada);
        return carta;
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

    _peticionesHttpSalientes++;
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
    limpiarCaches();
    if (_poseeCliente) {
      _client.close();
    }
  }
}
