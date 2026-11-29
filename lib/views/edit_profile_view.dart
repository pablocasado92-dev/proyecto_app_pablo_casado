import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../data/data_holder.dart';
import '../ins_lib/bot_bars/ins_bot_bar_style1.dart';
import '../ins_lib/theme/app_theme.dart';

/// ============================================================================
/// DIRECTORIO DE ENCUENTROS Y MESAS DE JUEGO MTG (EditProfileView)
/// ============================================================================
/// Cumple con la rúbrica de Consultas Firestore (0486 AD RA4.e / RA4.g):
/// 1. Filtro "Commander Abiertas": doble condición where con índice compuesto (estado, formato).
/// 2. Filtro "Próximas (Top 5)": orderBy('fechaHora') con limit(5).
/// 3. Filtro "Esta Semana": rango de fechas sobre Timestamp (>= hoy && <= hoy + 7 días).
/// 4. Filtro "Catálogo Paginado": paginación de lotes con startAfterDocument.
/// 5. Filtro "Cerca de mí": cálculo geodésico Haversine en Isolate secundario
///    con streaming bidireccional en tiempo real (Isolate.spawn, SendPort/ReceivePort).
///
/// Permite unirse o desapuntarse de mesas, chatear con el organizador y crear nuevas mesas.
class EditProfileView extends StatefulWidget {
  const EditProfileView({super.key});

  @override
  State<EditProfileView> createState() => _EditProfileViewState();
}

class _EditProfileViewState extends State<EditProfileView> {
  // ============================================================================
  // ESTADO DE FILTROS:
  // 0: Próximas (Top 5) -> orderBy + limit(5)
  // 1: Commander Abiertas -> where doble condición + índice compuesto
  // 2: Esta Semana -> Rango Timestamp
  // 3: Cerca de mí -> Isolate secundario con SendPort/ReceivePort en vivo
  // 4: Catálogo Paginado -> startAfterDocument en lotes
  // ============================================================================
  int _filtroActivo = 0;

  bool _cargando = true;
  String? _errorMensaje;

  // Listas de datos según el filtro activo
  List<Partida> _partidas = [];
  List<PartidaDistanciaDTO> _partidasCercanas = [];

  // Paginación
  DocumentSnapshot? _ultimoDocPaginacion;
  bool _hayMasPaginadas = false;
  bool _cargandoMasPaginadas = false;

  // Estado del Isolate de ordenación por distancia
  bool _calculandoIsolate = false;
  double _progresoIsolate = 0.0;
  String _estadoIsolate = '';

  @override
  void initState() {
    super.initState();
    DataHolder.instance.iBotBarIndex = 1;
    _aplicarFiltro(0);
  }

  // ============================================================================
  // EJECUCIÓN DE CONSULTAS FIRESTORE Y PROCESAMIENTO ISOLATE
  // ============================================================================

