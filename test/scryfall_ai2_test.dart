import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_app_pablo_casado/admins/scryfall_admin.dart';
import 'package:proyecto_app_pablo_casado/fb_objects/carta_scryfall.dart';

/// Crea un JSON realista con [numCartas] cartas de Scryfall para pruebas
/// deterministas de `Stopwatch` e `Isolate.run` sin depender de red externa.
String _generarCatalogoJsonGrande(int numCartas) {
  final lista = List<Map<String, dynamic>>.generate(numCartas, (i) {
    return <String, dynamic>{
      'id': 'card-id-$i',
      'name': 'Carta MTG Prueba #$i',
      'mana_cost': '{2}{U}',
      'type_line': 'Creature — Wizard',
      'oracle_text':
          'Cuando esta criatura entre al campo de batalla, roba una carta y adivina 1. ' *
          4,
      'artist': 'Artista Prueba $i',
      'set': 'tst',
      'set_name': 'Edicion de Prueba',
      'rarity': 'rare',
      'color_identity': <String>['U'],
      'image_uris': <String, dynamic>{
        'small': 'https://cards.scryfall.io/small/front/0/0/card-$i.jpg',
        'normal': 'https://cards.scryfall.io/normal/front/0/0/card-$i.jpg',
      },
      'prices': <String, dynamic>{'eur': '1.50'},
      'legalities': <String, dynamic>{'commander': 'legal', 'modern': 'legal'},
    };
  });

  return jsonEncode(<String, dynamic>{
    'object': 'list',
    'total_cards': numCartas,
    'has_more': true,
    'data': lista,
  });
}

