// =====================================================================
// conversaciones_view.dart — DIRECTORIO DE CONTACTOS Y CHATS PRIVADOS
// ---------------------------------------------------------------------
// Muestra los perfiles de los contactos del usuario integrando sus
// conversaciones privadas 1 a 1 (con avisos de no leídos y vista previa
// del último mensaje). Desde cada contacto se puede:
//   1. Ver su perfil completo y su biblioteca pública de mazos.
//   2. Acceder directamente a la conversación privada 1 a 1.
// =====================================================================
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/data_holder.dart';
import '../ins_lib/bot_bars/ins_bot_bar_style1.dart';
import '../ins_lib/theme/app_theme.dart';

class _FichaContactoItem {
  final Perfil perfil;
  final Conversacion? conversacion;
  final double? distanciaKm;

  const _FichaContactoItem({
    required this.perfil,
    this.conversacion,
    this.distanciaKm,
  });
}

class ConversacionesView extends StatefulWidget {
  const ConversacionesView({super.key});

  @override
  State<ConversacionesView> createState() => _ConversacionesViewState();
}

class _ConversacionesViewState extends State<ConversacionesView> {
  final TextEditingController _busquedaController = TextEditingController();

  bool _cargandoPerfiles = true;
  String? _errorPerfiles;
  List<Perfil> _perfilesComunidad = <Perfil>[];
  String _filtroActivo = 'anadidos'; // 'anadidos' | 'cerca'
  static const double _radioProximidadKm = 25.0;
  static const String _prefFiltroContactos = 'contactos_filtro_activo';

  @override
  void initState() {
    super.initState();
    DataHolder.instance.iBotBarIndex = 3;
    DataHolder.instance.sMessagesBadgeText = '';
    _cargarFiltroPersistido();
    _inicializarContactos();
  }

