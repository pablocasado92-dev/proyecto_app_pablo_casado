// =====================================================================
// tool/generar_evidencias_ai2.dart
// ---------------------------------------------------------------------
// Script ejecutable en el equipo del estudiante mediante:
//   flutter test tool/generar_evidencias_ai2.dart
//
// Ejecuta los 4 bloques de la Actividad Individual AI2 (0490 PSP UT02)
// sobre el código real de ScryfallAdmin y guarda las trazas y recuentos
// reales en la carpeta `evidencias_ai2/` del repositorio.
// =====================================================================
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_app_pablo_casado/admins/scryfall_admin.dart';
import 'package:proyecto_app_pablo_casado/fb_objects/carta_scryfall.dart';

/// Lista real de un mazo Commander completo (65 cartas únicas de Magic: The Gathering)
/// para medir la curva K = 1, 4, 8 y 16 contra Scryfall sin caché.
const List<String> _mazoCommander65Cartas = <String>[
  'Atraxa, Praetors\' Voice',
  'Sol Ring',
  'Arcane Signet',
  'Command Tower',
  'Swords to Plowshares',
  'Path to Exile',
  'Counterspell',
  'Cyclonic Rift',
  'Rhystic Study',
  'Smothering Tithe',
  'Cultivate',
  'Kodama\'s Reach',
  'Rampant Growth',
  'Farseek',
  'Three Visits',
  'Nature\'s Lore',
  'Birds of Paradise',
  'Noble Hierarch',
  'Eternal Witness',
  'Teferi\'s Protection',
  'Heroic Intervention',
  'Beast Within',
  'Generous Gift',
  'Assassin\'s Trophy',
  'Anguished Unmaking',
  'Demonic Tutor',
  'Vampiric Tutor',
  'Mystical Tutor',
  'Worldly Tutor',
  'Enlightened Tutor',
  'Sylvan Library',
  'Mystic Remora',
  'Esper Sentinel',
  'Dockside Extortionist',
  'Llanowar Elves',
  'Elvish Mystic',
  'Fyndhorn Elves',
  'Bloom Tender',
  'Faeburrow Elder',
  'Doubling Season',
  'Vorinclex, Monstrous Raider',
  'Deepglow Skate',
  'Evolution Sage',
  'Flux Channeler',
  'Inexorable Tide',
  'Karn\'s Bastion',
  'Contagion Engine',
  'Astral Cornucopia',
  'Everflowing Chalice',
  'Fellwar Stone',
  'Chromatic Lantern',
  'Lightning Greaves',
  'Swiftfoot Boots',
  'Skullclamp',
  'Sensei\'s Divining Top',
  'Brainstorm',
  'Ponder',
  'Preordain',
  'Swan Song',
  'Fierce Guardianship',
  'Force of Will',
  'Mana Drain',
  'Wrath of God',
  'Farewell',
  'Toxic Deluge',
];

