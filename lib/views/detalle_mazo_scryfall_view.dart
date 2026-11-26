// =====================================================================
// detalle_mazo_scryfall_view.dart — GALERÍA VISUAL DEL MAZO CON SCRYFALL
// ---------------------------------------------------------------------
// Recibe un Mazo por ruta nombrada ('/mazo_scryfall'), extrae su lista de
// cartas en formato texto y carga todas las cartas con sus imágenes reales
// mediante el pool concurrente limitado a K peticiones simultáneas (Bloque 2),
// mostrando el estado de cada petición y soportando reintento con backoff.
// =====================================================================
import 'package:flutter/material.dart';

import '../data/data_holder.dart';
import '../fb_objects/mazo.dart';
import '../ins_lib/theme/app_theme.dart';
import '../ins_lib/theme/wubrg_badge_bar.dart';

class DetalleMazoScryfallView extends StatefulWidget {
  final Mazo? mazoInicial;

  const DetalleMazoScryfallView({super.key, this.mazoInicial});

  @override
  State<DetalleMazoScryfallView> createState() =>
      _DetalleMazoScryfallViewState();
}

class _DetalleMazoScryfallViewState extends State<DetalleMazoScryfallView> {
  Mazo? _mazo;
  bool _inicializado = false;

  int _kSimultaneas = 4;
  bool _provocarFalloPrueba = false;
  bool _cargandoPool = false;
  int _tiempoTranscurridoMs = 0;
  int _reintentosTotales = 0;
  int _httpRealizadas = 0;
  int _evitadasDeduplicadas = 0;

  List<RegistroPeticionCarta> _registros = <RegistroPeticionCarta>[];
  TokenCancelacionScryfall? _tokenActivo;

