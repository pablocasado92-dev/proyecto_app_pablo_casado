// =====================================================================
// perfil_contacto_view.dart — FICHA DE CONTACTO Y SU BIBLIOTECA DE MAZOS
// ---------------------------------------------------------------------
// Muestra la información detallada del perfil de un contacto (avatar,
// estado en línea, nivel, formatos preferidos, biografía MTG), permite
// abrir su conversación privada 1 a 1 y consultar su biblioteca pública
// de mazos con visualización de cartas e imágenes desde Scryfall.
// =====================================================================
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../data/data_holder.dart';
import '../fb_objects/mazo.dart';
import '../ins_lib/theme/app_theme.dart';
import '../ins_lib/theme/wubrg_badge_bar.dart';

class PerfilContactoView extends StatefulWidget {
  final Perfil? perfilInicial;

  const PerfilContactoView({super.key, this.perfilInicial});

  @override
  State<PerfilContactoView> createState() => _PerfilContactoViewState();
}

class _PerfilContactoViewState extends State<PerfilContactoView> {
  Perfil? _perfil;
  bool _inicializado = false;
  bool _cargandoPerfil = false;

  bool _cargandoMazos = true;
  String? _errorMazos;
  List<Mazo> _mazosPublicos = <Mazo>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_inicializado) {
      _inicializado = true;
      _resolverEntrada();
    }
  }

  Future<void> _resolverEntrada() async {
    final args = ModalRoute.of(context)?.settings.arguments;

    if (widget.perfilInicial != null) {
      _perfil = widget.perfilInicial;
    } else if (args is Perfil) {
      _perfil = args;
    } else if (args is String && args.trim().isNotEmpty) {
      await _cargarPerfilPorIdentificador(args.trim());
    } else {
      _perfil = DataHolder.instance.perfilContactoSeleccionado;
    }

    if (_perfil != null) {
      await _cargarBibliotecaContacto(_perfil!.uid);
    } else if (mounted) {
      setState(() {
        _cargandoMazos = false;
      });
    }
  }

  Future<void> _cargarPerfilPorIdentificador(String uidOrEmail) async {
    setState(() {
      _cargandoPerfil = true;
    });

    try {
      final uid = await DataHolder.instance.resolverContactoUid(uidOrEmail);
      if (uid.isNotEmpty && !uid.contains('@')) {
        final doc = await FirebaseFirestore.instance
            .collection('Perfiles')
            .withConverter<Perfil>(
              fromFirestore: Perfil.fromFirestore,
              toFirestore: (Perfil p, _) => p.toFirestore(),
            )
            .doc(uid)
            .get();

        if (doc.exists && doc.data() != null) {
          _perfil = doc.data();
        }
      }

      _perfil ??= Perfil(
        uid: uid,
        name: uidOrEmail,
        email: uidOrEmail.contains('@') ? uidOrEmail : null,
      );
    } catch (e) {
      debugPrint('Error cargando perfil del contacto: $e');
      _perfil = Perfil(
        uid: uidOrEmail,
        name: uidOrEmail,
        email: uidOrEmail.contains('@') ? uidOrEmail : null,
      );
    } finally {
      if (mounted) {
        setState(() {
          _cargandoPerfil = false;
        });
      }
    }
  }

  Future<void> _cargarBibliotecaContacto(String contactoUid) async {
    if (contactoUid.trim().isEmpty || contactoUid.contains('@')) {
      if (mounted) {
        setState(() {
          _cargandoMazos = false;
          _mazosPublicos = <Mazo>[];
        });
      }
      return;
    }

    setState(() {
      _cargandoMazos = true;
      _errorMazos = null;
    });

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('Mazos')
          .withConverter<Mazo>(
            fromFirestore: Mazo.fromFirestore,
            toFirestore: (Mazo m, _) => m.toFirestore(),
          )
          .where('propietarioUID', isEqualTo: contactoUid)
          .get();

      final publicos = snapshot.docs
          .map((d) => d.data())
          .where((m) => m.esPublico)
          .toList();

      publicos.sort((a, b) {
        final aTime =
            a.fechaActualizacion?.toDate() ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final bTime =
            b.fechaActualizacion?.toDate() ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      });

      if (!mounted) return;
      setState(() {
        _mazosPublicos = publicos;
        _cargandoMazos = false;
      });
    } catch (e) {
      debugPrint('Error al cargar biblioteca del contacto: $e');
      if (!mounted) return;
      setState(() {
        _cargandoMazos = false;
        _errorMazos = 'No se pudo cargar la biblioteca de mazos: $e';
      });
    }
  }

  void _abrirConversacionPrivada(Perfil perfil) {
    final String destino = perfil.uid.trim().isNotEmpty
        ? perfil.uid.trim()
        : (perfil.email ?? '');
    if (destino.isEmpty) return;

    DataHolder.instance.contactoChatSeleccionado = destino;
    Navigator.pushNamed(context, '/chat', arguments: destino);
  }

  void _mostrarListaTextoModal(Mazo mazo) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColores.tarjeta,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadios.cabecera),
        ),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.integration_instructions_rounded,
                      color: AppColores.principal,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        mazo.titulo,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppColores.texto,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${mazo.formato} · ${mazo.numCartas} cartas',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColores.textoSecundario,
                  ),
                ),
                const Divider(height: 20),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      mazo.listaTexto.trim().isEmpty
                          ? 'Este mazo no incluye listado en texto plano.'
                          : mazo.listaTexto,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        color: AppColores.texto,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.pushNamed(
                      context,
                      '/mazo_scryfall',
                      arguments: mazo,
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColores.oscuro,
                  ),
                  icon: const Icon(Icons.collections_rounded, size: 18),
                  label: const Text('Ver mazo con Scryfall (imágenes)'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  ImageProvider? _construirAvatar(Perfil perfil) {
    if (perfil.avatarBase64 != null && perfil.avatarBase64!.isNotEmpty) {
      try {
        return MemoryImage(base64Decode(perfil.avatarBase64!));
      } catch (_) {}
    }
    if (perfil.urlAvatar != null && perfil.urlAvatar!.isNotEmpty) {
      return NetworkImage(perfil.urlAvatar!);
    }
    return null;
  }

  Widget _buildTarjetaPerfil(Perfil perfil) {
    final avatarProvider = _construirAvatar(perfil);
    final nombre = (perfil.name != null && perfil.name!.trim().isNotEmpty)
        ? perfil.name!.trim()
        : (perfil.email ?? 'Duelista MTG');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: perfil.conectado
                          ? MtgColores.verde
                          : AppColores.principal,
                      width: 2.5,
                    ),
                  ),
                  child: CircleAvatar(
                    radius: 44,
                    backgroundColor: AppColores.suave,
                    backgroundImage: avatarProvider,
                    child: avatarProvider == null
                        ? const Icon(
                            Icons.person_rounded,
                            size: 46,
                            color: AppColores.oscuro,
                          )
                        : null,
                  ),
                ),
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: perfil.conectado ? MtgColores.verde : Colors.grey,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColores.tarjeta, width: 2.5),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              nombre,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColores.texto,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: perfil.conectado
                    ? MtgColores.verde.withValues(alpha: 0.16)
                    : AppColores.suave,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                perfil.conectado ? 'En línea' : 'Desconectado',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: perfil.conectado
                      ? MtgColores.verde
                      : AppColores.textoSecundario,
                ),
              ),
            ),
            if (perfil.email != null && perfil.email!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.email_outlined,
                    size: 14,
                    color: AppColores.textoSecundario,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      perfil.email!,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColores.textoSecundario,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
            if (perfil.edad != null ||
                (perfil.nivelJuego != null && perfil.nivelJuego!.isNotEmpty)) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  if (perfil.edad != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColores.suave,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.cake_outlined,
                            size: 14,
                            color: AppColores.principal,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${perfil.edad} años',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColores.texto,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (perfil.nivelJuego != null &&
                      perfil.nivelJuego!.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColores.suave,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.military_tech_outlined,
                            size: 14,
                            color: AppColores.dorado,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            perfil.nivelJuego!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColores.dorado,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            if (perfil.formatosPreferidos.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: perfil.formatosPreferidos.map((formato) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColores.principal.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColores.principal.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      formato,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColores.principal,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            if (perfil.biografiaMTG != null &&
                perfil.biografiaMTG!.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                perfil.biografiaMTG!.trim(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColores.textoSecundario,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _abrirConversacionPrivada(perfil),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColores.oscuro,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                label: const Text('Ir a la conversación privada'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTarjetaMazoContacto(Mazo mazo) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColores.divisor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            onTap: () =>
                Navigator.pushNamed(context, '/mazo_scryfall', arguments: mazo),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColores.suave,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.style_rounded, color: AppColores.oscuro),
            ),
            title: Text(
              mazo.titulo,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColores.oscuro,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        mazo.formato,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      '${mazo.numCartas} cartas',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColores.textoSecundario,
                      ),
                    ),
                    if (mazo.colores.isNotEmpty)
                      WubrgBadgeBar(colores: mazo.colores, tamano: 16.0),
                  ],
                ),
                if (mazo.comandante != null &&
                    mazo.comandante!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Comandante: ${mazo.comandante}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: AppColores.texto,
                    ),
                  ),
                ],
              ],
            ),
            trailing: IconButton(
              tooltip: 'Ver listado en texto',
              icon: const Icon(
                Icons.article_outlined,
                color: AppColores.textoSecundario,
              ),
              onPressed: () => _mostrarListaTextoModal(mazo),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: OutlinedButton.icon(
              onPressed: () => Navigator.pushNamed(
                context,
                '/mazo_scryfall',
                arguments: mazo,
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColores.principal,
                side: const BorderSide(color: AppColores.principal),
              ),
              icon: const Icon(Icons.collections_rounded, size: 18),
              label: const Text('Ver mazo con Scryfall (imágenes)'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSeccionBiblioteca(Perfil perfil) {
    if (_cargandoMazos) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32.0),
        child: Center(
          child: CircularProgressIndicator(color: AppColores.principal),
        ),
      );
    }

    if (_errorMazos != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: AppColores.error,
                size: 40,
              ),
              const SizedBox(height: 8),
              Text(
                _errorMazos!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColores.textoSecundario),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _cargarBibliotecaContacto(perfil.uid),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    if (_mazosPublicos.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              Icon(
                Icons.style_outlined,
                size: 48,
                color: AppColores.textoSecundario.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 12),
              const Text(
                'Sin mazos públicos en su biblioteca',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppColores.texto,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Cuando este contacto publique barajas públicas aparecerán aquí para consultarlas.',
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

    return Column(
      children: _mazosPublicos.map(_buildTarjetaMazoContacto).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final perfil = _perfil;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Perfil del Contacto'),
        actions: [
          if (perfil != null)
            IconButton(
              tooltip: 'Recargar biblioteca',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => _cargarBibliotecaContacto(perfil.uid),
            ),
        ],
      ),
      body: SafeArea(
        child: _cargandoPerfil
            ? const Center(child: CircularProgressIndicator())
            : perfil == null
            ? const Center(
                child: Text(
                  'No se ha seleccionado ningún contacto.',
                  style: TextStyle(color: AppColores.textoSecundario),
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildTarjetaPerfil(perfil),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        const Icon(
                          Icons.library_books_outlined,
                          size: 18,
                          color: AppColores.dorado,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'BIBLIOTECA DE MAZOS PÚBLICOS',
                            style: AppTextos.seccion,
                          ),
                        ),
                        if (!_cargandoMazos)
                          Text(
                            '${_mazosPublicos.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColores.dorado,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _buildSeccionBiblioteca(perfil),
                  ],
                ),
              ),
      ),
    );
  }
}