void main() {
  setUpAll(() {
    // Desactiva el bloqueo HTTP de flutter_test para realizar peticiones reales
    HttpOverrides.global = null;
  });

  test(
    'Generar todas las evidencias reales de la AI2 en evidencias_ai2/',
    () async {
      final dir = Directory('evidencias_ai2');
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }

      final fecha = DateTime.now().toIso8601String();
      final sistema = '${Platform.operatingSystem} (${Platform.operatingSystemVersion})';

      // =====================================================================
      // BLOQUE 1 — ESPERAR O CALCULAR (Stopwatch HTTP vs jsonDecode + Isolate)
      // =====================================================================
      final b1 = StringBuffer()
        ..writeln('=== BLOQUE 1: ESPERAR O CALCULAR (STOPWATCH + ISOLATE.RUN + CIERRE LIMPIO) ===')
        ..writeln('Fecha de ejecución: $fecha')
        ..writeln('Entorno: $sistema')
        ..writeln('Endpoint real: https://api.scryfall.com/cards/search?q=f:commander&order=edhrec&page=1')
        ..writeln();

      final adminB1 = ScryfallAdmin(timeoutPeticion: const Duration(seconds: 25));
      try {
        final trazasUi = <String>[];
        final resUi = await adminB1.descargarCatalogoCartas(
          query: 'f:commander',
          pagina: 1,
          usarIsolate: false,
          onTrazaCiclo: trazasUi.add,
        );

        await Future<void>.delayed(const Duration(milliseconds: 250));

        final trazasIso = <String>[];
        final resIso = await adminB1.descargarCatalogoCartas(
          query: 'f:commander',
          pagina: 1,
          usarIsolate: true,
          onTrazaCiclo: trazasIso.add,
        );

        b1
          ..writeln('--- 1A. Decodificación en Hilo Principal (UI Isolate) ---')
          ..writeln('Payload recibido: ${(resUi.bytesRecibidos / 1024).toStringAsFixed(1)} KB (${resUi.cartas.length} cartas)')
          ..writeln('Tiempo Red HTTP (await): ${resUi.tiempoHttpMs.toStringAsFixed(2)} ms (${resUi.tiempoHttpMicros} us)')
          ..writeln('Tiempo jsonDecode (UI):  ${resUi.tiempoJsonMs.toStringAsFixed(2)} ms (${resUi.tiempoJsonMicros} us)')
          ..writeln('Isolates activos al terminar: ${adminB1.isolatesActivos}')
          ..writeln('Traza:')
          ..writeln(trazasUi.map((l) => '  $l').join('\n'))
          ..writeln()
          ..writeln('--- 1B. Decodificación en Isolate.run (Hilo Secundario) ---')
          ..writeln('Payload recibido: ${(resIso.bytesRecibidos / 1024).toStringAsFixed(1)} KB (${resIso.cartas.length} cartas)')
          ..writeln('Tiempo Red HTTP (await):     ${resIso.tiempoHttpMs.toStringAsFixed(2)} ms (${resIso.tiempoHttpMicros} us)')
          ..writeln('Tiempo jsonDecode (Isolate): ${resIso.tiempoJsonMs.toStringAsFixed(2)} ms (${resIso.tiempoJsonMicros} us)')
          ..writeln('Isolates activos al terminar: ${adminB1.isolatesActivos}')
          ..writeln('Traza ciclo de vida:')
          ..writeln(trazasIso.map((l) => '  $l').join('\n'))
          ..writeln();

        // 1C. Demostración de cierre limpio del isolate y socket al cerrar la pantalla
        final serverCancel = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final recibida = Completer<void>();
        serverCancel.listen((req) async {
          if (!recibida.isCompleted) recibida.complete();
          await Future<void>.delayed(const Duration(seconds: 2));
          try {
            req.response
              ..statusCode = HttpStatus.ok
              ..write('{"data":[]}');
            await req.response.close();
          } catch (_) {}
        });

        final adminCancel = ScryfallAdmin(
          baseUrl: 'http://127.0.0.1:${serverCancel.port}',
          timeoutPeticion: const Duration(seconds: 10),
        );
        final token = TokenCancelacionScryfall();
        final trazasCancel = <String>[];
        final futuroCancel = adminCancel.descargarCatalogoCartas(
          query: 'f:commander',
          usarIsolate: true,
          tokenCancelacion: token,
          onTrazaCiclo: trazasCancel.add,
        );
        await recibida.future;
        token.cancelar();
        String errorCancel = '';
        try {
          await futuroCancel;
        } catch (e) {
          errorCancel = e.toString();
        }
        await serverCancel.close(force: true);

        b1
          ..writeln('--- 1C. Cierre de pantalla (dispose) a mitad de descarga ---')
          ..writeln('Resultado capturado tras cancelar token: $errorCancel')
          ..writeln('Isolates activos tras cierre: ${adminCancel.isolatesActivos}')
          ..writeln('Trazas de cancelación:')
          ..writeln(trazasCancel.map((l) => '  $l').join('\n'));
        adminCancel.dispose();
      } finally {
        adminB1.dispose();
      }

      File('evidencias_ai2/bloque1_stopwatch_isolate.txt')
          .writeAsStringSync(b1.toString());

      // =====================================================================
      // BLOQUE 2 — POOL CONCURRENTE (K = 1, 4, 8, 16) + ESTADOS Y BACKOFF
      // =====================================================================
      final b2 = StringBuffer()
        ..writeln('=== BLOQUE 2: POOL CONCURRENTE (K = 1, 4, 8, 16), ESTADOS Y BACKOFF ===')
        ..writeln('Fecha de ejecución: $fecha')
        ..writeln('Mazo Commander real: ${_mazoCommander65Cartas.length} cartas únicas contra Scryfall + CDN cards.scryfall.io')
        ..writeln();

      final entradas65 = _mazoCommander65Cartas
          .asMap()
          .entries
          .map(
            (e) => EntradaCartaMazo(
              nombre: e.value,
              cantidad: 1,
              esComandante: e.key == 0,
            ),
          )
          .toList();

      final adminB2 = ScryfallAdmin(
        maxConcurrentesCola: 16,
        timeoutPeticion: const Duration(seconds: 25),
      );
      try {
        b2.writeln('--- 2A. Curva de tiempos para K = 1, 4, 8 y 16 (sin caché entre rondas) ---');
        b2.writeln('K  | Metadatos (ms) | Pool Imágenes (ms) | Total (ms) | Terminadas | Fallidas | HTTP Reales');
        b2.writeln('---|----------------|--------------------|------------|------------|----------|------------');

        for (final k in const <int>[1, 4, 8, 16]) {
          adminB2.limpiarCaches(reiniciarContadores: true);
          final res = await adminB2.cargarMazoConPool(
            entradas: entradas65,
            kSimultaneas: k,
            usarCache: false,
            descargarImagenes: true,
          );
          b2.writeln(
            '${k.toString().padRight(2)} | '
            '${res.tiempoMetadatosMs.toStringAsFixed(1).padLeft(14)} | '
            '${res.tiempoPoolImagenesMs.toStringAsFixed(1).padLeft(18)} | '
            '${res.tiempoTotalMs.toStringAsFixed(1).padLeft(10)} | '
            '${res.contarPorEstado(EstadoPeticionScryfall.terminada).toString().padLeft(10)} | '
            '${res.contarPorEstado(EstadoPeticionScryfall.fallida).toString().padLeft(8)} | '
            '${res.peticionesHttpRealizadas.toString().padLeft(11)}',
          );
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }

        b2
          ..writeln()
          ..writeln('--- 2B. Registro de los 4 estados y reintentos con espera creciente (fallo 503 provocado) ---');

        adminB2.limpiarCaches(reiniciarContadores: true);
        final resFallo = await adminB2.cargarMazoConPool(
          entradas: entradas65.take(4).toList(),
          kSimultaneas: 2,
          usarCache: false,
          provocarFalloPrueba: true,
          fallosSimuladosPrimeraCarta: 2,
          esperaBaseBackoff: const Duration(milliseconds: 400),
        );

        b2.writeln(
          'Resumen: terminadas=${resFallo.contarPorEstado(EstadoPeticionScryfall.terminada)}, '
          'fallidas=${resFallo.contarPorEstado(EstadoPeticionScryfall.fallida)}, '
          'reintentosRealizados=${resFallo.reintentosRealizados}, '
          'tiempoTotal=${resFallo.tiempoTotalMs.toStringAsFixed(1)} ms',
        );
        b2.writeln('Transiciones de estado de la carta con fallo provocado (${resFallo.registros.first.entrada.nombre}):');
        for (final linea in resFallo.registros.first.historialEstados) {
          b2.writeln('  $linea');
        }
        b2.writeln('Transiciones de otra carta del mismo lote (${resFallo.registros[1].entrada.nombre}):');
        for (final linea in resFallo.registros[1].historialEstados) {
          b2.writeln('  $linea');
        }
      } finally {
        adminB2.dispose();
      }

      File('evidencias_ai2/bloque2_curva_k_y_reintentos.txt')
          .writeAsStringSync(b2.toString());

      // =====================================================================
      // BLOQUE 3 — NO PEDIR DOS VECES LO MISMO (100 EJECUCIONES ANTES VS DESPUÉS)
      // =====================================================================
      final b3 = StringBuffer()
        ..writeln('=== BLOQUE 3: NO PEDIR DOS VECES LO MISMO (100 EJECUCIONES ANTES VS DESPUÉS) ===')
        ..writeln('Fecha de ejecución: $fecha')
        ..writeln('Escenario: Pantalla A (MazosView / MiniaturaCartaScryfall) y Pantalla B (DetalleMazoScryfallView / PerfilContactoView)')
        ..writeln('           piden simultáneamente el recurso "/cards/named?fuzzy=Sol+Ring" en 100 ejecuciones (latencia real 20 ms, caché limpia por ronda).')
        ..writeln();

      int hitsServidor = 0;
      final serverB3 = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      serverB3.listen((HttpRequest req) async {
        hitsServidor++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode(<String, dynamic>{
              'id': 'sol-ring-c21',
              'name': 'Sol Ring',
              'type_line': 'Artifact',
              'mana_cost': '{1}',
            }),
          );
        await req.response.close();
      });

      final adminB3 = ScryfallAdmin(
        baseUrl: 'http://127.0.0.1:${serverB3.port}',
        maxConcurrentesCola: 8,
        timeoutPeticion: const Duration(seconds: 5),
      );

      try {
        const int ejecuciones = 100;

        // ANTES (protegerSeccionCritica: false)
        hitsServidor = 0;
        adminB3.limpiarCaches(reiniciarContadores: true);
        final swAntes = Stopwatch()..start();
        for (int i = 1; i <= ejecuciones; i++) {
          adminB3.limpiarCaches();
          await Future.wait(<Future<CartaScryfall?>>[
            adminB3.buscarCartaPorNombre(
              'Sol Ring',
              usarCache: false,
              protegerSeccionCritica: false,
            ),
            adminB3.buscarCartaPorNombre(
              'Sol Ring',
              usarCache: false,
              protegerSeccionCritica: false,
            ),
          ]);
        }
        swAntes.stop();
        final hitsAntes = hitsServidor;
        final dupAntes = hitsAntes - ejecuciones;

        // DESPUÉS (protegerSeccionCritica: true)
        hitsServidor = 0;
        adminB3.limpiarCaches(reiniciarContadores: true);
        final swDespues = Stopwatch()..start();
        for (int i = 1; i <= ejecuciones; i++) {
          adminB3.limpiarCaches();
          await Future.wait(<Future<CartaScryfall?>>[
            adminB3.buscarCartaPorNombre(
              'Sol Ring',
              usarCache: false,
              protegerSeccionCritica: true,
            ),
            adminB3.buscarCartaPorNombre(
              'Sol Ring',
              usarCache: false,
              protegerSeccionCritica: true,
            ),
          ]);
        }
        swDespues.stop();
        final hitsDespues = hitsServidor;
        final dupDespues = hitsDespues - ejecuciones;

        b3
          ..writeln('--- RECUENTO ANTES (sin mapa de peticiones en vuelo) ---')
          ..writeln('Ejecuciones simultáneas (2 pantallas a la vez): $ejecuciones')
          ..writeln('Peticiones solicitadas por la UI:               ${ejecuciones * 2}')
          ..writeln('Llamadas HTTP recibidas en servidor:            $hitsAntes')
          ..writeln('Llamadas DUPLICADAS contabilizadas:             $dupAntes')
          ..writeln('Tiempo total 100 ejecuciones:                   ${swAntes.elapsedMilliseconds} ms')
          ..writeln()
          ..writeln('--- RECUENTO DESPUÉS (con sección crítica _cartasEnVuelo) ---')
          ..writeln('Ejecuciones simultáneas (2 pantallas a la vez): $ejecuciones')
          ..writeln('Peticiones solicitadas por la UI:               ${ejecuciones * 2}')
          ..writeln('Llamadas HTTP recibidas en servidor:            $hitsDespues')
          ..writeln('Llamadas DUPLICADAS contabilizadas:             $dupDespues')
          ..writeln('Peticiones deduplicadas (coalescing en vuelo):  ${adminB3.peticionesDeduplicadas}')
          ..writeln('Tiempo total 100 ejecuciones:                   ${swDespues.elapsedMilliseconds} ms');
      } finally {
        adminB3.dispose();
        await serverB3.close(force: true);
      }

      File('evidencias_ai2/bloque3_duplicados_100_ejecuciones.txt')
          .writeAsStringSync(b3.toString());

      // =====================================================================
      // BLOQUE 4 — COLA CON PRIORIDAD (USUARIO > FONDO) + ANTI-INANICIÓN
      // =====================================================================
      final b4 = StringBuffer()
        ..writeln('=== BLOQUE 4: COLA CON PRIORIDAD (USUARIO VS FONDO) Y ANTI-INANICIÓN ===')
        ..writeln('Fecha de ejecución: $fecha')
        ..writeln('Configuración de cola: maxConcurrentesCola=1, maxTurnosUsuarioSinFondo=3')
        ..writeln();

      final serverB4 = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      serverB4.listen((HttpRequest req) async {
        await Future<void>.delayed(const Duration(milliseconds: 25));
        final nombre = req.uri.queryParameters['fuzzy'] ?? 'Carta';
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(<String, dynamic>{'id': nombre, 'name': nombre}));
        await req.response.close();
      });

      try {
        // Traza 4A: El usuario adelanta a la sincronización de fondo
        final admin4A = ScryfallAdmin(
          baseUrl: 'http://127.0.0.1:${serverB4.port}',
          maxConcurrentesCola: 1,
          maxTurnosUsuarioSinFondo: 3,
        );
        final tareas4A = <Future<CartaScryfall?>>[
          admin4A.buscarCartaPorNombre(
            'SyncFondo_1 (Command Tower)',
            usarCache: false,
            prioridad: PrioridadPeticionScryfall.fondo,
          ),
          admin4A.buscarCartaPorNombre(
            'SyncFondo_2 (Arcane Signet)',
            usarCache: false,
            prioridad: PrioridadPeticionScryfall.fondo,
          ),
          admin4A.buscarCartaPorNombre(
            'SyncFondo_3 (Cultivate)',
            usarCache: false,
            prioridad: PrioridadPeticionScryfall.fondo,
          ),
          admin4A.buscarCartaPorNombre(
            'Usuario_1 (Atraxa)',
            usarCache: false,
            prioridad: PrioridadPeticionScryfall.usuario,
          ),
          admin4A.buscarCartaPorNombre(
            'Usuario_2 (Sol Ring)',
            usarCache: false,
            prioridad: PrioridadPeticionScryfall.usuario,
          ),
        ];
        await Future.wait(tareas4A);

        b4.writeln('--- TRAZA 4A: Peticiones de USUARIO adelantan a sincronización de FONDO ---');
        b4.writeln('(Se encolan primero 3 tareas de FONDO y enseguida 2 peticiones de USUARIO)');
        for (final reg in admin4A.historialDespachos) {
          b4.writeln('  ${reg.formatearLinea()}');
        }
        admin4A.dispose();

        // Traza 4B: Flujo continuo de usuario — la sincronización de fondo acaba ejecutándose
        final admin4B = ScryfallAdmin(
          baseUrl: 'http://127.0.0.1:${serverB4.port}',
          maxConcurrentesCola: 1,
          maxTurnosUsuarioSinFondo: 3,
        );
        final tareas4B = <Future<CartaScryfall?>>[
          admin4B.buscarCartaPorNombre(
            'Usuario_01 (Inicio)',
            usarCache: false,
            prioridad: PrioridadPeticionScryfall.usuario,
          ),
          admin4B.buscarCartaPorNombre(
            'SyncFondo_A (Precarga Mazo 1)',
            usarCache: false,
            prioridad: PrioridadPeticionScryfall.fondo,
          ),
          admin4B.buscarCartaPorNombre(
            'SyncFondo_B (Precarga Mazo 2)',
            usarCache: false,
            prioridad: PrioridadPeticionScryfall.fondo,
          ),
          for (int i = 2; i <= 10; i++)
            admin4B.buscarCartaPorNombre(
              'Usuario_${i.toString().padLeft(2, "0")} (Navegacion continua)',
              usarCache: false,
              prioridad: PrioridadPeticionScryfall.usuario,
            ),
        ];
        await Future.wait(tareas4B);

        b4
          ..writeln()
          ..writeln('--- TRAZA 4B: Carga continua de USUARIO sin inanición de FONDO ---')
          ..writeln('(Mecanismo: tras maxTurnosUsuarioSinFondo=3 despachos seguidos de USUARIO con FONDO esperando, se promueve 1 tarea de FONDO)');
        for (final reg in admin4B.historialDespachos) {
          b4.writeln('  ${reg.formatearLinea()}');
        }
        admin4B.dispose();
      } finally {
        await serverB4.close(force: true);
      }

      File('evidencias_ai2/bloque4_traza_prioridad_y_antiinanicion.txt')
          .writeAsStringSync(b4.toString());

      expect(File('evidencias_ai2/bloque1_stopwatch_isolate.txt').existsSync(), isTrue);
      expect(File('evidencias_ai2/bloque2_curva_k_y_reintentos.txt').existsSync(), isTrue);
      expect(File('evidencias_ai2/bloque3_duplicados_100_ejecuciones.txt').existsSync(), isTrue);
      expect(File('evidencias_ai2/bloque4_traza_prioridad_y_antiinanicion.txt').existsSync(), isTrue);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