  static const List<int> _valoresK = <int>[1, 4, 8, 16];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_inicializado) {
      _inicializado = true;
      final argMazo = ModalRoute.of(context)?.settings.arguments;
      _mazo = widget.mazoInicial ?? (argMazo is Mazo ? argMazo : null);
      if (_mazo != null) {
        _iniciarCargaMazo();
      }
    }
  }

  @override
  void dispose() {
    _tokenActivo?.cancelar();
    super.dispose();
  }

  Future<void> _iniciarCargaMazo({bool usarCache = true}) async {
    final mazo = _mazo;
    if (mazo == null) return;

    _tokenActivo?.cancelar();
    final token = TokenCancelacionScryfall();
    _tokenActivo = token;

    final entradas = ScryfallAdmin.extraerEntradasDeMazo(
      listaTexto: mazo.listaTexto,
      comandante: mazo.comandante,
    );

    setState(() {
      _cargandoPool = entradas.isNotEmpty;
      _tiempoTranscurridoMs = 0;
      _reintentosTotales = 0;
      _httpRealizadas = 0;
      _evitadasDeduplicadas = 0;
      _registros = List<RegistroPeticionCarta>.generate(
        entradas.length,
        (i) => RegistroPeticionCarta(indice: i, entrada: entradas[i]),
      );
    });

    if (entradas.isEmpty) return;

    final resultado = await DataHolder.instance.scryfallAdmin.cargarMazoConPool(
      entradas: entradas,
      kSimultaneas: _kSimultaneas,
      usarCache: usarCache,
      prioridad: PrioridadPeticionScryfall.usuario,
      provocarFalloPrueba: _provocarFalloPrueba,
      tokenCancelacion: token,
      onProgreso: (listaActualizada, ms) {
        if (!mounted || token.cancelado) return;
        setState(() {
          _registros = List<RegistroPeticionCarta>.from(listaActualizada);
          _tiempoTranscurridoMs = ms;
        });
      },
    );

    if (!mounted || token.cancelado) return;
    setState(() {
      _registros = resultado.registros;
      _tiempoTranscurridoMs = resultado.tiempoTotalMs.round();
      _reintentosTotales = resultado.reintentosRealizados;
      _httpRealizadas = resultado.peticionesHttpRealizadas;
      _evitadasDeduplicadas = resultado.peticionesEvitadas;
      _cargandoPool = false;
    });
  }

  double _calcularValorEstimadoEur() {
    double suma = 0.0;
    for (final reg in _registros) {
      final precioStr = reg.carta?.precioEur;
      if (precioStr != null) {
        final unitario = double.tryParse(precioStr) ?? 0.0;
        suma += unitario * reg.entrada.cantidad;
      }
    }
    return suma;
  }

  void _mostrarColaPrioridadModal() {
    final admin = DataHolder.instance.scryfallAdmin;
    final historial = admin.historialDespachos.reversed.toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColores.tarjeta,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          builder: (_, scrollCtrl) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.low_priority_rounded,
                        color: AppColores.principal,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Cola con Prioridad (Usuario vs Fondo)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColores.texto,
                          ),
                        ),
                      ),
                      Text(
                        '${historial.length} despachos',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColores.dorado,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'En espera — Usuario: ${admin.pendientesColaUsuario} · Fondo: ${admin.pendientesColaFondo} (anti-inanición cada ${admin.maxTurnosUsuarioSinFondo} turnos)',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColores.textoSecundario,
                    ),
                  ),
                  const Divider(height: 20),
                  Expanded(
                    child: historial.isEmpty
                        ? const Center(
                            child: Text(
                              'Aún no se han registrado despachos HTTP en la cola.',
                              style: TextStyle(
                                color: AppColores.textoSecundario,
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: scrollCtrl,
                            itemCount: historial.length,
                            itemBuilder: (_, idx) {
                              final item = historial[idx];
                              final esUsuario =
                                  item.prioridad ==
                                  PrioridadPeticionScryfall.usuario;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(
                                  item.formatearLinea(),
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    color: item.promovidaContraInanicion
                                        ? AppColores.dorado
                                        : (esUsuario
                                              ? AppColores.texto
                                              : AppColores.textoSecundario),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _mostrarDetalleAmpliado(RegistroPeticionCarta reg) {
    final carta = reg.carta;
    if (carta == null) return;
    final formatoMazo = _mazo?.formato ?? 'Commander';
    final esLegal = carta.esLegalEn(formatoMazo);
    final tieneBytes = reg.bytesImagen != null && reg.bytesImagen!.isNotEmpty;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColores.tarjeta,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.82,
          maxChildSize: 0.94,
          minChildSize: 0.5,
          builder: (_, scrollController) {
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(20),
              children: [
                if (tieneBytes)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.memory(
                      reg.bytesImagen!,
                      height: 380,
                      fit: BoxFit.contain,
                    ),
                  )
                else if (carta.imagenNormalUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(
                      carta.imagenNormalUrl!,
                      height: 380,
                      fit: BoxFit.contain,
                    ),
                  ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${reg.entrada.cantidad}x ${carta.nombre}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColores.texto,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: esLegal
                            ? MtgColores.verde.withValues(alpha: 0.2)
                            : AppColores.error.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: esLegal ? MtgColores.verde : AppColores.error,
                        ),
                      ),
                      child: Text(
                        esLegal ? 'Legal en $formatoMazo' : 'No legal en $formatoMazo',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: esLegal ? MtgColores.verde : AppColores.error,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${carta.lineaTipo} · ${carta.setNombre} (${carta.setCodigo})',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColores.textoSecundario,
                  ),
                ),
                if (carta.precioEur != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Precio unitario: ${carta.precioEur} € · Subtotal (${reg.entrada.cantidad}x): ${((double.tryParse(carta.precioEur!) ?? 0) * reg.entrada.cantidad).toStringAsFixed(2)} €',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColores.dorado,
                    ),
                  ),
                ],
                if (carta.textoOracle.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColores.suave,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColores.divisor),
                    ),
                    child: Text(
                      carta.textoOracle,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: AppColores.texto,
                      ),
                    ),
                  ),
                ],
                if (reg.historialEstados.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Historial de estados de la petición:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColores.textoSecundario,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...reg.historialEstados.map(
                    (linea) => Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        linea,
                        style: const TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: AppColores.textoSecundario,
                        ),
                      ),
                    ),
                  ),
                ],
                if (carta.artista.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Ilustración: ${carta.artista} · Imagen íntegra servida desde Scryfall',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColores.textoSecundario,
                    ),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final mazo = _mazo;
    if (mazo == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mazo en Scryfall')),
        body: const Center(child: Text('No se ha seleccionado ninguna baraja.')),
      );
    }

    int enCola = 0;
    int enCurso = 0;
    int terminadas = 0;
    int fallidas = 0;
    for (final r in _registros) {
      switch (r.estado) {
        case EstadoPeticionScryfall.enCola:
          enCola++;
          break;
        case EstadoPeticionScryfall.enCurso:
          enCurso++;
          break;
        case EstadoPeticionScryfall.terminada:
          terminadas++;
          break;
        case EstadoPeticionScryfall.fallida:
          fallidas++;
          break;
      }
    }

    final valorEur = _calcularValorEstimadoEur();

    return Scaffold(
      appBar: AppBar(
        title: Text(mazo.titulo),
        actions: [
          IconButton(
            icon: const Icon(Icons.low_priority_rounded),
            tooltip: 'Ver cola de prioridad (IDs y marcas temporales)',
            onPressed: _mostrarColaPrioridadModal,
          ),
          IconButton(
            icon: const Icon(Icons.layers_clear_rounded),
            tooltip: 'Vaciar caché Scryfall y recargar desde red',
            onPressed: _cargandoPool
                ? null
                : () {
                    DataHolder.instance.scryfallAdmin.limpiarCaches();
                    _iniciarCargaMazo(usarCache: false);
                  },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Recargar (con deduplicación y caché)',
            onPressed: _cargandoPool
                ? null
                : () => _iniciarCargaMazo(usarCache: true),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Cabecera del mazo y controles del Pool K (Bloque 2)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColores.tarjeta,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColores.divisor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                          mazo.formato,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${mazo.numCartas} cartas (${_registros.length} únicas)',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColores.textoSecundario,
                        ),
                      ),
                      if (mazo.colores.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        WubrgBadgeBar(colores: mazo.colores, tamano: 15),
                      ],
                      const Spacer(),
                      Text(
                        '${valorEur.toStringAsFixed(2)} €',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColores.dorado,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Contadores en vivo de los 4 estados del pool
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _ChipEstadoPool(
                        texto: 'En cola: $enCola',
                        color: AppColores.textoSecundario,
                      ),
                      _ChipEstadoPool(
                        texto: 'En curso: $enCurso',
                        color: MtgColores.azul,
                      ),
                      _ChipEstadoPool(
                        texto: 'Terminadas: $terminadas',
                        color: MtgColores.verde,
                      ),
                      _ChipEstadoPool(
                        texto: 'Fallidas: $fallidas',
                        color: fallidas > 0
                            ? AppColores.error
                            : AppColores.textoSecundario,
                      ),
                      _ChipEstadoPool(
                        texto: 'Tiempo: $_tiempoTranscurridoMs ms',
                        color: AppColores.principal,
                      ),
                      if (!_cargandoPool)
                        _ChipEstadoPool(
                          texto:
                              'HTTP: $_httpRealizadas · Evitadas: $_evitadasDeduplicadas',
                          color: _evitadasDeduplicadas > 0
                              ? MtgColores.verde
                              : AppColores.textoSecundario,
                        ),
                      if (_reintentosTotales > 0)
                        _ChipEstadoPool(
                          texto: 'Reintentos backoff: $_reintentosTotales',
                          color: AppColores.dorado,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Selector de concurrencia K (1, 4, 8, 16) + simular fallo con backoff
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        const Text(
                          'Pool K:',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColores.textoSecundario,
                          ),
                        ),
                        const SizedBox(width: 6),
                        ..._valoresK.map((valorK) {
                          final activo = _kSimultaneas == valorK;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text('K=$valorK'),
                              selected: activo,
                              visualDensity: VisualDensity.compact,
                              onSelected: _cargandoPool
                                  ? null
                                  : (sel) {
                                      if (sel) {
                                        setState(() => _kSimultaneas = valorK);
                                        _iniciarCargaMazo(usarCache: false);
                                      }
                                    },
                            ),
                          );
                        }),
                        const SizedBox(width: 4),
                        FilterChip(
                          avatar: const Icon(
                            Icons.bug_report_outlined,
                            size: 16,
                          ),
                          label: const Text('Provocar fallo + backoff'),
                          selected: _provocarFalloPrueba,
                          visualDensity: VisualDensity.compact,
                          onSelected: _cargandoPool
                              ? null
                              : (val) {
                                  setState(() => _provocarFalloPrueba = val);
                                  _iniciarCargaMazo(usarCache: false);
                                },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Galería visual de cartas del mazo
            Expanded(
              child: _registros.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.style_outlined,
                              size: 54,
                              color: AppColores.textoSecundario,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Esta baraja aún no tiene lista de cartas en texto.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Edita la baraja en tu biblioteca y pega tu lista (ej. "1 Sol Ring", "4 Lightning Bolt") para ver todas las imágenes aquí.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColores.textoSecundario,
                              ),
                            ),
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.arrow_back_rounded),
                              label: const Text('Volver a mis mazos'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 210,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 0.63,
                          ),
                      itemCount: _registros.length,
                      itemBuilder: (context, index) {
                        final reg = _registros[index];
                        return _CeldaCartaMazo(
                          registro: reg,
                          onTap: reg.carta != null
                              ? () => _mostrarDetalleAmpliado(reg)
                              : null,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipEstadoPool extends StatelessWidget {
  final String texto;
  final Color color;

  const _ChipEstadoPool({required this.texto, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColores.suave,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _CeldaCartaMazo extends StatelessWidget {
  final RegistroPeticionCarta registro;
  final VoidCallback? onTap;

  const _CeldaCartaMazo({required this.registro, this.onTap});

  @override
  Widget build(BuildContext context) {
    final carta = registro.carta;
    final entrada = registro.entrada;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: AppColores.tarjeta,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: entrada.esComandante
                ? AppColores.dorado
                : registro.estado == EstadoPeticionScryfall.fallida
                ? AppColores.error
                : AppColores.divisor,
            width: entrada.esComandante ? 1.8 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Imagen de la carta o estado en vivo del pool
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(11),
                    ),
                    child: _construirContenidoVisual(carta),
                  ),

                  // Etiqueta de cantidad (x1, x4...)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Text(
                        '×${entrada.cantidad}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),

                  // Insignia de Comandante si corresponde
                  if (entrada.esComandante)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColores.dorado,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'CMD',
                          style: TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Pie con nombre y precio / estado
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    carta?.nombre ?? entrada.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColores.texto,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          registro.estado == EstadoPeticionScryfall.terminada
                              ? (carta?.setCodigo ?? '')
                              : registro.estado.etiqueta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: registro.estado ==
                                    EstadoPeticionScryfall.fallida
                                ? AppColores.error
                                : AppColores.textoSecundario,
                          ),
                        ),
                      ),
                      if (carta?.precioEur != null)
                        Text(
                          '${carta!.precioEur} €',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColores.dorado,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirContenidoVisual(CartaScryfall? carta) {
    final bytes = registro.bytesImagen;
    if (registro.estado == EstadoPeticionScryfall.terminada) {
      if (bytes != null && bytes.isNotEmpty) {
        return Image.memory(
          bytes,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: AppColores.textoSecundario,
            ),
          ),
        );
      }
      if (carta?.imagenNormalUrl != null) {
        return Image.network(
          carta!.imagenNormalUrl!,
          fit: BoxFit.contain,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            );
          },
          errorBuilder: (_, _, _) => const Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: AppColores.textoSecundario,
            ),
          ),
        );
      }
    }

    if (registro.estado == EstadoPeticionScryfall.enCurso) {
      return Container(
        color: AppColores.suave,
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(height: 10),
            Text(
              'En curso (intento ${registro.intentos})',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: MtgColores.azul),
            ),
          ],
        ),
      );
    }

    if (registro.estado == EstadoPeticionScryfall.fallida) {
      return Container(
        color: AppColores.suave,
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: AppColores.error,
              size: 30,
            ),
            const SizedBox(height: 8),
            Text(
              registro.mensajeError ?? 'Petición fallida',
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: AppColores.texto),
            ),
          ],
        ),
      );
    }

    // Estado inicial: en cola esperando un worker libre del pool K
    return Container(
      color: AppColores.suave,
      padding: const EdgeInsets.all(12),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.schedule_rounded,
            color: AppColores.textoSecundario,
            size: 28,
          ),
          SizedBox(height: 8),
          Text(
            'En cola...',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: AppColores.textoSecundario),
          ),
        ],
      ),
    );
  }
}