  Future<void> _aplicarFiltro(int indiceFiltro) async {
    if (!mounted) return;

    setState(() {
      _filtroActivo = indiceFiltro;
      _cargando = true;
      _errorMensaje = null;
    });

    try {
      switch (indiceFiltro) {
        case 0:
          // CONSULTA 2 FIRESTORE: orderBy("fechaHora") + limit(5)
          final resultado = await DataHolder.instance.queriesAdmin
              .consultarProximasPartidas(limite: 5);
          if (!mounted) return;
          setState(() {
            _partidas = resultado;
            _cargando = false;
          });
          break;

        case 1:
          // CONSULTA 1 FIRESTORE: doble where (estado == 'abierta' && formato == 'Commander') con índice compuesto
          final resultado = await DataHolder.instance.queriesAdmin
              .consultarPartidasPorEstadoYFormato(
                estado: 'abierta',
                formato: 'Commander',
              );
          if (!mounted) return;
          setState(() {
            _partidas = resultado;
            _cargando = false;
          });
          break;

        case 2:
          // CONSULTA 3 FIRESTORE: Rango sobre Timestamp (próximos 7 días)
          final ahora = DateTime.now();
          final finSemana = ahora.add(const Duration(days: 7));
          final resultado = await DataHolder.instance.queriesAdmin
              .consultarPartidasPorRangoFechas(inicio: ahora, fin: finSemana);
          if (!mounted) return;
          setState(() {
            _partidas = resultado;
            _cargando = false;
          });
          break;

        case 3:
          // CONSULTA GEOGRÁFICA + ISOLATE SECUNDARIO CON STREAMING BIDIRECCIONAL (PSP RA2.c / RA2.e)
          await _ejecutarOrdenacionPartidasCercanas();
          break;

        case 4:
          // CONSULTA 4 FIRESTORE: Paginación determinista con startAfterDocument
          _ultimoDocPaginacion = null;
          final pag = await DataHolder.instance.queriesAdmin
              .consultarPartidasPaginadas(limite: 4, ultimoDocumento: null);
          if (!mounted) return;
          setState(() {
            _partidas = pag.partidas;
            _ultimoDocPaginacion = pag.ultimoDocumento;
            _hayMasPaginadas = pag.hayMas;
            _cargando = false;
          });
          break;
      }
    } catch (e) {
      debugPrint("Error aplicando filtro $indiceFiltro: $e");
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _errorMensaje = 'No se pudieron cargar los datos: $e';
      });
    }
  }

  /// Carga la siguiente página de partidas paginadas con startAfterDocument
  Future<void> _cargarMasPartidasPaginadas() async {
    if (_cargandoMasPaginadas || !_hayMasPaginadas) return;

    setState(() {
      _cargandoMasPaginadas = true;
    });

    try {
      final pag = await DataHolder.instance.queriesAdmin
          .consultarPartidasPaginadas(
            limite: 4,
            ultimoDocumento: _ultimoDocPaginacion,
          );

      if (!mounted) return;
      setState(() {
        _partidas.addAll(pag.partidas);
        _ultimoDocPaginacion = pag.ultimoDocumento;
        _hayMasPaginadas = pag.hayMas;
        _cargandoMasPaginadas = false;
      });
    } catch (e) {
      debugPrint("Error cargando más partidas: $e");
      if (!mounted) return;
      setState(() {
        _cargandoMasPaginadas = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al paginar partidas: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  /// Descarga todas las mesas y ordena por distancia en un Isolate secundario (Isolate.spawn)
  /// recibiendo progreso continuo por ReceivePort y actualizando LinearProgressIndicator.
  Future<void> _ejecutarOrdenacionPartidasCercanas() async {
    final miPos = DataHolder.instance.perfilUsuario.posicion;

    if (miPos == null) {
      if (!mounted) return;
      setState(() {
        _partidasCercanas = [];
        _cargando = false;
      });
      return;
    }

    setState(() {
      _calculandoIsolate = true;
      _progresoIsolate = 0.05;
      _estadoIsolate = 'Consultando mesas en Firestore...';
    });

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection("Partidas")
          .withConverter<Partida>(
            fromFirestore: Partida.fromFirestore,
            toFirestore: (Partida p, _) => p.toFirestore(),
          )
          .get();

      final todas = snapshot.docs.map((d) => d.data()).toList();

      if (todas.isEmpty) {
        if (!mounted) return;
        setState(() {
          _partidasCercanas = [];
          _calculandoIsolate = false;
          _cargando = false;
          _estadoIsolate = '';
        });
        return;
      }

      // Iniciar el cálculo en Isolate secundario con streaming de progreso bidireccional
      final ordenadas = await DataHolder.instance.locationAdmin
          .ordenarPartidasPorCercaniaEnIsolate(
            partidas: todas,
            origenLat: miPos.latitude,
            origenLng: miPos.longitude,
            onProgreso: (porcentaje, mensaje) {
              if (mounted) {
                setState(() {
                  _progresoIsolate = porcentaje;
                  _estadoIsolate = mensaje;
                });
              }
            },
          );

      if (!mounted) return;
      setState(() {
        _partidasCercanas = ordenadas;
        _calculandoIsolate = false;
        _cargando = false;
        _estadoIsolate = '';
      });
    } catch (e) {
      debugPrint("Error en isolate de partidas cercanas: $e");
      if (!mounted) return;
      setState(() {
        _calculandoIsolate = false;
        _cargando = false;
        _errorMensaje = 'Error al calcular distancias en Isolate: $e';
      });
    }
  }

  // ============================================================================
  // ACCIONES SOBRE MESAS DE JUEGO (UNIRSE, ABANDONAR, ELIMINAR, CREAR)
  // ============================================================================

  Future<void> _unirseAPartida(Partida partida) async {
    final miUid =
        FirebaseAuth.instance.currentUser?.uid ??
        DataHolder.instance.perfilUsuario.uid;
    if (miUid.isEmpty) return;

    try {
      final exito = await DataHolder.instance.queriesAdmin.unirseAPartida(
        partidaId: partida.id,
        userUid: miUid,
      );

      if (!mounted) return;
      if (exito) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('¡Te has unido a la mesa "${partida.titulo}"!'),
            backgroundColor: Colors.green,
          ),
        );
        _aplicarFiltro(_filtroActivo);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No fue posible unirte (mesa completa o inexistente).',
            ),
            backgroundColor: Colors.amber,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al unirse: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _abandonarPartida(Partida partida) async {
    final miUid =
        FirebaseAuth.instance.currentUser?.uid ??
        DataHolder.instance.perfilUsuario.uid;
    if (miUid.isEmpty) return;

    try {
      await DataHolder.instance.queriesAdmin.abandonarPartida(
        partidaId: partida.id,
        userUid: miUid,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Has salido de la mesa "${partida.titulo}".'),
          backgroundColor: Colors.blueGrey,
        ),
      );
      _aplicarFiltro(_filtroActivo);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al abandonar mesa: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _confirmarEliminarPartida(Partida partida) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar Mesa'),
        content: Text(
          '¿Estás seguro de que deseas cancelar y eliminar la mesa "${partida.titulo}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      await DataHolder.instance.queriesAdmin.eliminarPartida(partida.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mesa eliminada con éxito.'),
          backgroundColor: Colors.green,
        ),
      );
      _aplicarFiltro(_filtroActivo);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al eliminar mesa: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  /// Despliega el modal interactivo para convocar una nueva mesa de juego MTG
  void _mostrarModalCrearPartida() {
    final formKey = GlobalKey<FormState>();
    final tituloCtrl = TextEditingController();
    final ubicacionCtrl = TextEditingController();
    final direccionMesaCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    String formato = 'Commander';
    int maxJugadores = 4;
    DateTime fechaSeleccionada = DateTime.now().add(
      const Duration(days: 1, hours: 2),
    );
    bool esTorneo = false;
    bool guardando = false;
    bool buscandoDireccion = false;
    String? errorUbicacion;
    List<UbicacionGeocodificada> sugerenciasDir = <UbicacionGeocodificada>[];

    final miPerfil = DataHolder.instance.perfilUsuario;
    // La ubicación de la mesa es independiente de la dirección del perfil:
    // debe fijarse explícitamente por dirección, mapa o botón "Usar mi ubicación".
    GeoPoint? posicionMesa;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColores.tarjeta,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadios.cabecera),
        ),
      ),
      builder: (modalCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: AppEspacios.md,
                right: AppEspacios.md,
                top: AppEspacios.md,
                bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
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
                      const Row(
                        children: [
                          Icon(
                            Icons.add_location_alt_rounded,
                            color: AppColores.principal,
                            size: 26,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Convocar Mesa MTG',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColores.texto,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Título
                      TextFormField(
                        controller: tituloCtrl,
                        decoration: InputDecoration(
                          labelText: 'Título del encuentro',
                          hintText:
                              'Ej. Commander Casual 6-7, Draft Bloomburrow',
                          prefixIcon: const Icon(Icons.title_rounded),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadios.campo,
                            ),
                          ),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Ingresa un título'
                            : null,
                      ),
                      const SizedBox(height: 12),

                      // Formato y Tipo
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              isExpanded: true,
                              dropdownColor: AppColores.tarjeta,
                              initialValue: formato,
                              decoration: InputDecoration(
                                labelText: 'Formato',
                                prefixIcon: const Icon(Icons.style_outlined),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppRadios.campo,
                                  ),
                                ),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'Commander',
                                  child: Text('Commander (EDH)'),
                                ),
                                DropdownMenuItem(
                                  value: 'Modern',
                                  child: Text('Modern'),
                                ),
                                DropdownMenuItem(
                                  value: 'Standard',
                                  child: Text('Standard'),
                                ),
                                DropdownMenuItem(
                                  value: 'Pioneer',
                                  child: Text('Pioneer'),
                                ),
                                DropdownMenuItem(
                                  value: 'Pauper',
                                  child: Text('Pauper'),
                                ),
                                DropdownMenuItem(
                                  value: 'Draft/Limited',
                                  child: Text('Draft / Limited'),
                                ),
                                DropdownMenuItem(
                                  value: 'Premodern',
                                  child: Text('Premodern'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setModalState(() {
                                    formato = val;
                                    if (formato == 'Commander') {
                                      maxJugadores = 4;
                                    } else if (formato == 'Draft/Limited') {
                                      maxJugadores = 8;
                                    }
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              isExpanded: true,
                              dropdownColor: AppColores.tarjeta,
                              initialValue: maxJugadores,
                              decoration: InputDecoration(
                                labelText: 'Plazas',
                                prefixIcon: const Icon(Icons.group_outlined),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppRadios.campo,
                                  ),
                                ),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 2,
                                  child: Text('2 Jugadores (1v1)'),
                                ),
                                DropdownMenuItem(
                                  value: 4,
                                  child: Text('4 Jugadores (Pod)'),
                                ),
                                DropdownMenuItem(
                                  value: 6,
                                  child: Text('6 Jugadores'),
                                ),
                                DropdownMenuItem(
                                  value: 8,
                                  child: Text('8 Jugadores (Draft)'),
                                ),
                                DropdownMenuItem(
                                  value: 16,
                                  child: Text('16 Plazas (Torneo)'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setModalState(() => maxJugadores = val);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Nombre del lugar / tienda
                      TextFormField(
                        controller: ubicacionCtrl,
                        decoration: InputDecoration(
                          labelText: 'Nombre de la tienda, ludoteca o lugar',
                          hintText: 'Ej. Padis Comics, Parque Europa...',
                          prefixIcon: const Icon(Icons.storefront_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadios.campo,
                            ),
                          ),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Ingresa el nombre del lugar'
                            : null,
                      ),
                      const SizedBox(height: 12),

                      // Ubicación de la mesa en el mapa (independiente del perfil)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColores.suave,
                          borderRadius: BorderRadius.circular(AppRadios.campo),
                          border: Border.all(
                            color: errorUbicacion != null
                                ? AppColores.error
                                : (posicionMesa != null
                                      ? MtgColores.verde
                                      : AppColores.divisor),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.map_outlined,
                                  size: 18,
                                  color: AppColores.principal,
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Ubicación de la mesa (para el mapa)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: AppColores.texto,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Independiente de tu dirección de perfil. Busca una dirección o márcala en el mapa.',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColores.textoSecundario,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: direccionMesaCtrl,
                                    textInputAction: TextInputAction.search,
                                    decoration: InputDecoration(
                                      labelText: 'Dirección de la mesa',
                                      hintText: 'Calle, número, ciudad...',
                                      isDense: true,
                                      filled: true,
                                      fillColor: AppColores.tarjeta,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                FilledButton(
                                  onPressed: buscandoDireccion
                                      ? null
                                      : () async {
                                          final q = direccionMesaCtrl.text
                                              .trim();
                                          if (q.length < 3) {
                                            setModalState(() {
                                              errorUbicacion =
                                                  'Escribe al menos 3 caracteres para buscar la dirección.';
                                            });
                                            return;
                                          }
                                          setModalState(() {
                                            buscandoDireccion = true;
                                            errorUbicacion = null;
                                            sugerenciasDir =
                                                <UbicacionGeocodificada>[];
                                          });
                                          final res = await DataHolder
                                              .instance
                                              .locationAdmin
                                              .buscarDirecciones(q);
                                          if (!modalCtx.mounted) return;
                                          setModalState(() {
                                            buscandoDireccion = false;
                                            if (res.isEmpty) {
                                              errorUbicacion =
                                                  'Dirección no encontrada. Prueba con ciudad o elige en el mapa.';
                                            } else if (res.length == 1) {
                                              posicionMesa = res.first.posicion;
                                              direccionMesaCtrl.text =
                                                  res.first.direccionLegible;
                                              sugerenciasDir =
                                                  <UbicacionGeocodificada>[];
                                            } else {
                                              sugerenciasDir = res;
                                            }
                                          });
                                        },
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColores.oscuro,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 12,
                                    ),
                                  ),
                                  child: buscandoDireccion
                                      ? const SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Text('Buscar'),
                                ),
                              ],
                            ),
                            if (sugerenciasDir.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                constraints: const BoxConstraints(
                                  maxHeight: 140,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColores.tarjeta,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: AppColores.divisor),
                                ),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: sugerenciasDir.length,
                                  separatorBuilder: (_, _) => const Divider(
                                    height: 1,
                                    color: AppColores.divisor,
                                  ),
                                  itemBuilder: (_, idx) {
                                    final item = sugerenciasDir[idx];
                                    return ListTile(
                                      dense: true,
                                      visualDensity: VisualDensity.compact,
                                      leading: const Icon(
                                        Icons.place_outlined,
                                        size: 18,
                                        color: AppColores.principal,
                                      ),
                                      title: Text(
                                        item.direccionLegible,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      onTap: () {
                                        setModalState(() {
                                          posicionMesa = item.posicion;
                                          direccionMesaCtrl.text =
                                              item.direccionLegible;
                                          sugerenciasDir =
                                              <UbicacionGeocodificada>[];
                                          errorUbicacion = null;
                                        });
                                      },
                                    );
                                  },
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    final resultado =
                                        await Navigator.pushNamed(
                                          modalCtx,
                                          '/seleccionar_ubicacion',
                                          arguments: <String, dynamic>{
                                            'posicionInicial': posicionMesa,
                                            'direccionInicial':
                                                direccionMesaCtrl.text,
                                          },
                                        );
                                    final elegida =
                                        resultado is UbicacionGeocodificada
                                        ? resultado
                                        : null;
                                    if (elegida != null && modalCtx.mounted) {
                                      setModalState(() {
                                        posicionMesa = elegida.posicion;
                                        direccionMesaCtrl.text =
                                            elegida.direccionLegible;
                                        sugerenciasDir =
                                            <UbicacionGeocodificada>[];
                                        errorUbicacion = null;
                                      });
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.add_location_alt_outlined,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Elegir en el mapa',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                                ActionChip(
                                  avatar: const Icon(
                                    Icons.my_location_rounded,
                                    size: 15,
                                  ),
                                  label: const Text(
                                    'Usar mi ubicación actual',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  onPressed: () async {
                                    final posPerfil = miPerfil.posicion;
                                    if (posPerfil != null) {
                                      setModalState(() {
                                        posicionMesa = posPerfil;
                                        errorUbicacion = null;
                                        sugerenciasDir =
                                            <UbicacionGeocodificada>[];
                                      });
                                      final dir = await DataHolder
                                          .instance
                                          .locationAdmin
                                          .obtenerDireccionDesdeCoordenadas(
                                            posPerfil,
                                          );
                                      if (dir != null && modalCtx.mounted) {
                                        setModalState(() {
                                          direccionMesaCtrl.text = dir;
                                        });
                                      }
                                    } else {
                                      final resGps = await DataHolder
                                          .instance
                                          .locationAdmin
                                          .obtenerPosicionActual();
                                      if (!modalCtx.mounted) return;
                                      if (resGps.isSuccess &&
                                          resGps.geoPoint != null) {
                                        final p = resGps.geoPoint!;
                                        setModalState(() {
                                          posicionMesa = p;
                                          errorUbicacion = null;
                                        });
                                        final dir = await DataHolder
                                            .instance
                                            .locationAdmin
                                            .obtenerDireccionDesdeCoordenadas(
                                              p,
                                            );
                                        if (dir != null && modalCtx.mounted) {
                                          setModalState(() {
                                            direccionMesaCtrl.text = dir;
                                          });
                                        }
                                      } else {
                                        setModalState(() {
                                          errorUbicacion =
                                              resGps.mensaje ??
                                              'No se pudo obtener tu GPS. Usa el mapa o escribe una dirección.';
                                        });
                                      }
                                    }
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (posicionMesa != null)
                              Row(
                                children: [
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    size: 15,
                                    color: MtgColores.verde,
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      'Ubicación fijada (${posicionMesa!.latitude.toStringAsFixed(4)}, ${posicionMesa!.longitude.toStringAsFixed(4)})',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: MtgColores.verde,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else
                              Text(
                                errorUbicacion ??
                                    'Obligatorio: fija la ubicación en el mapa o busca una dirección.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: errorUbicacion != null
                                      ? AppColores.error
                                      : AppColores.textoSecundario,
                                  fontWeight: errorUbicacion != null
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Selector de Fecha y Hora
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColores.suave,
                          borderRadius: BorderRadius.circular(AppRadios.campo),
                          border: Border.all(color: AppColores.divisor),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.calendar_month_outlined,
                              color: AppColores.oscuro,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Fecha y hora de inicio',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColores.textoSecundario,
                                    ),
                                  ),
                                  Text(
                                    '${fechaSeleccionada.day.toString().padLeft(2, '0')}/${fechaSeleccionada.month.toString().padLeft(2, '0')} a las ${fechaSeleccionada.hour.toString().padLeft(2, '0')}:${fechaSeleccionada.minute.toString().padLeft(2, '0')}',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: AppColores.texto,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () async {
                                final d = await showDatePicker(
                                  context: modalCtx,
                                  initialDate: fechaSeleccionada,
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime.now().add(
                                    const Duration(days: 90),
                                  ),
                                );
                                if (d == null) return;
                                if (!modalCtx.mounted) return;
                                final t = await showTimePicker(
                                  context: modalCtx,
                                  initialTime: TimeOfDay.fromDateTime(
                                    fechaSeleccionada,
                                  ),
                                );
                                if (t == null) return;
                                setModalState(() {
                                  fechaSeleccionada = DateTime(
                                    d.year,
                                    d.month,
                                    d.day,
                                    t.hour,
                                    t.minute,
                                  );
                                });
                              },
                              child: const Text('Modificar'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Descripción / Requisitos
                      TextFormField(
                        controller: descCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText:
                              'Detalles (nivel, proxys permitidas, premios...)',
                          alignLabelWithHint: true,
                          prefixIcon: const Icon(Icons.notes_rounded),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadios.campo,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Es Torneo switch
                      SwitchListTile(
                        value: esTorneo,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Es Torneo oficial / con premios'),
                        onChanged: (val) {
                          setModalState(() => esTorneo = val);
                        },
                      ),
                      const SizedBox(height: 16),

                      // Botón Publicar Mesa
                      FilledButton.icon(
                        onPressed: guardando
                            ? null
                            : () async {
                                if (!formKey.currentState!.validate()) return;
                                if (posicionMesa == null) {
                                  setModalState(() {
                                    errorUbicacion =
                                        'Debes seleccionar la ubicación de la mesa en el mapa o buscar una dirección.';
                                  });
                                  return;
                                }
                                setModalState(() => guardando = true);

                                try {
                                  final miUid =
                                      FirebaseAuth.instance.currentUser?.uid ??
                                      miPerfil.uid;
                                  final miNombre =
                                      miPerfil.name ??
                                      (FirebaseAuth
                                              .instance
                                              .currentUser
                                              ?.displayName ??
                                          'Organizador');

                                  final nuevoId = FirebaseFirestore.instance
                                      .collection("Partidas")
                                      .doc()
                                      .id;

                                  final nueva = Partida(
                                    id: nuevoId,
                                    titulo: tituloCtrl.text.trim(),
                                    formato: formato,
                                    fechaHora: Timestamp.fromDate(
                                      fechaSeleccionada,
                                    ),
                                    creadorUID: miUid,
                                    creadorNombre: miNombre,
                                    ubicacionNombre: ubicacionCtrl.text.trim(),
                                    direccion:
                                        direccionMesaCtrl.text.trim().isNotEmpty
                                        ? direccionMesaCtrl.text.trim()
                                        : null,
                                    posicion: posicionMesa!,
                                    jugadoresUIDs: [
                                      miUid,
                                    ], // El creador se une automáticamente
                                    maxJugadores: maxJugadores,
                                    estado: 'abierta',
                                    descripcion: descCtrl.text.trim().isNotEmpty
                                        ? descCtrl.text.trim()
                                        : null,
                                    esTorneo: esTorneo,
                                  );

                                  await DataHolder.instance.queriesAdmin
                                      .guardarPartida(nueva);

                                  if (modalCtx.mounted) {
                                    Navigator.pop(modalCtx);
                                  }

                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        '¡Mesa MTG convocada y publicada!',
                                      ),
                                      backgroundColor: Colors.green,
                                    ),
                                  );
                                  _aplicarFiltro(_filtroActivo);
                                } catch (e) {
                                  setModalState(() => guardando = false);
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Error al crear mesa: $e'),
                                      backgroundColor: Colors.redAccent,
                                    ),
                                  );
                                }
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColores.oscuro,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadios.campo,
                            ),
                          ),
                        ),
                        icon: guardando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline_rounded),
                        label: Text(
                          guardando ? 'Publicando...' : 'Publicar Mesa MTG',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _sembrarMesasPrueba() async {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sembrando 20 mesas y torneos MTG en Firestore...'),
          duration: Duration(seconds: 2),
        ),
      );
      final count = await DataHolder.instance.queriesAdmin
          .sembrarPartidasPrueba();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('¡$count mesas MTG listas en Firestore!'),
          backgroundColor: Colors.green,
        ),
      );
      _aplicarFiltro(_filtroActivo);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al sembrar mesas: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  // ============================================================================
  // WIDGETS DE LA INTERFAZ
  // ============================================================================

  Widget _buildBarraFiltros() {
    final List<({int id, String titulo, IconData icono})> filtros = [
      (id: 0, titulo: 'Próximas (Top 5)', icono: Icons.schedule_rounded),
      (id: 1, titulo: 'Commander Abiertas', icono: Icons.groups_rounded),
      (id: 2, titulo: 'Esta Semana', icono: Icons.date_range_rounded),
      (id: 3, titulo: 'Cerca de mí', icono: Icons.near_me_rounded),
      (id: 4, titulo: 'Catálogo Paginado', icono: Icons.auto_stories_rounded),
    ];

    return Container(
      width: double.infinity,
      color: AppColores.tarjeta,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: filtros.map((f) {
            final bool seleccionado = _filtroActivo == f.id;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                selected: seleccionado,
                showCheckmark: false,
                avatar: Icon(
                  f.icono,
                  size: 15,
                  color: seleccionado ? Colors.white : AppColores.oscuro,
                ),
                label: Text(
                  f.titulo,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: seleccionado
                        ? FontWeight.bold
                        : FontWeight.w500,
                    color: seleccionado ? Colors.white : AppColores.texto,
                  ),
                ),
                backgroundColor: AppColores.suave,
                selectedColor: AppColores.oscuro,
                side: BorderSide(
                  color: seleccionado ? AppColores.oscuro : AppColores.divisor,
                  width: 1,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                onSelected: (_) => _aplicarFiltro(f.id),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  /// Tarjeta visual para una Mesa o Torneo MTG (Partida)
  Widget _buildCardPartida(Partida partida, {double? distanciaKm}) {
    final miUid =
        FirebaseAuth.instance.currentUser?.uid ??
        DataHolder.instance.perfilUsuario.uid;
    final bool yoSoyCreador = partida.creadorUID == miUid;
    final bool yoEstoyApuntado = partida.jugadoresUIDs.contains(miUid);

    final fechaDT = partida.fechaHora.toDate();
    final fechaStr =
        '${fechaDT.day.toString().padLeft(2, '0')}/${fechaDT.month.toString().padLeft(2, '0')} · ${fechaDT.hour.toString().padLeft(2, '0')}:${fechaDT.minute.toString().padLeft(2, '0')}';

    return Card(
      elevation: 2,
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: yoEstoyApuntado ? AppColores.principal : AppColores.divisor,
          width: yoEstoyApuntado ? 1.5 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera: Formato, Distancia, y Estado de Plazas
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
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
                const SizedBox(width: 8),
                if (partida.esTorneo)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.purple.shade50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.purple.shade300),
                    ),
                    child: Text(
                      'TORNEO',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Colors.purple.shade800,
                      ),
                    ),
                  ),
                const Spacer(),
                if (distanciaKm != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColores.suave,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColores.principal.withValues(alpha: 0.5),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.near_me_rounded,
                          size: 11,
                          color: AppColores.principal,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          distanciaKm < 1.0
                              ? '${(distanciaKm * 1000).round()} m'
                              : '${distanciaKm.toStringAsFixed(1)} km',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColores.oscuro,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // Título de la mesa
            Text(
              partida.titulo,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColores.texto,
              ),
            ),
            const SizedBox(height: 6),

            // Lugar / Tienda
            Row(
              children: [
                const Icon(
                  Icons.storefront_outlined,
                  size: 16,
                  color: AppColores.oscuro,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    partida.ubicacionNombre,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColores.texto,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (partida.direccion != null &&
                partida.direccion!.trim().isNotEmpty) ...[
              const SizedBox(height: 2),
              Row(
                children: [
                  const Icon(
                    Icons.place_outlined,
                    size: 14,
                    color: AppColores.textoSecundario,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      partida.direccion!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColores.textoSecundario,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 4),

            // Fecha y hora
            Row(
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 16,
                  color: AppColores.oscuro,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    fechaStr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColores.textoSecundario,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Plazas
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: partida.estaLlena
                        ? Colors.red.shade50
                        : Colors.green.shade50,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: partida.estaLlena
                          ? Colors.red.shade300
                          : Colors.green.shade400,
                    ),
                  ),
                  child: Text(
                    '${partida.jugadoresUIDs.length}/${partida.maxJugadores} jugadores',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: partida.estaLlena
                          ? Colors.red.shade900
                          : Colors.green.shade900,
                    ),
                  ),
                ),
              ],
            ),

            if (partida.descripcion != null &&
                partida.descripcion!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                partida.descripcion!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColores.textoSecundario,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],

            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColores.divisor),
            const SizedBox(height: 10),

            // Fila de acciones: Unirme / Salir / Chatear / Borrar (Wrap para evitar overflow)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Botón principal: Unirme / Salir
                if (yoEstoyApuntado)
                  OutlinedButton.icon(
                    onPressed: () => _abandonarPartida(partida),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.orange.shade800,
                      side: BorderSide(color: Colors.orange.shade400),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.check_circle_rounded, size: 16),
                    label: const Text('Apuntado (Salir)'),
                  )
                else if (partida.estaLlena)
                  FilledButton.tonal(
                    onPressed: null,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    child: const Text('Mesa Llena'),
                  )
                else
                  FilledButton.icon(
                    onPressed: () => _unirseAPartida(partida),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColores.oscuro,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.group_add_rounded, size: 16),
                    label: const Text('Unirme'),
                  ),

                // Botón: Chat grupal de la Mesa
                OutlinedButton.icon(
                  onPressed: () {
                    DataHolder.instance.partidaChatSeleccionada = partida;
                    Navigator.pushNamed(
                      context,
                      '/chat_partida',
                      arguments: partida,
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColores.principal,
                    backgroundColor: AppColores.suave,
                    side: const BorderSide(color: AppColores.principal),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                  icon: const Icon(Icons.forum_rounded, size: 16),
                  label: const Text(
                    'Chat mesa',
                    style: TextStyle(fontSize: 12),
                  ),
                ),

                // Botón: Chat privado 1 a 1 con el Organizador
                IconButton.outlined(
                  onPressed: () {
                    if (yoSoyCreador) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Tú organizas esta mesa. Usa "Chat mesa" para hablar con el grupo.',
                          ),
                        ),
                      );
                      return;
                    }
                    final String destino = partida.creadorUID;
                    if (destino.isNotEmpty) {
                      DataHolder.instance.contactoChatSeleccionado = destino;
                      Navigator.pushNamed(context, '/chat', arguments: destino);
                    }
                  },
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  tooltip:
                      'Chat privado con organizador (${partida.creadorNombre})',
                  style: IconButton.styleFrom(
                    side: const BorderSide(color: AppColores.divisor),
                  ),
                ),

                // Si soy el creador, botón para eliminar
                if (yoSoyCreador)
                  IconButton(
                    onPressed: () => _confirmarEliminarPartida(partida),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.redAccent,
                    ),
                    tooltip: 'Cancelar y eliminar mesa',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    DataHolder.instance.iBotBarIndex = 1;
    final miPos = DataHolder.instance.perfilUsuario.posicion;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mesas MTG'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Actualizar',
            onPressed: () => _aplicarFiltro(_filtroActivo),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            tooltip: 'Más opciones',
            onSelected: (value) {
              if (value == 'sembrar_partidas') {
                _sembrarMesasPrueba();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'sembrar_partidas',
                child: Row(
                  children: [
                    Icon(
                      Icons.table_restaurant_rounded,
                      size: 18,
                      color: AppColores.oscuro,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Sembrar 20 mesas MTG',
                      style: TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _mostrarModalCrearPartida,
        backgroundColor: AppColores.oscuro,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Crear Mesa'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildBarraFiltros(),

            // Indicador de streaming en vivo del Isolate secundario (PSP RA2.c / RA2.e)
            if (_calculandoIsolate || _estadoIsolate.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                color: AppColores.suave,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColores.principal,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _estadoIsolate,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColores.oscuro,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${(_progresoIsolate * 100).round()}%',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColores.principal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: _progresoIsolate > 0 ? _progresoIsolate : null,
                      backgroundColor: Colors.white,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColores.principal,
                      ),
                    ),
                  ],
                ),
              ),

            // Contenedor principal de resultados
            Expanded(
              child: _cargando
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                            color: AppColores.principal,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Consultando mesas MTG en Firestore...',
                            style: TextStyle(
                              fontSize: 14,
                              color: AppColores.textoSecundario,
                            ),
                          ),
                        ],
                      ),
                    )
                  : _errorMensaje != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppEspacios.lg),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 48,
                              color: Colors.redAccent,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _errorMensaje!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColores.texto,
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () => _aplicarFiltro(_filtroActivo),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColores.oscuro,
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    )
                  // ========================================================
                  // FILTRO 3: CERCA DE MÍ (ORDENADO EN ISOLATE SECUNDARIO)
                  // ========================================================
                  : _filtroActivo == 3
                  ? miPos == null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(AppEspacios.lg),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.location_off_outlined,
                                    size: 56,
                                    color: AppColores.divisor,
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Ubicación requerida',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppColores.oscuro,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Para calcular la distancia exacta con las mesas de juego, captura tu GPS desde Editar perfil en el Panel Principal.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppColores.textoSecundario,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  FilledButton.icon(
                                    onPressed: () =>
                                        Navigator.pushNamed(context, '/home'),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColores.oscuro,
                                    ),
                                    icon: const Icon(Icons.home_rounded),
                                    label: const Text('Ir al Panel Principal'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : _partidasCercanas.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(AppEspacios.lg),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.radar_rounded,
                                    size: 56,
                                    color: AppColores.divisor,
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'No hay mesas registradas con GPS',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppColores.oscuro,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  OutlinedButton.icon(
                                    onPressed: _sembrarMesasPrueba,
                                    icon: const Icon(Icons.science_outlined),
                                    label: const Text(
                                      'Sembrar 20 mesas MTG de prueba',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 80, top: 8),
                            itemCount: _partidasCercanas.length,
                            itemBuilder: (context, index) {
                              final dto = _partidasCercanas[index];
                              return _buildCardPartida(
                                dto.partida,
                                distanciaKm: dto.distanciaKm,
                              );
                            },
                          )
                  // ========================================================
                  // FILTROS 0, 1, 2, 4: LISTA DE PARTIDAS FIRESTORE
                  // ========================================================
                  : _partidas.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppEspacios.lg),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.table_restaurant_outlined,
                              size: 56,
                              color: AppColores.divisor,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'No se encontraron mesas para este filtro',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColores.oscuro,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Pulsa "Crear Mesa" para inaugurar un encuentro o siembra mesas de prueba.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColores.textoSecundario,
                              ),
                            ),
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              onPressed: _sembrarMesasPrueba,
                              icon: const Icon(Icons.science_outlined),
                              label: const Text('Sembrar 20 mesas MTG'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 80, top: 8),
                      itemCount:
                          _partidas.length +
                          (_filtroActivo == 4 && _hayMasPaginadas ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _partidas.length) {
                          // Botón para cargar más lotes paginados con startAfterDocument
                          return Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Center(
                              child: _cargandoMasPaginadas
                                  ? const CircularProgressIndicator(
                                      color: AppColores.principal,
                                    )
                                  : FilledButton.tonalIcon(
                                      onPressed: _cargarMasPartidasPaginadas,
                                      icon: const Icon(
                                        Icons.expand_more_rounded,
                                      ),
                                      label: const Text(
                                        'Cargar más mesas (Paginación)',
                                      ),
                                    ),
                            ),
                          );
                        }
                        return _buildCardPartida(_partidas[index]);
                      },
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: InsBotBarStyle1(
        blBadge1: DataHolder.instance.blNotificacionesBadge,
        sBadge2: DataHolder.instance.sMessagesBadgeText,
        iBarIndex: DataHolder.instance.iBotBarIndex,
      ),
    );
  }
}