void main() {
  setUpAll(() {
    // Permitir conexiones loopback locales (127.0.0.1) dentro de flutter test
    HttpOverrides.global = null;
  });

  group('Bloque 1 — Esperar o calcular (Stopwatch + Isolate.run + cierre limpio)', () {
    test(
      'Mide HTTP y jsonDecode por separado y decodifica en Isolate.run sin dejar isolates activos',
      () async {
        final payloadGrande = _generarCatalogoJsonGrande(220);
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((HttpRequest req) async {
          await Future<void>.delayed(const Duration(milliseconds: 35));
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(payloadGrande);
          await req.response.close();
        });

        final admin = ScryfallAdmin(
          baseUrl: 'http://127.0.0.1:${server.port}',
          timeoutPeticion: const Duration(seconds: 5),
        );
        addTearDown(admin.dispose);

        final trazas = <String>[];
        final resultado = await admin.descargarCatalogoCartas(
          query: 'f:commander',
          usarIsolate: true,
          onTrazaCiclo: trazas.add,
        );

        expect(resultado.cartas.length, 220);
        expect(resultado.ejecutadoEnIsolate, isTrue);
        expect(resultado.tiempoHttpMicros, greaterThan(0));
        expect(resultado.tiempoJsonMicros, greaterThan(0));
        expect(admin.isolatesActivos, 0);
        expect(
          resultado.trazaCicloIsolate,
          contains('Isolate finalizado y ReceivePort cerrado'),
        );
        expect(trazas.any((t) => t.contains('Isolate.run iniciado')), isTrue);
      },
    );

    test(
      'Al cancelar el token (cierre de pantalla), aborta el socket y no deja isolates activos',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        final peticionRecibida = Completer<void>();
        server.listen((HttpRequest req) async {
          if (!peticionRecibida.isCompleted) {
            peticionRecibida.complete();
          }
          await Future<void>.delayed(const Duration(seconds: 3));
          try {
            req.response
              ..statusCode = HttpStatus.ok
              ..write(_generarCatalogoJsonGrande(10));
            await req.response.close();
          } catch (_) {
            // El cliente cerró el socket al cancelar la vista
          }
        });

        final admin = ScryfallAdmin(
          baseUrl: 'http://127.0.0.1:${server.port}',
          timeoutPeticion: const Duration(seconds: 5),
        );
        addTearDown(admin.dispose);

        final token = TokenCancelacionScryfall();
        final trazas = <String>[];

        final futuroCarga = admin.descargarCatalogoCartas(
          query: 'f:commander',
          usarIsolate: true,
          tokenCancelacion: token,
          onTrazaCiclo: trazas.add,
        );

        await peticionRecibida.future;
        token.cancelar();

        await expectLater(futuroCarga, throwsA(isA<ScryfallApiException>()));
        expect(admin.isolatesActivos, 0);
        expect(
          trazas.any((t) => t.contains('Socket HTTP cerrado al cancelar')),
          isTrue,
        );
      },
    );
  });

  group('Bloque 2 — Pool concurrente K, estados y reintentos con backoff', () {
    test(
      'Respeta el límite exacto de K peticiones simultáneas y reduce el tiempo al subir K',
      () async {
        int activasAhora = 0;
        int picoActivas = 0;

        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((HttpRequest req) async {
          if (req.uri.path == '/cards/collection') {
            final body = await utf8.decoder.bind(req).join();
            final decoded = jsonDecode(body) as Map<String, dynamic>;
            final ids = decoded['identifiers'] as List<dynamic>;
            final data = ids.asMap().entries.map((entry) {
              final nombre = (entry.value as Map<String, dynamic>)['name'];
              return <String, dynamic>{
                'id': 'c-${entry.key}',
                'name': nombre,
                'image_uris': <String, dynamic>{
                  'normal': 'http://127.0.0.1:${server.port}/img/${entry.key}.jpg',
                },
              };
            }).toList();
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(jsonEncode(<String, dynamic>{'data': data}));
            await req.response.close();
            return;
          }

          activasAhora++;
          if (activasAhora > picoActivas) picoActivas = activasAhora;
          await Future<void>.delayed(const Duration(milliseconds: 25));
          activasAhora--;

          req.response
            ..statusCode = HttpStatus.ok
            ..add(<int>[0xFF, 0xD8, 0xFF, 0xD9]);
          await req.response.close();
        });

        final admin = ScryfallAdmin(
          baseUrl: 'http://127.0.0.1:${server.port}',
          timeoutPeticion: const Duration(seconds: 5),
        );
        addTearDown(admin.dispose);

        final entradas = List<EntradaCartaMazo>.generate(
          16,
          (i) => EntradaCartaMazo(nombre: 'Carta $i', cantidad: 1),
        );

        picoActivas = 0;
        final resK1 = await admin.cargarMazoConPool(
          entradas: entradas,
          kSimultaneas: 1,
          usarCache: false,
        );
        expect(picoActivas, lessThanOrEqualTo(1));
        expect(resK1.contarPorEstado(EstadoPeticionScryfall.terminada), 16);

        admin.limpiarCaches();
        picoActivas = 0;
        final resK8 = await admin.cargarMazoConPool(
          entradas: entradas,
          kSimultaneas: 8,
          usarCache: false,
        );
        expect(picoActivas, lessThanOrEqualTo(8));
        expect(picoActivas, greaterThan(1));
        expect(resK8.contarPorEstado(EstadoPeticionScryfall.terminada), 16);
        expect(resK8.tiempoPoolImagenesMicros, lessThan(resK1.tiempoPoolImagenesMicros));
      },
    );

    test(
      'Registra los 4 estados y reintenta con espera creciente ante fallo 503 provocado',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((HttpRequest req) async {
          if (req.uri.path == '/cards/collection') {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, dynamic>{
                  'data': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'id': 'sol-ring',
                      'name': 'Sol Ring',
                      'image_uris': <String, dynamic>{
                        'normal': 'http://127.0.0.1:${server.port}/img/sol.jpg',
                      },
                    },
                  ],
                }),
              );
            await req.response.close();
            return;
          }
          req.response
            ..statusCode = HttpStatus.ok
            ..add(<int>[1, 2, 3, 4]);
          await req.response.close();
        });

        final admin = ScryfallAdmin(
          baseUrl: 'http://127.0.0.1:${server.port}',
          timeoutPeticion: const Duration(seconds: 5),
        );
        addTearDown(admin.dispose);

        final res = await admin.cargarMazoConPool(
          entradas: const <EntradaCartaMazo>[
            EntradaCartaMazo(nombre: 'Sol Ring', cantidad: 1),
          ],
          kSimultaneas: 1,
          usarCache: false,
          provocarFalloPrueba: true,
          fallosSimuladosPrimeraCarta: 2,
          esperaBaseBackoff: const Duration(milliseconds: 50),
        );

        final reg = res.registros.first;
        expect(reg.estado, EstadoPeticionScryfall.terminada);
        expect(reg.intentos, 3);
        expect(res.reintentosRealizados, 2);

        final historial = reg.historialEstados.join('\n');
        expect(historial, contains('en cola'));
        expect(historial, contains('en curso'));
        expect(historial, contains('fallida (reintentando tras 50ms)'));
        expect(historial, contains('fallida (reintentando tras 100ms)'));
        expect(historial, contains('terminada'));
      },
    );
  });

  group('Bloque 3 — No pedir dos veces lo mismo (100 ejecuciones antes vs después)', () {
    test(
      'Dos pantallas pidiendo el mismo recurso en 100 ejecuciones: 100 duplicadas antes vs 0 después',
      () async {
        int llamadasServidor = 0;
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((HttpRequest req) async {
          llamadasServidor++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode(<String, dynamic>{
                'id': 'sol-ring-id',
                'name': 'Sol Ring',
                'type_line': 'Artifact',
              }),
            );
          await req.response.close();
        });

        final admin = ScryfallAdmin(
          baseUrl: 'http://127.0.0.1:${server.port}',
          maxConcurrentesCola: 8,
          timeoutPeticion: const Duration(seconds: 5),
        );
        addTearDown(admin.dispose);

        const int totalEjecuciones = 100;

        // ANTES: sin protección de sección crítica
        llamadasServidor = 0;
        admin.limpiarCaches(reiniciarContadores: true);
        for (int i = 0; i < totalEjecuciones; i++) {
          admin.limpiarCaches();
          await Future.wait(<Future<CartaScryfall?>>[
            admin.buscarCartaPorNombre(
              'Sol Ring',
              usarCache: false,
              protegerSeccionCritica: false,
            ),
            admin.buscarCartaPorNombre(
              'Sol Ring',
              usarCache: false,
              protegerSeccionCritica: false,
            ),
          ]);
        }
        final llamadasAntes = llamadasServidor;
        final duplicadasAntes = llamadasAntes - totalEjecuciones;
        expect(llamadasAntes, 200);
        expect(duplicadasAntes, 100);

        // DESPUÉS: con mapa de peticiones en vuelo (_cartasEnVuelo)
        llamadasServidor = 0;
        admin.limpiarCaches(reiniciarContadores: true);
        for (int i = 0; i < totalEjecuciones; i++) {
          admin.limpiarCaches();
          await Future.wait(<Future<CartaScryfall?>>[
            admin.buscarCartaPorNombre(
              'Sol Ring',
              usarCache: false,
              protegerSeccionCritica: true,
            ),
            admin.buscarCartaPorNombre(
              'Sol Ring',
              usarCache: false,
              protegerSeccionCritica: true,
            ),
          ]);
        }
        final llamadasDespues = llamadasServidor;
        final duplicadasDespues = llamadasDespues - totalEjecuciones;
        expect(llamadasDespues, 100);
        expect(duplicadasDespues, 0);
        expect(admin.peticionesDeduplicadas, 100);
      },
    );
  });

  group('Bloque 4 — Cola con prioridad usuario vs fondo y anti-inanición', () {
    test(
      'Las peticiones del usuario adelantan a las de fondo y el mecanismo anti-inanición evita bloqueos',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((HttpRequest req) async {
          await Future<void>.delayed(const Duration(milliseconds: 15));
          final nombre = req.uri.queryParameters['fuzzy'] ?? 'Carta';
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(<String, dynamic>{'id': nombre, 'name': nombre}));
          await req.response.close();
        });

        final admin = ScryfallAdmin(
          baseUrl: 'http://127.0.0.1:${server.port}',
          maxConcurrentesCola: 1,
          maxTurnosUsuarioSinFondo: 3,
          timeoutPeticion: const Duration(seconds: 5),
        );
        addTearDown(admin.dispose);

        // Encolamos primero 3 tareas de fondo y acto seguido 6 tareas de usuario
        final tareas = <Future<CartaScryfall?>>[
          admin.buscarCartaPorNombre(
            'Fondo 1',
            usarCache: false,
            prioridad: PrioridadPeticionScryfall.fondo,
          ),
          admin.buscarCartaPorNombre(
            'Fondo 2',
            usarCache: false,
            prioridad: PrioridadPeticionScryfall.fondo,
          ),
          admin.buscarCartaPorNombre(
            'Fondo 3',
            usarCache: false,
            prioridad: PrioridadPeticionScryfall.fondo,
          ),
          for (int u = 1; u <= 6; u++)
            admin.buscarCartaPorNombre(
              'Usuario $u',
              usarCache: false,
              prioridad: PrioridadPeticionScryfall.usuario,
            ),
        ];

        await Future.wait(tareas);

        final historial = admin.historialDespachos;
        expect(historial.length, 9);

        // La primera entra inmediatamente (Fondo 1 ocupando el slot libre),
        // luego los 3 primeros turnos de usuario adelantan a Fondo 2 y Fondo 3
        expect(historial[0].descripcion, contains('Fondo 1'));
        expect(historial[1].prioridad, PrioridadPeticionScryfall.usuario);
        expect(historial[2].prioridad, PrioridadPeticionScryfall.usuario);
        expect(historial[3].prioridad, PrioridadPeticionScryfall.usuario);

        // Tras 3 turnos consecutivos de usuario, se promueve Fondo 2 por anti-inanición
        expect(historial[4].prioridad, PrioridadPeticionScryfall.fondo);
        expect(historial[4].promovidaContraInanicion, isTrue);
        expect(historial[4].formatearLinea(), contains('+ANTI-INANICION'));

        // Todas las entradas tienen ID único REQ-XXXX y marca de tiempo ISO-8601
        for (final reg in historial) {
          expect(reg.idPeticion, matches(RegExp(r'^REQ-\d{4}$')));
          expect(reg.marcaDespacho, isNotNull);
        }
      },
    );
  });
}
