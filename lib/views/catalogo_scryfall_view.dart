// =====================================================================
// catalogo_scryfall_view.dart — EXPLORADOR DE CATÁLOGO SCRYFALL (BLOQUE 1)
// ---------------------------------------------------------------------
// Permite consultar páginas completas de cartas MTG en Scryfall midiendo
// por separado el tiempo de red HTTP (await) y el de jsonDecode (Isolate.run),
// manteniendo una animación continua en pantalla para verificar que la UI
// no pierde fotogramas y cerrando recursos limpiamente en dispose().
// =====================================================================
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../data/data_holder.dart';
import '../ins_lib/theme/app_theme.dart';
import '../ins_lib/theme/wubrg_badge_bar.dart';

class CatalogoScryfallView extends StatefulWidget {
  const CatalogoScryfallView({super.key});

  @override
  State<CatalogoScryfallView> createState() => _CatalogoScryfallViewState();
}

class _CatalogoScryfallViewState extends State<CatalogoScryfallView>
    with TickerProviderStateMixin {
  late final AnimationController _animController;
  Ticker? _frameTicker;
  Duration? _ultimoTick;
  double _peorSaltoFrameMs = 0.0;
  bool _midiendoFrames = false;

  bool _usarIsolate = true;
  bool _cargando = false;
  String? _error;
  String _filtroActual = 'f:commander';

  ResultadoCatalogoScryfall? _ultimoResultado;
  final List<String> _eventosCiclo = <String>[];
  TokenCancelacionScryfall? _tokenActivo;

  static const Map<String, String> _consultasRapidas = {
    'f:commander': 'Top Commander (EDHREC)',
    'f:modern': 'Grapas de Modern',
    't:planeswalker': 'Planeswalkers',
    't:dragon f:commander': 'Dragones Commander',
  };

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();

    _frameTicker = createTicker((elapsed) {
      if (_ultimoTick != null && _midiendoFrames) {
        final deltaMs = (elapsed - _ultimoTick!).inMicroseconds / 1000.0;
        if (deltaMs > _peorSaltoFrameMs) {
          _peorSaltoFrameMs = deltaMs;
        }
      }
      _ultimoTick = elapsed;
    })..start();

    _cargarCatalogo();
  }

  @override
  void dispose() {
    // Si la pantalla se cierra a mitad de petición, abortamos el socket y
    // descartamos el resultado cuando el Isolate.run termine y cierre su puerto.
    _tokenActivo?.cancelar();
    _frameTicker?.dispose();
    _animController.dispose();
    super.dispose();
  }

  void _registrarEvento(String texto) {
    debugPrint('[CatalogoScryfall] $texto');
    if (!mounted) return;
    setState(() {
      _eventosCiclo.insert(0, texto);
      if (_eventosCiclo.length > 8) {
        _eventosCiclo.removeLast();
      }
    });
  }

  Future<void> _cargarCatalogo() async {
    _tokenActivo?.cancelar();
    final token = TokenCancelacionScryfall();
    _tokenActivo = token;

    setState(() {
      _cargando = true;
      _error = null;
      _peorSaltoFrameMs = 0.0;
      _ultimoTick = null;
      _midiendoFrames = true;
    });

    try {
      final resultado = await DataHolder.instance.scryfallAdmin
          .descargarCatalogoCartas(
            query: _filtroActual,
            usarIsolate: _usarIsolate,
            tokenCancelacion: token,
            onTrazaCiclo: _registrarEvento,
          );

      // Esperamos al siguiente frame para capturar cualquier bloqueo residual del hilo UI
      await SchedulerBinding.instance.endOfFrame;
      _midiendoFrames = false;

      if (!mounted || token.cancelado) return;
      setState(() {
        _ultimoResultado = resultado;
        _cargando = false;
      });
    } catch (e) {
      _midiendoFrames = false;
      if (!mounted || token.cancelado) return;
      setState(() {
        _cargando = false;
        _error = e.toString();
      });
    }
  }

  void _mostrarDetalleCarta(CartaScryfall carta) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColores.tarjeta,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          maxChildSize: 0.92,
          minChildSize: 0.5,
          builder: (_, scrollCtrl) {
            return ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(20),
              children: [
                if (carta.imagenNormalUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(
                      carta.imagenNormalUrl!,
                      fit: BoxFit.contain,
                      height: 360,
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  carta.nombre,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColores.texto,
                  ),
                ),
                const SizedBox(height: 4),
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
                    'Precio orientativo: ${carta.precioEur} €',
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
                if (carta.artista.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Ilustración: ${carta.artista} · Datos e imagen cortesía de Scryfall (uso gratuito sin recorte)',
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
    final res = _ultimoResultado;
    final kbTexto = res != null
        ? (res.bytesRecibidos / 1024.0).toStringAsFixed(1)
        : '—';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Catálogo Scryfall · Red e Isolate'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Repetir descarga y medición',
            onPressed: _cargando ? null : _cargarCatalogo,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Panel superior: Animación testigo en vivo + métricas Stopwatch
            Container(
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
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
                      // Anillo giratorio continuo para comprobar visualmente que no se congela la UI
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: AnimatedBuilder(
                          animation: _animController,
                          builder: (_, child) {
                            return Transform.rotate(
                              angle: _animController.value * 2 * math.pi,
                              child: child,
                            );
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const SweepGradient(
                                colors: [
                                  MtgColores.azul,
                                  AppColores.principal,
                                  AppColores.dorado,
                                  MtgColores.verde,
                                  MtgColores.azul,
                                ],
                              ),
                              border: Border.all(
                                color: Colors.white24,
                                width: 1.5,
                              ),
                            ),
                            child: Center(
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: const BoxDecoration(
                                  color: AppColores.tarjeta,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Testigo de fluidez UI + Stopwatch',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: AppColores.texto,
                              ),
                            ),
                            Text(
                              'Isolates activos: ${DataHolder.instance.scryfallAdmin.isolatesActivos} · Payload: $kbTexto KB',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColores.textoSecundario,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Isolate.run',
                            style: TextStyle(fontSize: 12),
                          ),
                          Switch(
                            value: _usarIsolate,
                            activeThumbColor: AppColores.principal,
                            onChanged: _cargando
                                ? null
                                : (val) {
                                    setState(() => _usarIsolate = val);
                                    _cargarCatalogo();
                                  },
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Filtros rápidos de formato
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _consultasRapidas.entries.map((entry) {
                        final seleccionado = _filtroActual == entry.key;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(entry.value),
                            selected: seleccionado,
                            onSelected: _cargando
                                ? null
                                : (sel) {
                                    if (sel) {
                                      setState(() => _filtroActual = entry.key);
                                      _cargarCatalogo();
                                    }
                                  },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  if (res != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _TarjetaMetrica(
                          etiqueta: 'Red HTTP (await)',
                          valor: '${res.tiempoHttpMs.toStringAsFixed(1)} ms',
                          colorValor: MtgColores.azul,
                        ),
                        const SizedBox(width: 8),
                        _TarjetaMetrica(
                          etiqueta: res.ejecutadoEnIsolate
                              ? 'jsonDecode (Isolate)'
                              : 'jsonDecode (UI)',
                          valor: '${res.tiempoJsonMs.toStringAsFixed(1)} ms',
                          colorValor: res.ejecutadoEnIsolate
                              ? MtgColores.verde
                              : AppColores.dorado,
                        ),
                        const SizedBox(width: 8),
                        _TarjetaMetrica(
                          etiqueta: 'Peor fotograma',
                          valor: '${_peorSaltoFrameMs.toStringAsFixed(1)} ms',
                          colorValor: _peorSaltoFrameMs > 24
                              ? AppColores.error
                              : MtgColores.verde,
                        ),
                      ],
                    ),
                  ],
                  if (_eventosCiclo.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      _eventosCiclo.first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                        color: AppColores.textoSecundario,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Cuerpo: listado de cartas decodificadas
            Expanded(
              child: _cargando
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 12),
                          Text('Descargando y decodificando JSON de Scryfall...'),
                        ],
                      ),
                    )
                  : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.wifi_off_rounded,
                              size: 44,
                              color: AppColores.error,
                            ),
                            const SizedBox(height: 10),
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 14),
                            ElevatedButton(
                              onPressed: _cargarCatalogo,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : res == null || res.cartas.isEmpty
                  ? const Center(child: Text('No se encontraron cartas.'))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      itemCount: res.cartas.length,
                      itemBuilder: (context, index) {
                        final carta = res.cartas[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            onTap: () => _mostrarDetalleCarta(carta),
                            leading: carta.imagenSmallUrl != null
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: Image.network(
                                      carta.imagenSmallUrl!,
                                      width: 40,
                                      height: 56,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.style_rounded,
                                        color: AppColores.principal,
                                      ),
                                    ),
                                  )
                                : const Icon(
                                    Icons.style_rounded,
                                    color: AppColores.principal,
                                  ),
                            title: Text(
                              carta.nombre,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              '${carta.lineaTipo} · ${carta.setCodigo}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColores.textoSecundario,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (carta.coloresIdentidad.isNotEmpty)
                                  WubrgBadgeBar(
                                    colores: carta.coloresIdentidad,
                                    tamano: 14,
                                  ),
                                if (carta.precioEur != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    '${carta.precioEur}€',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppColores.dorado,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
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

class _TarjetaMetrica extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final Color colorValor;

  const _TarjetaMetrica({
    required this.etiqueta,
    required this.valor,
    required this.colorValor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: AppColores.suave,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              etiqueta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                color: AppColores.textoSecundario,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              valor,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: colorValor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
