import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/data_holder.dart';
import '../ins_lib/bot_bars/ins_bot_bar_style1.dart';
import '../ins_lib/theme/app_theme.dart';

/// ============================================================================
/// PANTALLA DE MAPA DE PARTIDAS MTG (MapaView)
/// ============================================================================
/// Integra `flutter_map` con teselas de OpenStreetMap mostrando exclusivamente
/// las mesas y torneos activos (`Partidas`), junto con su ordenación por
/// distancia en un `Isolate` secundario en la pestaña «Cerca de mí».
class MapaView extends StatefulWidget {
  const MapaView({super.key});

  @override
  State<MapaView> createState() => _MapaViewState();
}

class _MapaViewState extends State<MapaView> {
  final MapController _mapController = MapController();

  // 0: Vista de Mapa interactivo, 1: Lista de partidas «Cerca de mí»
  int _tabSeleccionada = 0;

  bool _cargandoPartidas = true;
  bool _calculandoIsolate = false;
  double _progresoIsolate = 0.0;
  String _estadoIsolate = '';

  List<Partida> _partidas = [];
  List<PartidaDistanciaDTO> _partidasCercanas = [];

  // Coordenadas por defecto (Madrid - Puerta del Sol) en caso de que el usuario no tenga GPS aún
  static const LatLng _coordMadrid = LatLng(40.4168, -3.7038);

  @override
  void initState() {
    super.initState();
    DataHolder.instance.iBotBarIndex = 2;
    _cargarPartidas();
  }

  Future<void> _cargarPartidas() async {
    setState(() {
      _cargandoPartidas = true;
    });

    try {
      final partidasActivas = await DataHolder.instance.queriesAdmin
          .consultarPartidasActivas();

      if (!mounted) return;

      setState(() {
        _partidas = partidasActivas;
        _cargandoPartidas = false;
      });

      await _ejecutarOrdenacionEnIsolate();
    } catch (e) {
      debugPrint("Error cargando partidas para el mapa: $e");
      if (!mounted) return;
      setState(() {
        _cargandoPartidas = false;
      });
    }
  }

  /// Ordena las partidas por distancia usando Haversine en un Isolate secundario
  Future<void> _ejecutarOrdenacionEnIsolate() async {
    final miPosicion = DataHolder.instance.perfilUsuario.posicion;
    if (miPosicion == null || _partidas.isEmpty) {
      if (mounted) {
        setState(() {
          _partidasCercanas = [];
        });
      }
      return;
    }

    setState(() {
      _calculandoIsolate = true;
      _progresoIsolate = 0.05;
      _estadoIsolate = 'Calculando distancias a las mesas en Isolate...';
    });

    try {
      final ordenadas = await DataHolder.instance.locationAdmin
          .ordenarPartidasPorCercaniaEnIsolate(
            partidas: _partidas,
            origenLat: miPosicion.latitude,
            origenLng: miPosicion.longitude,
            onProgreso: (porcentaje, estado) {
              if (mounted) {
                setState(() {
                  _progresoIsolate = porcentaje;
                  _estadoIsolate = estado;
                });
              }
            },
          );

      if (!mounted) return;
      setState(() {
        _partidasCercanas = ordenadas;
        _calculandoIsolate = false;
        _estadoIsolate = '';
      });
    } catch (e) {
      debugPrint("Error en Isolate de ordenación de partidas: $e");
      if (!mounted) return;
      setState(() {
        _calculandoIsolate = false;
        _estadoIsolate = '';
      });
    }
  }

  /// Obtiene el centro inicial del mapa (mi ubicación, primera partida o Madrid)
  LatLng _obtenerCentroMapa() {
    final pos = DataHolder.instance.perfilUsuario.posicion;
    if (pos != null) {
      return LatLng(pos.latitude, pos.longitude);
    }
    if (_partidas.isNotEmpty) {
      final p = _partidas.first.posicion;
      return LatLng(p.latitude, p.longitude);
    }
    return _coordMadrid;
  }