  Future<void> _cargarFiltroPersistido() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final guardado = prefs.getString(_prefFiltroContactos);
      if (guardado == 'anadidos' || guardado == 'cerca') {
        if (mounted && guardado != _filtroActivo) {
          setState(() => _filtroActivo = guardado!);
        }
      }
    } catch (e) {
      debugPrint('Error leyendo preferencia de filtro de contactos: $e');
    }
  }

  Future<void> _cambiarFiltro(String nuevoFiltro) async {
    setState(() => _filtroActivo = nuevoFiltro);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefFiltroContactos, nuevoFiltro);
    } catch (e) {
      debugPrint('Error guardando preferencia de filtro de contactos: $e');
    }
  }

  @override
  void dispose() {
    _busquedaController.dispose();
    DataHolder.instance.perfilUsuario.removeListener(_onMensajesActualizados);
    super.dispose();
  }

  void _inicializarContactos() {
    final perfil = DataHolder.instance.perfilUsuario;
    perfil.addListener(_onMensajesActualizados);
    perfil.descargarMensajes();
    _cargarPerfilesContactos();
  }

  void _onMensajesActualizados(int _) {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _cargarPerfilesContactos() async {
    setState(() {
      _cargandoPerfiles = true;
      _errorPerfiles = null;
    });

    final String miUid =
        FirebaseAuth.instance.currentUser?.uid ??
        DataHolder.instance.perfilUsuario.uid;

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('Perfiles')
          .withConverter<Perfil>(
            fromFirestore: Perfil.fromFirestore,
            toFirestore: (Perfil p, _) => p.toFirestore(),
          )
          .limit(60)
          .get();

      final perfiles = snapshot.docs
          .map((d) => d.data())
          .where((p) => p.uid != miUid)
          .toList();

      if (!mounted) return;
      setState(() {
        _perfilesComunidad = perfiles;
        _cargandoPerfiles = false;
      });
    } catch (e) {
      debugPrint('Error al cargar contactos: $e');
      if (!mounted) return;
      setState(() {
        _cargandoPerfiles = false;
        _errorPerfiles = 'Error al cargar los perfiles de contactos: $e';
      });
    }
  }

  /// Une las conversaciones 1 a 1 activas con los perfiles de Firestore,
  /// priorizando los contactos con mensajes pendientes o conversación reciente.
  List<_FichaContactoItem> _construirListaContactos() {
    final conversaciones = DataHolder.instance.getConversaciones();
    final Map<String, Conversacion> convPorClave = <String, Conversacion>{};
    for (final conv in conversaciones) {
      convPorClave[conv.contactoUidOrEmail.trim().toLowerCase()] = conv;
    }

    final Set<String> clavesIncluidas = <String>{};
    final List<_FichaContactoItem> resultado = <_FichaContactoItem>[];

    final GeoPoint miPos =
        DataHolder.instance.perfilUsuario.posicion ??
        const GeoPoint(40.4284, -3.7025);

    for (final perfil in _perfilesComunidad) {
      final uidKey = perfil.uid.trim().toLowerCase();
      final emailKey = (perfil.email ?? '').trim().toLowerCase();

      Conversacion? conv = convPorClave[uidKey];
      if (conv == null && emailKey.isNotEmpty) {
        conv = convPorClave[emailKey];
      }

      if (uidKey.isNotEmpty) clavesIncluidas.add(uidKey);
      if (emailKey.isNotEmpty) clavesIncluidas.add(emailKey);

      double? distKm;
      if (perfil.posicion != null) {
        distKm = LocationAdmin.calcularDistanciaHaversine(
          miPos.latitude,
          miPos.longitude,
          perfil.posicion!.latitude,
          perfil.posicion!.longitude,
        );
      }

      resultado.add(
        _FichaContactoItem(
          perfil: perfil,
          conversacion: conv,
          distanciaKm: distKm,
        ),
      );
    }

    // Añadir contactos con conversación activa cuyo documento aún no esté en la lista
    for (final conv in conversaciones) {
      final keyLower = conv.contactoUidOrEmail.trim().toLowerCase();
      if (clavesIncluidas.contains(keyLower)) continue;
      clavesIncluidas.add(keyLower);

      final esEmail = conv.contactoUidOrEmail.contains('@');
      resultado.add(
        _FichaContactoItem(
          perfil: Perfil(
            uid: conv.contactoUidOrEmail,
            name: conv.contactoUidOrEmail,
            email: esEmail ? conv.contactoUidOrEmail : null,
          ),
          conversacion: conv,
        ),
      );
    }

    // Aplicar filtros de pestaña:
    // - 'anadidos': usuarios con los que ya se ha iniciado conversación
    // - 'cerca': usuarios a menos de 25 km sin conversación iniciada (modo Descubrir)
    final filtrados = resultado.where((item) {
      if (_filtroActivo == 'anadidos') {
        if (item.conversacion == null) return false;
      } else {
        if (item.conversacion != null) return false;
        final d = item.distanciaKm;
        if (d == null || d > _radioProximidadKm) return false;
      }

      final q = _busquedaController.text.trim().toLowerCase();
      if (q.isEmpty) return true;

      final nombre = (item.perfil.name ?? '').toLowerCase();
      final email = (item.perfil.email ?? '').toLowerCase();
      final formatos = item.perfil.formatosPreferidos.join(' ').toLowerCase();
      return nombre.contains(q) || email.contains(q) || formatos.contains(q);
    }).toList();

    // Orden:
    // - En 'anadidos': conversaciones más recientes primero
    // - En 'cerca': menor distancia primero (desempate por estado en línea y nombre)
    filtrados.sort((a, b) {
      if (_filtroActivo == 'cerca') {
        final dA = a.distanciaKm ?? double.infinity;
        final dB = b.distanciaKm ?? double.infinity;
        final cmpDist = dA.compareTo(dB);
        if (cmpDist != 0) return cmpDist;
      }

      final aConv = a.conversacion;
      final bConv = b.conversacion;
      if (aConv != null && bConv != null) {
        final aFecha =
            aConv.ultimoMensaje.fecha?.toDate() ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final bFecha =
            bConv.ultimoMensaje.fecha?.toDate() ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return bFecha.compareTo(aFecha);
      }
      if (aConv != null) return -1;
      if (bConv != null) return 1;

      if (a.perfil.estaEnLinea != b.perfil.estaEnLinea) {
        return a.perfil.estaEnLinea ? -1 : 1;
      }

      final aNombre = (a.perfil.name ?? a.perfil.email ?? a.perfil.uid)
          .toLowerCase();
      final bNombre = (b.perfil.name ?? b.perfil.email ?? b.perfil.uid)
          .toLowerCase();
      return aNombre.compareTo(bNombre);
    });

    return filtrados;
  }

  void _abrirPerfilContacto(Perfil perfil) {
    DataHolder.instance.perfilContactoSeleccionado = perfil;
    Navigator.pushNamed(
      context,
      '/perfil_contacto',
      arguments: perfil,
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  void _abrirConversacionContacto(Perfil perfil, {Conversacion? conversacion}) {
    final String destino = conversacion != null
        ? conversacion.contactoUidOrEmail
        : (perfil.uid.trim().isNotEmpty
              ? perfil.uid.trim()
              : (perfil.email ?? ''));
    if (destino.isEmpty) return;

    DataHolder.instance.contactoChatSeleccionado = destino;
    Navigator.pushNamed(context, '/chat', arguments: destino).then((_) {
      if (mounted) setState(() {});
    });
  }

  /// Diálogo para buscar un contacto por email y abrir su perfil o conversación
  void _mostrarDialogoBuscarPorEmail() {
    final TextEditingController emailController = TextEditingController();
    final GlobalKey<FormState> dialogFormKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: const Text('Buscar contacto por email'),
          content: Form(
            key: dialogFormKey,
            child: TextFormField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email del contacto',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Ingresa el correo del contacto';
                }
                if (!value.contains('@') || !value.contains('.')) {
                  return 'Ingresa un correo válido';
                }
                return null;
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancelar'),
            ),
            OutlinedButton(
              onPressed: () async {
                if (!dialogFormKey.currentState!.validate()) return;
                final String emailContacto = emailController.text
                    .trim()
                    .toLowerCase();
                Navigator.pop(dialogCtx);

                final String uidContacto = await DataHolder.instance
                    .resolverContactoUid(emailContacto);
                if (!mounted) return;
                Navigator.pushNamed(
                  context,
                  '/perfil_contacto',
                  arguments: uidContacto,
                ).then((_) {
                  if (mounted) setState(() {});
                });
              },
              child: const Text('Ver perfil'),
            ),
            FilledButton(
              onPressed: () async {
                if (!dialogFormKey.currentState!.validate()) return;
                final String emailContacto = emailController.text
                    .trim()
                    .toLowerCase();
                Navigator.pop(dialogCtx);

                final String uidContacto = await DataHolder.instance
                    .resolverContactoUid(emailContacto);
                DataHolder.instance.contactoChatSeleccionado = uidContacto;
                if (!mounted) return;
                Navigator.pushNamed(
                  context,
                  '/chat',
                  arguments: uidContacto,
                ).then((_) {
                  if (mounted) setState(() {});
                });
              },
              child: const Text('Conversación'),
            ),
          ],
        );
      },
    );
  }

  String _formatearFecha(DateTime? fecha) {
    if (fecha == null) return '';
    final ahora = DateTime.now();
    if (fecha.day == ahora.day &&
        fecha.month == ahora.month &&
        fecha.year == ahora.year) {
      final h = fecha.hour.toString().padLeft(2, '0');
      final m = fecha.minute.toString().padLeft(2, '0');
      return '$h:$m';
    }
    final d = fecha.day.toString().padLeft(2, '0');
    final m = fecha.month.toString().padLeft(2, '0');
    return '$d/$m';
  }

  ImageProvider? _construirAvatar(Perfil perfil) {
    if (perfil.avatarBase64 != null && perfil.avatarBase64!.isNotEmpty) {
      try {
        return MemoryImage(base64Decode(perfil.avatarBase64!));
      } catch (e) {
        debugPrint('Error decodificando avatarBase64 de ${perfil.uid}: $e');
      }
    }
    if (perfil.urlAvatar != null && perfil.urlAvatar!.isNotEmpty) {
      return NetworkImage(perfil.urlAvatar!);
    }
    return null;
  }

  Widget _buildTarjetaContacto(_FichaContactoItem item) {
    final perfil = item.perfil;
    final conv = item.conversacion;
    final int noLeidos = conv?.mensajesNoLeidos ?? 0;
    final avatarProvider = _construirAvatar(perfil);

    final String nombreVisible =
        (perfil.name != null &&
            perfil.name!.trim().isNotEmpty &&
            perfil.name != perfil.uid)
        ? perfil.name!.trim()
        : (perfil.email ?? perfil.uid);

    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: AppEspacios.md,
        vertical: 6,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _abrirPerfilContacto(perfil),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Badge(
                        isLabelVisible: noLeidos > 0,
                        backgroundColor: Colors.red,
                        label: Text(noLeidos.toString()),
                        child: CircleAvatar(
                          radius: 26,
                          backgroundColor: AppColores.suave,
                          backgroundImage: avatarProvider,
                          child: avatarProvider == null
                              ? const Icon(
                                  Icons.person_rounded,
                                  color: AppColores.oscuro,
                                  size: 28,
                                )
                              : null,
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: perfil.estaEnLinea
                                ? MtgColores.verde
                                : Colors.grey,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColores.tarjeta,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child:
                                  (perfil.name != null &&
                                      perfil.name!.trim().isNotEmpty &&
                                      perfil.name != perfil.uid)
                                  ? Text(
                                      nombreVisible,
                                      style: AppTextos.tituloLista,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    )
                                  : FutureBuilder<String>(
                                      future: DataHolder.instance
                                          .getNombreByUid(perfil.uid),
                                      builder: (context, snapshot) {
                                        return Text(
                                          snapshot.data ?? nombreVisible,
                                          style: AppTextos.tituloLista,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        );
                                      },
                                    ),
                            ),
                            if (item.distanciaKm != null &&
                                _filtroActivo == 'cerca') ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColores.suave,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppColores.principal.withValues(
                                      alpha: 0.45,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  item.distanciaKm! < 1.0
                                      ? 'A ${(item.distanciaKm! * 1000).round()} m'
                                      : 'A ${item.distanciaKm!.toStringAsFixed(1)} km',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppColores.oscuro,
                                  ),
                                ),
                              ),
                            ] else if (perfil.nivelJuego != null &&
                                perfil.nivelJuego!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColores.suave,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  perfil.nivelJuego!,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppColores.dorado,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        if (perfil.formatosPreferidos.isNotEmpty)
                          Wrap(
                            spacing: 5,
                            runSpacing: 4,
                            children: perfil.formatosPreferidos.take(3).map((
                              fmt,
                            ) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColores.principal.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  fmt,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: AppColores.principal,
                                  ),
                                ),
                              );
                            }).toList(),
                          )
                        else if (perfil.biografiaMTG != null &&
                            perfil.biografiaMTG!.trim().isNotEmpty)
                          Text(
                            perfil.biografiaMTG!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextos.secundario,
                          )
                        else
                          Text(
                            perfil.estaEnLinea ? 'En línea' : 'Duelista MTG',
                            style: AppTextos.secundario,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Resumen del último mensaje privado si existe conversación activa
            if (conv != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColores.suave,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 13,
                      color: AppColores.principal,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        conv.ultimoMensaje.cuerpo ?? 'Sin contenido',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: noLeidos > 0
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: noLeidos > 0
                              ? AppColores.texto
                              : AppColores.textoSecundario,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatearFecha(conv.ultimoMensaje.fecha?.toDate()),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColores.textoSecundario,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _abrirPerfilContacto(perfil),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColores.principal,
                      side: const BorderSide(color: AppColores.principal),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    icon: const Icon(Icons.person_search_rounded, size: 17),
                    label: const Text(
                      'Ver perfil',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _abrirConversacionContacto(
                      perfil,
                      conversacion: conv,
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColores.oscuro,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 17,
                    ),
                    label: Text(
                      noLeidos > 0
                          ? 'Chat ($noLeidos)'
                          : 'Conversación',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBarraFiltros() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppEspacios.md,
        12,
        AppEspacios.md,
        4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _busquedaController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Buscar contacto por nombre, formato o email...',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _busquedaController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        _busquedaController.clear();
                        setState(() {});
                      },
                    )
                  : null,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                avatar: const Icon(Icons.people_alt_rounded, size: 16),
                label: const Text('Contactos añadidos'),
                selected: _filtroActivo == 'anadidos',
                onSelected: (_) => _cambiarFiltro('anadidos'),
              ),
              ChoiceChip(
                avatar: const Icon(Icons.near_me_rounded, size: 16),
                label: const Text('Gente cerca de mí (< 25 km)'),
                selected: _filtroActivo == 'cerca',
                onSelected: (_) => _cambiarFiltro('cerca'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCuerpoContactos() {
    final contactos = _construirListaContactos();

    if (_cargandoPerfiles && contactos.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: AppColores.oscuro),
            SizedBox(height: 12),
            Text(
              'Cargando contactos...',
              style: TextStyle(color: AppColores.textoSecundario),
            ),
          ],
        ),
      );
    }

    if (_errorPerfiles != null && contactos.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppEspacios.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 60,
                color: AppColores.error,
              ),
              const SizedBox(height: 12),
              Text(
                _errorPerfiles!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColores.texto),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _cargarPerfilesContactos,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    if (contactos.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppEspacios.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.people_outline_rounded,
                size: 72,
                color: AppColores.textoSecundario.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 14),
              const Text(
                'No se encontraron contactos',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppColores.textoSecundario,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Prueba otro filtro o pulsa el botón + para buscar a un duelista por su correo.',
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

    return RefreshIndicator(
      onRefresh: _cargarPerfilesContactos,
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 4, bottom: 84),
        itemCount: contactos.length,
        itemBuilder: (context, index) =>
            _buildTarjetaContacto(contactos[index]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contactos'),
        actions: [
          IconButton(
            tooltip: 'Actualizar contactos',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _cargarPerfilesContactos,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildBarraFiltros(),
            Expanded(child: _buildCuerpoContactos()),
          ],
        ),
      ),
      bottomNavigationBar: InsBotBarStyle1(
        blBadge1: DataHolder.instance.blNotificacionesBadge,
        sBadge2: DataHolder.instance.sMessagesBadgeText,
        iBarIndex: DataHolder.instance.iBotBarIndex,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _mostrarDialogoBuscarPorEmail,
        tooltip: 'Buscar contacto por email',
        child: const Icon(Icons.person_add_alt_1_rounded),
      ),
    );
  }
}
