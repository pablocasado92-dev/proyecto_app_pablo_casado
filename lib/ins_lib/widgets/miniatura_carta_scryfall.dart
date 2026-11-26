// =====================================================================
// miniatura_carta_scryfall.dart — MINIATURA DE COMANDANTE / CARTA DEL MAZO
// ---------------------------------------------------------------------
// Muestra la ilustración real (Scryfall) del comandante o primera carta
// representativa de un Mazo. Cuando varias tarjetas de mazo montan al
// mismo tiempo con el mismo comandante o carta icónica, ScryfallAdmin
// reutiliza la misma petición en vuelo (Bloque 3: 0 peticiones duplicadas).
// =====================================================================
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../data/data_holder.dart';
import '../../fb_objects/mazo.dart';
import '../theme/app_theme.dart';

class MiniaturaCartaScryfall extends StatefulWidget {
  final Mazo mazo;
  final double ancho;
  final double alto;

  const MiniaturaCartaScryfall({
    super.key,
    required this.mazo,
    this.ancho = 44,
    this.alto = 58,
  });

  @override
  State<MiniaturaCartaScryfall> createState() => _MiniaturaCartaScryfallState();
}

class _MiniaturaCartaScryfallState extends State<MiniaturaCartaScryfall> {
  Uint8List? _bytesImagen;
  String _claveActual = '';

  @override
  void initState() {
    super.initState();
    _resolverMiniatura();
  }

  @override
  void didUpdateWidget(covariant MiniaturaCartaScryfall oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mazo.comandante != widget.mazo.comandante ||
        oldWidget.mazo.listaTexto != widget.mazo.listaTexto) {
      _resolverMiniatura();
    }
  }

  String _obtenerNombreRepresentativo() {
    final cmd = ScryfallAdmin.limpiarNombreLineaMazo(
      widget.mazo.comandante ?? '',
    );
    if (cmd.isNotEmpty) return cmd;

    final nombres = ScryfallAdmin.extraerNombresUnicosDeTexto(
      widget.mazo.listaTexto,
    );
    return nombres.isNotEmpty ? nombres.first : '';
  }

  Future<void> _resolverMiniatura() async {
    final nombre = _obtenerNombreRepresentativo();
    _claveActual = nombre.toLowerCase();

    if (nombre.isEmpty) {
      if (mounted && _bytesImagen != null) {
        setState(() {
          _bytesImagen = null;
        });
      }
      return;
    }

    try {
      final admin = DataHolder.instance.scryfallAdmin;
      final carta = await admin.buscarCartaPorNombre(
        nombre,
        usarCache: true,
        prioridad: PrioridadPeticionScryfall.fondo,
      );
      if (!mounted || _claveActual != nombre.toLowerCase() || carta == null) {
        return;
      }

      final url = carta.imagenSmallUrl ?? carta.imagenNormalUrl;
      if (url == null || url.isEmpty) return;

      final bytes = await admin.descargarBytesImagen(
        url,
        usarCache: true,
        prioridad: PrioridadPeticionScryfall.fondo,
      );
      if (!mounted || _claveActual != nombre.toLowerCase()) return;

      setState(() {
        _bytesImagen = bytes;
      });
    } catch (_) {
      // Fallback silencioso al icono estilizado del mazo si no hay red
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytesImagen;
    if (bytes != null && bytes.isNotEmpty) {
      return Container(
        width: widget.ancho,
        height: widget.alto,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColores.divisor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.memory(bytes, fit: BoxFit.cover),
      );
    }

    return Container(
      width: widget.ancho,
      height: widget.alto,
      decoration: BoxDecoration(
        color: AppColores.suave,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.style_rounded, color: AppColores.oscuro),
    );
  }
}
