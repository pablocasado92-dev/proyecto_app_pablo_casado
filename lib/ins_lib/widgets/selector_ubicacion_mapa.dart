// =====================================================================
// selector_ubicacion_mapa.dart — SELECTOR INTERACTIVO DE UBICACIÓN DE MESA
// ---------------------------------------------------------------------
// Permite al organizador elegir la ubicación exacta de una Mesa o Torneo
// MTG de forma totalmente independiente de la dirección de su perfil:
//   - Tocando directamente en el mapa (OpenStreetMap + geocodificación inversa).
//   - Buscando una dirección postal/tienda vía Nominatim (sin clave API).
// =====================================================================
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/data_holder.dart';
import '../theme/app_theme.dart';

class SelectorUbicacionMapa extends StatefulWidget {
  final GeoPoint? posicionInicial;
  final String? direccionInicial;

  const SelectorUbicacionMapa({
    super.key,
    this.posicionInicial,
    this.direccionInicial,
  });

  @override
  State<SelectorUbicacionMapa> createState() => _SelectorUbicacionMapaState();
}

class _SelectorUbicacionMapaState extends State<SelectorUbicacionMapa> {
  final MapController _mapController = MapController();
  final TextEditingController _busquedaCtrl = TextEditingController();

  late LatLng _puntoSeleccionado;
  String _direccionActual = '';
  bool _inicializado = false;
  bool _buscando = false;
  bool _resolviendoReversa = false;
  String? _mensajeBusqueda;
  List<UbicacionGeocodificada> _sugerencias = <UbicacionGeocodificada>[];

  static const LatLng _centroDefecto = LatLng(40.4168, -3.7038); // Madrid

