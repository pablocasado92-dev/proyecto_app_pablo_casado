// =====================================================================
// chat_partida_view.dart — CHAT GRUPAL DE MESA / PARTIDA MTG
// ---------------------------------------------------------------------
// Canal de mensajes grupal exclusivo de una Partida (`conversacionId =
// "partida_<id>"`), separado completamente de los chats privados 1 a 1.
// =====================================================================
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../data/data_holder.dart';
import '../ins_lib/theme/app_theme.dart';

class ChatPartidaView extends StatefulWidget {
  final Partida? partidaInicial;

  const ChatPartidaView({super.key, this.partidaInicial});

  @override
  State<ChatPartidaView> createState() => _ChatPartidaViewState();
}

class _ChatPartidaViewState extends State<ChatPartidaView> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  Partida? _partida;
  bool _inicializado = false;
  bool _cargando = true;
  bool _enviando = false;
  String? _error;

  List<Mensaje> _mensajes = <Mensaje>[];
  StreamSubscription<QuerySnapshot<Mensaje>>? _subscripcionGrupo;

  String get _conversacionId => 'partida_${_partida?.id ?? ""}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_inicializado) {
      _inicializado = true;
      final arg = ModalRoute.of(context)?.settings.arguments;
      if (widget.partidaInicial != null) {
        _partida = widget.partidaInicial;
      } else if (arg is Partida) {
        _partida = arg;
      } else {
        _partida = DataHolder.instance.partidaChatSeleccionada;
      }

      if (_partida != null) {
        DataHolder.instance.partidaChatSeleccionada = _partida;
        _suscribirMensajesPartida();
      } else {
        _cargando = false;
      }
    }
  }

  @override
  void dispose() {
    _subscripcionGrupo?.cancel();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _suscribirMensajesPartida() {
    _subscripcionGrupo?.cancel();
    final partida = _partida;
    if (partida == null || partida.id.trim().isEmpty) {
      setState(() => _cargando = false);
      return;
    }

    setState(() {
      _cargando = true;
      _error = null;
    });

    final query = FirebaseFirestore.instance
        .collection("Mensajes")
        .withConverter<Mensaje>(
          fromFirestore: Mensaje.fromFirestore,
          toFirestore: (Mensaje m, _) => m.toFirestore(),
        )
        .where("conversacionId", isEqualTo: _conversacionId);

    _subscripcionGrupo = query.snapshots().listen(
      (snapshot) {
        final lista = snapshot.docs.map((d) => d.data()).toList();
        lista.sort((a, b) {
          final fa =
              a.fecha?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0);
          final fb =
              b.fecha?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0);
          return fa.compareTo(fb);
        });

        if (!mounted) return;
        setState(() {
          _mensajes = lista;
          _cargando = false;
          _error = null;
        });
        _scrollAlFinal();
      },
      onError: (e) {
        if (!mounted) return;
        setState(() {
          _cargando = false;
          _error = 'No se pudo conectar al chat de la mesa: $e';
        });
      },
    );
  }

  void _scrollAlFinal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _enviarMensajeMesa() async {
    final texto = _inputController.text.trim();
    final partida = _partida;
    if (texto.isEmpty || partida == null) return;

    final String miUid =
        FirebaseAuth.instance.currentUser?.uid ??
        DataHolder.instance.perfilUsuario.uid;
    if (miUid.isEmpty) return;

    setState(() => _enviando = true);

    try {
      final nuevo = Mensaje.initCampos(
        "",
        texto,
        "",
        miUid,
        Timestamp.now(),
        conversacionId: _conversacionId,
        leidoPor: <String>[miUid],
      );

      await FirebaseFirestore.instance
          .collection("Mensajes")
          .withConverter<Mensaje>(
            fromFirestore: Mensaje.fromFirestore,
            toFirestore: (Mensaje m, _) => m.toFirestore(),
          )
          .add(nuevo);

      _inputController.clear();
      if (!mounted) return;
      setState(() => _enviando = false);
      _scrollAlFinal();
    } catch (e) {
      if (!mounted) return;
      setState(() => _enviando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al enviar al chat de mesa: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _confirmarEliminarMensaje(Mensaje mensaje) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar mensaje del grupo'),
        content: const Text(
          '¿Deseas eliminar este mensaje del chat de la partida?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                if (mensaje.uid != null && mensaje.uid!.isNotEmpty) {
                  await FirebaseFirestore.instance
                      .collection("Mensajes")
                      .doc(mensaje.uid)
                      .delete();
                }
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('No se pudo eliminar: $e'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            },
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }

  String _formatearHora(Timestamp? ts) {
    if (ts == null) return '';
    final dt = ts.toDate();
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildBurbujaGrupo(Mensaje mensaje, bool esMio, Partida partida) {
    final bool esOrganizador =
        (mensaje.remitenteUID ?? '').trim() == partida.creadorUID.trim();
    final colorBurbuja = esMio ? AppColores.principal : AppColores.tarjeta;
    final bordes = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: esMio ? const Radius.circular(16) : const Radius.circular(4),
      bottomRight: esMio ? const Radius.circular(4) : const Radius.circular(16),
    );

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
      child: Column(
        crossAxisAlignment: esMio
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (!esMio)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FutureBuilder<String>(
                    future: DataHolder.instance.getNombreByUid(
                      mensaje.remitenteUID,
                    ),
                    builder: (context, snap) {
                      final autor =
                          snap.data ?? (mensaje.remitenteUID ?? 'Jugador');
                      return Text(
                        autor,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: esOrganizador
                              ? AppColores.dorado
                              : AppColores.principal,
                        ),
                      );
                    },
                  ),
                  if (esOrganizador) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppColores.dorado.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: AppColores.dorado, width: 0.6),
                      ),
                      child: const Text(
                        'ORGANIZADOR',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: AppColores.dorado,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          GestureDetector(
            onLongPress: esMio
                ? () => _confirmarEliminarMensaje(mensaje)
                : null,
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.78,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: colorBurbuja,
                borderRadius: bordes,
                border: esMio
                    ? null
                    : Border.all(color: AppColores.divisor, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SelectableText(
                    mensaje.cuerpo ?? '',
                    style: TextStyle(
                      color: esMio ? Colors.white : AppColores.texto,
                      fontSize: 15,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (esMio) ...[
                        const Icon(
                          Icons.delete_outline_rounded,
                          size: 11,
                          color: Colors.white60,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        _formatearHora(mensaje.fecha),
                        style: TextStyle(
                          fontSize: 10,
                          color: esMio
                              ? Colors.white70
                              : AppColores.textoSecundario,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final partida = _partida;
    if (partida == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chat de Mesa')),
        body: const Center(child: Text('No se ha seleccionado ninguna mesa.')),
      );
    }

    final miUid =
        (FirebaseAuth.instance.currentUser?.uid ??
                DataHolder.instance.perfilUsuario.uid)
            .toLowerCase();
    final miEmail =
        (FirebaseAuth.instance.currentUser?.email ??
                DataHolder.instance.perfilUsuario.email ??
                '')
            .toLowerCase();
    final bool soyOrganizador =
        partida.creadorUID.trim().toLowerCase() == miUid;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              partida.titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.groups_rounded,
                  size: 13,
                  color: AppColores.dorado,
                ),
                const SizedBox(width: 4),
                Text(
                  'Chat de mesa · ${partida.formato} (${partida.jugadoresUIDs.length}/${partida.maxJugadores})',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.normal,
                    color: AppColores.textoSecundario,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Banda informativa superior diferenciando el grupo de la mesa del chat privado
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: const BoxDecoration(
              color: AppColores.suave,
              border: Border(bottom: BorderSide(color: AppColores.divisor)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.storefront_outlined,
                  size: 16,
                  color: AppColores.principal,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${partida.ubicacionNombre} · Organiza: ${partida.creadorNombre}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColores.textoSecundario,
                    ),
                  ),
                ),
                if (!soyOrganizador && partida.creadorUID.isNotEmpty)
                  TextButton.icon(
                    onPressed: () {
                      DataHolder.instance.contactoChatSeleccionado =
                          partida.creadorUID;
                      Navigator.pushNamed(
                        context,
                        '/chat',
                        arguments: partida.creadorUID,
                      );
                    },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: AppColores.principal,
                    ),
                    icon: const Icon(Icons.lock_outline_rounded, size: 14),
                    label: const Text(
                      'Privado org.',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
              ],
            ),
          ),

          // Lista de mensajes grupales
          Expanded(
            child: _cargando
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColores.error),
                      ),
                    ),
                  )
                : _mensajes.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.forum_outlined,
                            size: 52,
                            color: AppColores.textoSecundario,
                          ),
                          SizedBox(height: 10),
                          Text(
                            'Chat grupal de la partida vacío',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppColores.texto,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Saluda a la mesa, coordina el nivel de poder (Rule 0) o confirma tu hora de llegada.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColores.textoSecundario,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.only(top: 12, bottom: 16),
                    itemCount: _mensajes.length,
                    itemBuilder: (context, index) {
                      final msg = _mensajes[index];
                      final rem = (msg.remitenteUID ?? '').trim().toLowerCase();
                      final esMio =
                          (miUid.isNotEmpty && rem == miUid) ||
                          (miEmail.isNotEmpty && rem == miEmail);
                      return _buildBurbujaGrupo(msg, esMio, partida);
                    },
                  ),
          ),

          // Barra de entrada del grupo
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: AppColores.tarjeta,
              border: Border(top: BorderSide(color: AppColores.divisor)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      textCapitalization: TextCapitalization.sentences,
                      maxLines: 3,
                      minLines: 1,
                      decoration: InputDecoration(
                        hintText: 'Escribir mensaje para la mesa...',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        filled: true,
                        fillColor: AppColores.fondo,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _enviando ? null : _enviarMensajeMesa,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColores.oscuro,
                      padding: const EdgeInsets.all(12),
                    ),
                    icon: _enviando
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(
                            Icons.send_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
