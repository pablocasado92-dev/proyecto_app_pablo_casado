import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_app_pablo_casado/admins/location_admin.dart';
import 'package:proyecto_app_pablo_casado/fb_objects/perfil.dart';

void main() {
  group(
    'SPEC-002 / Bloque 5: Pruebas TDD de Geolocalización en Modelo Perfil',
    () {
      test('RF-06 / RF-07: Serialización y deserialización de GeoPoint y Timestamp de posición', () {
        final ahora = Timestamp.now();
        const double latEsperada = 40.416775;
        const double lngEsperada = -3.703790;
        final GeoPoint posicionEsperada = GeoPoint(latEsperada, lngEsperada);

        final perfil = Perfil(
          uid: 'user-geo-123',
          name: 'Pablo Geo',
          email: 'pablo.geo@example.com',
          posicion: posicionEsperada,
          fechaPosicion: ahora,
        );

        expect(perfil.posicion, isNotNull);
        expect(perfil.posicion!.latitude, closeTo(latEsperada, 0.0001));
        expect(perfil.posicion!.longitude, closeTo(lngEsperada, 0.0001));
        expect(perfil.fechaPosicion, equals(ahora));

        // Conversión a mapa de Firestore
        final map = perfil.toFirestore();
        expect(map.containsKey('posicion'), isTrue);
        expect(map['posicion'], isA<GeoPoint>());
        expect(
          (map['posicion'] as GeoPoint).latitude,
          closeTo(latEsperada, 0.0001),
        );
        expect(map.containsKey('fechaPosicion'), isTrue);
        expect(map['fechaPosicion'], equals(ahora));
      });

      test(
        'Edge Case: Perfil sin posición registrada (campos opcionales nulos)',
        () {
          final perfilSinUbicacion = Perfil(
            uid: 'user-sin-geo',
            name: 'Usuario Sin Geo',
          );

          expect(perfilSinUbicacion.posicion, isNull);
          expect(perfilSinUbicacion.fechaPosicion, isNull);

          final map = perfilSinUbicacion.toFirestore();
          expect(map.containsKey('posicion'), isFalse);
          expect(map.containsKey('fechaPosicion'), isFalse);
        },
      );
    },
  );

  group('Geocodificación de Mesas MTG (Nominatim)', () {
    setUpAll(() {
      HttpOverrides.global = null;
    });

    test(
      'buscarDirecciones y obtenerDireccionDesdeCoordenadas parsean Nominatim correctamente',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((HttpRequest req) async {
          if (req.uri.path == '/search') {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<Map<String, dynamic>>[
                  <String, dynamic>{
                    'lat': '40.4255',
                    'lon': '-3.7021',
                    'display_name': 'Calle de la Palma, 12, Madrid, España',
                  },
                ]),
              );
          } else if (req.uri.path == '/reverse') {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, dynamic>{
                  'display_name': 'Puerta del Sol, Madrid, España',
                }),
              );
          } else {
            req.response.statusCode = HttpStatus.notFound;
          }
          await req.response.close();
        });

        final admin = LocationAdmin();
        final baseUrl = 'http://127.0.0.1:${server.port}';

        final resultados = await admin.buscarDirecciones(
          'Calle de la Palma Madrid',
          baseUrl: baseUrl,
        );
        expect(resultados, hasLength(1));
        expect(resultados.first.direccionLegible, contains('Palma'));
        expect(resultados.first.posicion.latitude, closeTo(40.4255, 0.0001));
        expect(resultados.first.posicion.longitude, closeTo(-3.7021, 0.0001));

        final reversa = await admin.obtenerDireccionDesdeCoordenadas(
          const GeoPoint(40.4168, -3.7038),
          baseUrl: baseUrl,
        );
        expect(reversa, 'Puerta del Sol, Madrid, España');
      },
    );
  });
}