  @override
  void initState() {
    super.initState();
    final inicial =
        widget.posicionInicial ?? DataHolder.instance.perfilUsuario.posicion;
    _puntoSeleccionado = inicial != null
        ? LatLng(inicial.latitude, inicial.longitude)
        : _centroDefecto;
    _direccionActual = widget.direccionInicial?.trim() ?? '';
    _busquedaCtrl.text = _direccionActual;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inicializado) return;
    _inicializado = true;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map<String, dynamic>) {
      final posArg = args['posicionInicial'] as GeoPoint?;
      final dirArg = args['direccionInicial'] as String?;
      if (posArg != null) {
        _puntoSeleccionado = LatLng(posArg.latitude, posArg.longitude);
      }
      if (dirArg != null && dirArg.trim().isNotEmpty) {
        _direccionActual = dirArg.trim();
        _busquedaCtrl.text = _direccionActual;
      }
    }
  }

  @override
  void dispose() {
    _busquedaCtrl.dispose();
    super.dispose();
  }

  Future<void> _buscarDireccion() async {
    final texto = _busquedaCtrl.text.trim();
    if (texto.length < 3) {
      setState(() {
        _mensajeBusqueda = 'Escribe al menos 3 caracteres para buscar.';
        _sugerencias = <UbicacionGeocodificada>[];
      });
      return;
    }

    setState(() {
      _buscando = true;
      _mensajeBusqueda = null;
      _sugerencias = <UbicacionGeocodificada>[];
    });

    final resultados = await DataHolder.instance.locationAdmin
        .buscarDirecciones(texto);

    if (!mounted) return;
    setState(() {
      _buscando = false;
      _sugerencias = resultados;
      if (resultados.isEmpty) {
        _mensajeBusqueda =
            'No se encontraron coincidencias. Prueba añadiendo ciudad o calle.';
      } else if (resultados.length == 1) {
        _seleccionarSugerencia(resultados.first);
      }
    });
  }

  void _seleccionarSugerencia(UbicacionGeocodificada item) {
    final nuevo = LatLng(item.posicion.latitude, item.posicion.longitude);
    setState(() {
      _puntoSeleccionado = nuevo;
      _direccionActual = item.direccionLegible;
      _busquedaCtrl.text = item.direccionLegible;
      _sugerencias = <UbicacionGeocodificada>[];
      _mensajeBusqueda = null;
    });
    _mapController.move(nuevo, 15.5);
  }

  Future<void> _alTocarMapa(TapPosition tapPosition, LatLng punto) async {
    setState(() {
      _puntoSeleccionado = punto;
      _resolviendoReversa = true;
      _sugerencias = <UbicacionGeocodificada>[];
      _mensajeBusqueda = null;
    });

    final direccion = await DataHolder.instance.locationAdmin
        .obtenerDireccionDesdeCoordenadas(
          GeoPoint(punto.latitude, punto.longitude),
        );

    if (!mounted) return;
    setState(() {
      _resolviendoReversa = false;
      if (direccion != null && direccion.isNotEmpty) {
        _direccionActual = direccion;
        _busquedaCtrl.text = direccion;
      }
    });
  }

  void _confirmar() {
    final geo = GeoPoint(
      _puntoSeleccionado.latitude,
      _puntoSeleccionado.longitude,
    );
    final dirFinal = _direccionActual.isNotEmpty
        ? _direccionActual
        : '${geo.latitude.toStringAsFixed(5)}, ${geo.longitude.toStringAsFixed(5)}';
    Navigator.pop(
      context,
      UbicacionGeocodificada(direccionLegible: dirFinal, posicion: geo),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ubicación de la Mesa MTG'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Buscador de dirección postal/tienda (OpenStreetMap Nominatim)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _busquedaCtrl,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _buscarDireccion(),
                      decoration: InputDecoration(
                        hintText: 'Buscar calle, tienda o ciudad...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadios.campo),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _buscando ? null : _buscarDireccion,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColores.oscuro,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                    child: _buscando
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Buscar'),
                  ),
                ],
              ),
            ),

            if (_mensajeBusqueda != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                child: Text(
                  _mensajeBusqueda!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColores.error,
                  ),
                ),
              ),

            if (_sugerencias.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 170),
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColores.tarjeta,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColores.divisor),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _sugerencias.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: AppColores.divisor),
                  itemBuilder: (_, idx) {
                    final s = _sugerencias[idx];
                    return ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.place_outlined,
                        color: AppColores.principal,
                        size: 20,
                      ),
                      title: Text(
                        s.direccionLegible,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                      onTap: () => _seleccionarSugerencia(s),
                    );
                  },
                ),
              ),

            // Mapa interactivo OpenStreetMap
            Expanded(
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _puntoSeleccionado,
                      initialZoom: 14.0,
                      onTap: _alTocarMapa,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName:
                            'com.example.proyecto_app_pablo_casado',
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _puntoSeleccionado,
                            width: 48,
                            height: 48,
                            child: const Icon(
                              Icons.location_on_rounded,
                              color: AppColores.principal,
                              size: 44,
                            ),
                          ),
                        ],
                      ),
                      const RichAttributionWidget(
                        attributions: [
                          TextSourceAttribution('© OpenStreetMap contributors'),
                        ],
                      ),
                    ],
                  ),
                  Positioned(
                    top: 10,
                    left: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColores.tarjeta.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColores.divisor),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.touch_app_rounded,
                            size: 16,
                            color: AppColores.principal,
                          ),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Toca en cualquier punto del mapa para situar la mesa.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColores.texto,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Resumen y botón confirmar
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: AppColores.tarjeta,
                border: Border(top: BorderSide(color: AppColores.divisor)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.pin_drop_rounded,
                        size: 18,
                        color: AppColores.principal,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _resolviendoReversa
                              ? 'Resolviendo dirección...'
                              : (_direccionActual.isNotEmpty
                                    ? _direccionActual
                                    : 'Coordenadas: ${_puntoSeleccionado.latitude.toStringAsFixed(5)}, ${_puntoSeleccionado.longitude.toStringAsFixed(5)}'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColores.texto,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: _confirmar,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColores.oscuro,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Confirmar ubicación de la mesa'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