  @override
  Widget build(BuildContext context) {
    final miPos = DataHolder.instance.perfilUsuario.posicion;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mapa de Partidas MTG'),
        actions: [
          IconButton(
            icon: const Icon(Icons.my_location_rounded),
            tooltip: 'Centrar en mi ubicación',
            onPressed: () {
              if (miPos != null) {
                _mapController.move(
                  LatLng(miPos.latitude, miPos.longitude),
                  13.0,
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Aún no has registrado tu ubicación. Puedes capturarla desde Editar perfil en el Panel Principal.',
                    ),
                  ),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Actualizar partidas',
            onPressed: _cargarPartidas,
          ),
        ],
      ),
      bottomNavigationBar: InsBotBarStyle1(
        iBarIndex: 2,
        sBadge2: DataHolder.instance.sMessagesBadgeText,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16.0,
                vertical: 8.0,
              ),
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment<int>(
                    value: 0,
                    icon: Icon(Icons.map_rounded),
                    label: Text('Mapa de Mesas'),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    icon: Icon(Icons.near_me_rounded),
                    label: Text('Cerca de mí'),
                  ),
                ],
                selected: {_tabSeleccionada},
                onSelectionChanged: (Set<int> newSelection) {
                  setState(() {
                    _tabSeleccionada = newSelection.first;
                  });
                  if (_tabSeleccionada == 1 && _partidasCercanas.isEmpty) {
                    _ejecutarOrdenacionEnIsolate();
                  }
                },
              ),
            ),

            if (_calculandoIsolate || _estadoIsolate.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                color: AppColores.suave,
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _estadoIsolate,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColores.texto,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (_progresoIsolate > 0)
                      Text(
                        '${(_progresoIsolate * 100).round()}%',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppColores.principal,
                        ),
                      ),
                  ],
                ),
              ),

            Expanded(
              child: _cargandoPartidas
                  ? const Center(child: CircularProgressIndicator())
                  : (_tabSeleccionada == 0
                        ? _buildMapaView()
                        : _buildListaPartidasCercanasView()),
            ),
          ],
        ),
      ),
    );
  }

  /// Construye el marcador visual para una mesa o torneo MTG
  Widget _buildMarcadorPartida(Partida partida) {
    final bool esTorneo = partida.esTorneo;
    final colorBase = esTorneo ? Colors.deepPurple : Colors.amber.shade800;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 50,
          height: 50,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: colorBase,
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 6,
                offset: Offset(0, 3),
              ),
            ],
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: Center(
            child: Icon(
              esTorneo
                  ? Icons.emoji_events_rounded
                  : Icons.table_restaurant_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
        ),
        Positioned(
          bottom: -4,
          left: -4,
          right: -4,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: AppColores.oscuro,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white, width: 1),
              ),
              child: Text(
                partida.formato,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Muestra el modal con el detalle completo de una mesa de juego o torneo MTG
  void _mostrarDetallePartida(Partida partida) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColores.tarjeta,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadios.cabecera),
        ),
      ),
      builder: (ctx) {
        final fechaDT = partida.fechaHora.toDate();
        final horaStr =
            '${fechaDT.day.toString().padLeft(2, '0')}/${fechaDT.month.toString().padLeft(2, '0')} ${fechaDT.hour.toString().padLeft(2, '0')}:${fechaDT.minute.toString().padLeft(2, '0')}';

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppColores.divisor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColores.suave,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: partida.esTorneo
                              ? AppColores.principal
                              : AppColores.dorado,
                        ),
                      ),
                      child: Icon(
                        partida.esTorneo
                            ? Icons.emoji_events_rounded
                            : Icons.table_restaurant_rounded,
                        color: partida.esTorneo
                            ? AppColores.principal
                            : AppColores.dorado,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            partida.titulo,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: AppColores.texto,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColores.oscuro,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  partida.formato,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: partida.estaLlena
                                      ? AppColores.error.withValues(alpha: 0.2)
                                      : MtgColores.verde.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  partida.estaLlena
                                      ? 'Mesa Completa'
                                      : '${partida.plazasLibres} plazas libres',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: partida.estaLlena
                                        ? AppColores.error
                                        : MtgColores.verde,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.storefront_rounded,
                    color: AppColores.principal,
                  ),
                  title: Text(partida.ubicacionNombre),
                  subtitle: Text(
                    partida.direccion != null &&
                            partida.direccion!.trim().isNotEmpty
                        ? '${partida.direccion!}\nOrganiza: ${partida.creadorNombre}'
                        : 'Organiza: ${partida.creadorNombre}',
                  ),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.schedule_rounded,
                    color: AppColores.principal,
                  ),
                  title: Text('Fecha y hora: $horaStr'),
                  subtitle: Text(
                    partida.descripcion ?? 'Sin restricciones adicionales.',
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          DataHolder.instance.partidaChatSeleccionada = partida;
                          Navigator.pushNamed(
                            context,
                            '/chat_partida',
                            arguments: partida,
                          );
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColores.oscuro,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        icon: const Icon(Icons.forum_rounded, size: 17),
                        label: const Text(
                          'Chat mesa',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          final miUid = DataHolder.instance.perfilUsuario.uid;
                          if (partida.creadorUID == miUid) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Tú eres el organizador de esta mesa.',
                                ),
                              ),
                            );
                            return;
                          }
                          if (partida.creadorUID.isNotEmpty) {
                            DataHolder.instance.contactoChatSeleccionado =
                                partida.creadorUID;
                            Navigator.pushNamed(
                              context,
                              '/chat',
                              arguments: partida.creadorUID,
                            );
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColores.divisor),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        icon: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 16,
                        ),
                        label: const Text(
                          'Organizador',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          final miUid = DataHolder.instance.perfilUsuario.uid;
                          if (partida.jugadoresUIDs.contains(miUid)) {
                            await DataHolder.instance.queriesAdmin
                                .abandonarPartida(
                                  partidaId: partida.id,
                                  userUid: miUid,
                                );
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Has salido de la mesa.'),
                                ),
                              );
                              _cargarPartidas();
                            }
                          } else if (!partida.estaLlena) {
                            await DataHolder.instance.queriesAdmin
                                .unirseAPartida(
                                  partidaId: partida.id,
                                  userUid: miUid,
                                );
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('¡Te has unido a la mesa!'),
                                  backgroundColor: Colors.green,
                                ),
                              );
                              _cargarPartidas();
                            }
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColores.principal),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        icon: Icon(
                          partida.jugadoresUIDs.contains(
                                DataHolder.instance.perfilUsuario.uid,
                              )
                              ? Icons.exit_to_app_rounded
                              : Icons.group_add_rounded,
                          size: 17,
                        ),
                        label: Text(
                          partida.jugadoresUIDs.contains(
                                DataHolder.instance.perfilUsuario.uid,
                              )
                              ? 'Salir'
                              : (partida.estaLlena ? 'Llena' : 'Unirme'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Construye el mapa interactivo con OpenStreetMap mostrando únicamente las Partidas
  Widget _buildMapaView() {
    final miPos = DataHolder.instance.perfilUsuario.posicion;
    final List<Marker> markers = [];

    for (final partida in _partidas) {
      markers.add(
        Marker(
          point: LatLng(partida.posicion.latitude, partida.posicion.longitude),
          width: 56,
          height: 56,
          child: GestureDetector(
            onTap: () => _mostrarDetallePartida(partida),
            child: _buildMarcadorPartida(partida),
          ),
        ),
      );
    }

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _obtenerCentroMapa(),
            initialZoom: miPos != null ? 12.0 : 10.0,
            maxZoom: 18.0,
            minZoom: 3.0,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.proyecto_app_pablo_casado',
            ),
            MarkerLayer(markers: markers),
            const SimpleAttributionWidget(
              source: Text('© OpenStreetMap contributors'),
              alignment: Alignment.bottomRight,
            ),
          ],
        ),

        if (miPos == null)
          PositionEventNotice(
            onCapturar: () {
              Navigator.pushNamed(context, '/home');
            },
          ),
      ],
    );
  }

  /// Construye la lista de partidas ordenadas por cercanía calculada en el Isolate
  Widget _buildListaPartidasCercanasView() {
    final miPos = DataHolder.instance.perfilUsuario.posicion;

    if (miPos == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.location_off_rounded,
                size: 56,
                color: AppColores.textoSecundario,
              ),
              const SizedBox(height: 16),
              const Text(
                'Ubicación no configurada',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColores.texto,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Para ordenar las partidas según tu cercanía, captura tu ubicación GPS desde Editar perfil en el Panel Principal.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColores.textoSecundario),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.pushNamed(context, '/home'),
                icon: const Icon(Icons.home_rounded),
                label: const Text('Ir al Panel Principal'),
              ),
            ],
          ),
        ),
      );
    }

    if (_partidasCercanas.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.table_restaurant_outlined,
                size: 48,
                color: AppColores.textoSecundario,
              ),
              SizedBox(height: 12),
              Text(
                'No hay partidas abiertas registradas',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColores.texto,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Crea una mesa desde Mesas MTG para verla reflejada aquí en el mapa.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColores.textoSecundario,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: _partidasCercanas.length,
      separatorBuilder: (_, _) =>
          const Divider(height: 1, color: AppColores.divisor),
      itemBuilder: (context, index) {
        final item = _partidasCercanas[index];
        final partida = item.partida;

        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            vertical: 6,
            horizontal: 8,
          ),
          leading: CircleAvatar(
            radius: 24,
            backgroundColor: AppColores.suave,
            child: Icon(
              partida.esTorneo
                  ? Icons.emoji_events_rounded
                  : Icons.table_restaurant_rounded,
              color: partida.esTorneo
                  ? AppColores.principal
                  : AppColores.dorado,
            ),
          ),
          title: Text(
            partida.titulo,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColores.texto,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${partida.formato} · ${partida.ubicacionNombre}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: AppColores.textoSecundario,
            ),
          ),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColores.suave,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColores.divisor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.near_me_rounded,
                  size: 13,
                  color: AppColores.principal,
                ),
                const SizedBox(width: 4),
                Text(
                  item.distanciaFormateada,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColores.principal,
                  ),
                ),
              ],
            ),
          ),
          onTap: () {
            setState(() {
              _tabSeleccionada = 0;
            });
            _mapController.move(
              LatLng(partida.posicion.latitude, partida.posicion.longitude),
              14.0,
            );
          },
        );
      },
    );
  }
}

/// Widget auxiliar flotante para avisar al usuario de que capture su GPS
class PositionEventNotice extends StatelessWidget {
  final VoidCallback onCapturar;

  const PositionEventNotice({super.key, required this.onCapturar});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 12,
      left: 16,
      right: 16,
      child: Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(12),
        color: AppColores.tarjeta,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                color: AppColores.dorado,
                size: 24,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Aún no has registrado tu posición GPS en tu perfil.',
                  style: TextStyle(fontSize: 12, color: AppColores.texto),
                ),
              ),
              TextButton(
                onPressed: onCapturar,
                child: const Text('Configurar', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
