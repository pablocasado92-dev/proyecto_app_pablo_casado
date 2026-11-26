import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/data_holder.dart';
import '../ins_lib/bot_bars/ins_bot_bar_style1.dart';
import '../ins_lib/theme/app_theme.dart';

/// ============================================================================
/// PANTALLA PRINCIPAL (HomeView)
/// ============================================================================
/// Panel de control del usuario autenticado. Muestra la ficha del perfil con
/// botón de edición directa en la esquina superior derecha e integra accesos
/// rápidos y la barra de navegación inferior.
class HomeView extends StatefulWidget {
  const HomeView({super.key});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  void _onMensajeRecibido(int _) {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    DataHolder.instance.iBotBarIndex = 0;
    _inicializarEscuchaMensajes();
  }

  @override
  void dispose() {
    DataHolder.instance.perfilUsuario.removeListener(_onMensajeRecibido);
    super.dispose();
  }

  void _inicializarEscuchaMensajes() {
    final perfil = DataHolder.instance.perfilUsuario;
    perfil.addListener(_onMensajeRecibido);
    perfil.descargarMensajes();
    DataHolder.instance.iniciarPresencia();
  }

  /// Cierra la sesión en Firebase Auth y libera todos los recursos y suscripciones activas
  Future<void> _signOut(BuildContext context) async {
    await DataHolder.instance.detenerPresencia();
    DataHolder.instance.clearData();
    await FirebaseAuth.instance.signOut();

    try {
      await DataHolder.instance.firebaseAdmin.cerrarSesionGoogle();
    } catch (e) {
      debugPrint("Aviso al cerrar sesión Google: $e");
    }

    if (!context.mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
  }

  // ============================================================================
  // MODAL DE EDICIÓN Y BORRADO DEL PERFIL PROPIO
  // ============================================================================

  void _mostrarModalEdicionPerfil() {
    final perfilActual = DataHolder.instance.perfilUsuario;
    final String uid =
        FirebaseAuth.instance.currentUser?.uid ?? perfilActual.uid;
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController(text: perfilActual.name ?? '');
    final bioController = TextEditingController(
      text: perfilActual.biografiaMTG ?? '',
    );
    String? selectedNivel = perfilActual.nivelJuego ?? 'Casual';
    List<String> selectedFormatos = List<String>.from(
      perfilActual.formatosPreferidos,
    );
    const List<String> formatosDisponibles = [
      'Commander',
      'Modern',
      'Standard',
      'Pioneer',
      'Pauper',
      'Premodern',
      'Draft/Limited',
    ];
    String currentAvatarUrl = perfilActual.urlAvatar ?? '';
    String? currentAvatarBase64 = perfilActual.avatarBase64;
    XFile? nuevaImagenSeleccionada;
    Uint8List? previewBytes;
    String estadoIsolate = '';
    bool isProcessingIsolate = false;
    int? selectedEdad =
        (perfilActual.edad != null &&
            perfilActual.edad! >= 16 &&
            perfilActual.edad! <= 99)
        ? perfilActual.edad
        : null;
    bool primerLogin = perfilActual.primerLogin;
    GeoPoint? currentPosicion = perfilActual.posicion;
    Timestamp? currentFechaPosicion = perfilActual.fechaPosicion;
    bool isLocating = false;
    bool isSavingModal = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColores.tarjeta,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadios.cabecera),
        ),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            Future<void> seleccionarImagen(ImageSource source) async {
              Navigator.pop(ctx);
              try {
                final picker = ImagePicker();
                final picked = await picker.pickImage(
                  source: source,
                  maxWidth: 1024,
                  maxHeight: 1024,
                  imageQuality: 85,
                );

                if (picked != null) {
                  setModalState(() {
                    isProcessingIsolate = true;
                    estadoIsolate = 'Preparando imagen...';
                  });

                  final procesada = await DataHolder.instance.storageAdmin
                      .procesarYComprimirEnIsolate(
                        picked,
                        onProgreso: (msg) {
                          setModalState(() {
                            estadoIsolate = msg;
                          });
                        },
                      );

                  setModalState(() {
                    nuevaImagenSeleccionada = picked;
                    previewBytes = procesada.bytesComprimidos;
                    currentAvatarBase64 = procesada.base64String;
                    isProcessingIsolate = false;
                    estadoIsolate =
                        'Comprimido con éxito (${procesada.tamanoKb.toStringAsFixed(1)} KB en Isolate)';
                  });
                }
              } catch (e) {
                setModalState(() {
                  isProcessingIsolate = false;
                  estadoIsolate = '';
                });
                debugPrint("Error al seleccionar imagen: $e");
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'No se pudo acceder a la ${source == ImageSource.camera ? "cámara" : "galería"}.',
                    ),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            }

            void mostrarOpcionesOrigen() {
              showModalBottomSheet(
                context: modalContext,
                backgroundColor: AppColores.tarjeta,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(AppRadios.cabecera),
                  ),
                ),
                builder: (pickerCtx) {
                  return SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Seleccionar Foto de Perfil',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColores.texto,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ListTile(
                            leading: const Icon(
                              Icons.camera_alt_rounded,
                              color: AppColores.oscuro,
                            ),
                            title: const Text(
                              'Tomar foto con la cámara',
                              style: TextStyle(color: AppColores.texto),
                            ),
                            onTap: () => seleccionarImagen(ImageSource.camera),
                          ),
                          ListTile(
                            leading: const Icon(
                              Icons.photo_library_rounded,
                              color: AppColores.oscuro,
                            ),
                            title: const Text(
                              'Elegir de la galería',
                              style: TextStyle(color: AppColores.texto),
                            ),
                            onTap: () => seleccionarImagen(ImageSource.gallery),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            }

            return Padding(
              padding: EdgeInsets.only(
                left: AppEspacios.md,
                right: AppEspacios.md,
                top: AppEspacios.md,
                bottom: MediaQuery.of(modalContext).viewInsets.bottom + 20,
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
                            Icons.manage_accounts_rounded,
                            color: AppColores.oscuro,
                            size: 26,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Editar Mi Perfil',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColores.texto,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Avatar preview
                      Center(
                        child: Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            CircleAvatar(
                              radius: 46,
                              backgroundColor: AppColores.suave,
                              backgroundImage: previewBytes != null
                                  ? MemoryImage(previewBytes!)
                                  : (currentAvatarBase64 != null &&
                                            currentAvatarBase64!.isNotEmpty
                                        ? MemoryImage(
                                            base64Decode(currentAvatarBase64!),
                                          )
                                        : (currentAvatarUrl.isNotEmpty
                                              ? NetworkImage(currentAvatarUrl)
                                                    as ImageProvider
                                              : null)),
                              child:
                                  (previewBytes == null &&
                                      (currentAvatarBase64 == null ||
                                          currentAvatarBase64!.isEmpty) &&
                                      currentAvatarUrl.isEmpty)
                                  ? const Icon(
                                      Icons.person,
                                      size: 50,
                                      color: AppColores.oscuro,
                                    )
                                  : null,
                            ),
                            Material(
                              color: AppColores.oscuro,
                              shape: const CircleBorder(),
                              elevation: 2,
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: (isSavingModal || isProcessingIsolate)
                                    ? null
                                    : mostrarOpcionesOrigen,
                                child: const Padding(
                                  padding: EdgeInsets.all(8.0),
                                  child: Icon(
                                    Icons.camera_alt_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isProcessingIsolate || estadoIsolate.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColores.suave,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColores.divisor),
                          ),
                          child: Column(
                            children: [
                              if (isProcessingIsolate) ...[
                                const LinearProgressIndicator(
                                  backgroundColor: AppColores.suave,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    AppColores.principal,
                                  ),
                                ),
                                const SizedBox(height: 6),
                              ],
                              Text(
                                estadoIsolate,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColores.texto,
                                  fontWeight: FontWeight.w500,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Center(
                        child: TextButton.icon(
                          onPressed: (isSavingModal || isProcessingIsolate)
                              ? null
                              : mostrarOpcionesOrigen,
                          icon: const Icon(
                            Icons.add_a_photo_outlined,
                            size: 16,
                          ),
                          label: const Text(
                            'Cambiar Foto',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Nombre
                      TextFormField(
                        controller: nameController,
                        decoration: InputDecoration(
                          labelText: 'Nombre completo',
                          prefixIcon: const Icon(Icons.person_outline_rounded),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadios.campo,
                            ),
                          ),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Ingresa tu nombre'
                            : null,
                      ),
                      const SizedBox(height: 12),

                      // Edad
                      DropdownButtonFormField<int>(
                        isExpanded: true,
                        dropdownColor: AppColores.tarjeta,
                        initialValue: selectedEdad,
                        decoration: InputDecoration(
                          labelText: 'Edad',
                          prefixIcon: const Icon(Icons.cake_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadios.campo,
                            ),
                          ),
                        ),
                        items: List.generate(84, (i) {
                          final e = 16 + i;
                          return DropdownMenuItem<int>(
                            value: e,
                            child: Text('$e años'),
                          );
                        }),
                        onChanged: (val) =>
                            setModalState(() => selectedEdad = val),
                      ),
                      const SizedBox(height: 12),

                      // Nivel de juego
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        dropdownColor: AppColores.tarjeta,
                        initialValue: selectedNivel,
                        decoration: InputDecoration(
                          labelText: 'Nivel / Estilo de Juego',
                          prefixIcon: const Icon(Icons.military_tech_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadios.campo,
                            ),
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Casual',
                            child: Text(
                              'Casual (Mesa distendida / Cocina)',
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Competitivo',
                            child: Text(
                              'Competitivo (Torneos / Tier 1)',
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Iniciación',
                            child: Text(
                              'Iniciación (Aprendiendo mecánicas)',
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                        ],
                        onChanged: (val) =>
                            setModalState(() => selectedNivel = val),
                      ),
                      const SizedBox(height: 12),

                      // Formatos preferidos
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColores.suave,
                          borderRadius: BorderRadius.circular(AppRadios.campo),
                          border: Border.all(color: AppColores.divisor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.style_outlined,
                                  size: 18,
                                  color: AppColores.oscuro,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Formatos favoritos de MTG',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: AppColores.texto,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: formatosDisponibles.map((f) {
                                final isSelected = selectedFormatos.contains(f);
                                return FilterChip(
                                  label: Text(
                                    f,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: isSelected
                                          ? Colors.white
                                          : AppColores.texto,
                                    ),
                                  ),
                                  selected: isSelected,
                                  selectedColor: AppColores.oscuro,
                                  checkmarkColor: Colors.white,
                                  backgroundColor: AppColores.fondo,
                                  side: BorderSide(
                                    color: isSelected
                                        ? AppColores.oscuro
                                        : AppColores.divisor,
                                  ),
                                  onSelected: (bool selected) {
                                    setModalState(() {
                                      if (selected) {
                                        selectedFormatos.add(f);
                                      } else {
                                        selectedFormatos.remove(f);
                                      }
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Biografía
                      TextFormField(
                        controller: bioController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: 'Biografía MTG / Comandantes',
                          alignLabelWithHint: true,
                          prefixIcon: const Icon(Icons.auto_stories_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadios.campo,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Geolocalización GPS
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColores.suave,
                          borderRadius: BorderRadius.circular(AppRadios.campo),
                          border: Border.all(color: AppColores.divisor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.location_on_rounded,
                                  color: AppColores.principal,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Ubicación actual (GPS)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: AppColores.texto,
                                    ),
                                  ),
                                ),
                                if (currentPosicion != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: MtgColores.verde.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Text(
                                      'Guardada',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: MtgColores.verde,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (currentPosicion != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8.0),
                                child: Text(
                                  'Lat: ${currentPosicion!.latitude.toStringAsFixed(4)}, '
                                  'Lng: ${currentPosicion!.longitude.toStringAsFixed(4)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColores.texto,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              )
                            else
                              const Padding(
                                padding: EdgeInsets.only(bottom: 8.0),
                                child: Text(
                                  'Sin ubicación registrada. Pulsa para capturar coordenadas GPS.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColores.textoSecundario,
                                  ),
                                ),
                              ),
                            OutlinedButton.icon(
                              onPressed: (isSavingModal || isLocating)
                                  ? null
                                  : () async {
                                      setModalState(() => isLocating = true);

                                      final resultado = await DataHolder
                                          .instance
                                          .locationAdmin
                                          .obtenerPosicionActual();

                                      setModalState(() {
                                        isLocating = false;
                                        if (resultado.isSuccess &&
                                            resultado.geoPoint != null) {
                                          currentPosicion = resultado.geoPoint;
                                          currentFechaPosicion =
                                              Timestamp.now();
                                        }
                                      });

                                      if (!modalContext.mounted) return;
                                      if (resultado.isSuccess) {
                                        ScaffoldMessenger.of(
                                          modalContext,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'GPS obtenido con éxito.',
                                            ),
                                            backgroundColor: Colors.green,
                                          ),
                                        );
                                      }
                                    },
                              icon: isLocating
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColores.principal,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.my_location_rounded,
                                      size: 16,
                                    ),
                              label: Text(
                                isLocating
                                    ? 'Obteniendo GPS...'
                                    : (currentPosicion == null
                                          ? 'Capturar ubicación actual'
                                          : 'Actualizar ubicación'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Botón: Guardar Cambios
                      FilledButton.icon(
                        onPressed: isSavingModal
                            ? null
                            : () async {
                                if (!formKey.currentState!.validate()) return;
                                setModalState(() => isSavingModal = true);

                                final nuevoNombre = nameController.text.trim();

                                try {
                                  if (uid.isNotEmpty) {
                                    if (nuevaImagenSeleccionada != null) {
                                      final urlSubida = await DataHolder
                                          .instance
                                          .storageAdmin
                                          .subirAvatar(
                                            nuevaImagenSeleccionada!,
                                            uid,
                                          );
                                      if (urlSubida.isNotEmpty) {
                                        currentAvatarUrl = urlSubida;
                                      }
                                    }

                                    final perfilMemoria =
                                        DataHolder.instance.perfilUsuario;
                                    perfilMemoria.name = nuevoNombre;
                                    perfilMemoria.edad = selectedEdad;
                                    perfilMemoria.urlAvatar = currentAvatarUrl;
                                    perfilMemoria.avatarBase64 =
                                        currentAvatarBase64;
                                    perfilMemoria.primerLogin = primerLogin;
                                    perfilMemoria.posicion = currentPosicion;
                                    perfilMemoria.fechaPosicion =
                                        currentFechaPosicion;
                                    perfilMemoria.conectado = true;
                                    perfilMemoria.biografiaMTG = bioController
                                        .text
                                        .trim();
                                    perfilMemoria.nivelJuego = selectedNivel;
                                    perfilMemoria.formatosPreferidos =
                                        selectedFormatos;

                                    final docRef = FirebaseFirestore.instance
                                        .collection("Perfiles")
                                        .doc(uid);
                                    final docSnap = await docRef.get();
                                    if (docSnap.exists) {
                                      await docRef.update(
                                        perfilMemoria.toFirestore(),
                                      );
                                    } else {
                                      await docRef.set(
                                        perfilMemoria.toFirestore(),
                                      );
                                    }

                                    await FirebaseAuth.instance.currentUser
                                        ?.updateDisplayName(nuevoNombre);
                                  }

                                  if (modalContext.mounted) {
                                    Navigator.pop(modalContext);
                                  }

                                  if (!mounted) return;
                                  setState(() {});
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Perfil actualizado correctamente',
                                      ),
                                      backgroundColor: Colors.green,
                                    ),
                                  );
                                } catch (e) {
                                  debugPrint("Error guardando perfil: $e");
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Error al actualizar perfil: $e',
                                      ),
                                      backgroundColor: Colors.redAccent,
                                    ),
                                  );
                                } finally {
                                  setModalState(() => isSavingModal = false);
                                }
                              },
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          backgroundColor: AppColores.oscuro,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadios.campo,
                            ),
                          ),
                        ),
                        icon: isSavingModal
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
                          isSavingModal ? 'Guardando...' : 'Guardar Cambios',
                          style: const TextStyle(fontSize: 15),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: isSavingModal
                            ? null
                            : () => _confirmarEliminarPerfil(uid),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                          side: const BorderSide(color: Colors.redAccent),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadios.campo,
                            ),
                          ),
                        ),
                        icon: const Icon(
                          Icons.delete_forever_rounded,
                          size: 20,
                        ),
                        label: const Text(
                          'Eliminar mi perfil y cuenta',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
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

  void _confirmarEliminarPerfil(String uid) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar perfil'),
        content: const Text(
          '¿Estás seguro de que deseas eliminar permanentemente tu perfil? '
          'Se borrarán tus datos en Cloud Firestore y se cerrará tu sesión.',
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
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              }
              try {
                await FirebaseFirestore.instance
                    .collection("Perfiles")
                    .doc(uid)
                    .delete();
                await DataHolder.instance.detenerPresencia();
                DataHolder.instance.clearData();
                await FirebaseAuth.instance.signOut();

                if (!mounted) return;
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  '/login',
                  (route) => false,
                );
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error al eliminar perfil: $e'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            },
            child: const Text('Eliminar definitivamente'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    DataHolder.instance.iBotBarIndex = 0;
    final User? firebaseUser = FirebaseAuth.instance.currentUser;
    final perfilMemoria = DataHolder.instance.perfilUsuario;

    final String userEmail =
        (perfilMemoria.email != null && perfilMemoria.email!.isNotEmpty)
        ? perfilMemoria.email!
        : (firebaseUser?.email ?? 'Invitado');

    final String userName =
        (perfilMemoria.name != null && perfilMemoria.name!.isNotEmpty)
        ? perfilMemoria.name!
        : (firebaseUser?.displayName ?? 'Usuario');

    final String? avatarUrl = perfilMemoria.urlAvatar;
    final String? avatarBase64 = perfilMemoria.avatarBase64;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Panel Principal'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Cerrar sesión',
            onPressed: () => _signOut(context),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '¡Hola, $userName! 👋',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: AppColores.principal,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Bienvenido a tu espacio personal',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColores.textoSecundario,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Tarjeta visual con los datos del perfil y botón Editar en esquina superior derecha
              Card(
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: SizedBox(
                        width: double.infinity,
                        child: Column(
                          children: [
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColores.principal,
                                  width: 2.5,
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 46,
                                backgroundColor: AppColores.suave,
                                backgroundImage:
                                    (avatarBase64 != null &&
                                        avatarBase64.isNotEmpty)
                                    ? MemoryImage(base64Decode(avatarBase64))
                                    : ((avatarUrl != null &&
                                              avatarUrl.isNotEmpty)
                                          ? NetworkImage(avatarUrl)
                                                as ImageProvider
                                          : null),
                                onBackgroundImageError:
                                    (avatarUrl != null && avatarUrl.isNotEmpty)
                                    ? (exception, stackTrace) {
                                        debugPrint(
                                          "Aviso Web/CORS: No se pudo cargar el avatar: $exception",
                                        );
                                      }
                                    : null,
                                child:
                                    ((avatarBase64 == null ||
                                            avatarBase64.isEmpty) &&
                                        (avatarUrl == null ||
                                            avatarUrl.isEmpty))
                                    ? const Icon(
                                        Icons.person_rounded,
                                        size: 48,
                                        color: AppColores.oscuro,
                                      )
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              userName,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: AppColores.texto,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.email_outlined,
                                  size: 15,
                                  color: AppColores.textoSecundario,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    userEmail,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColores.textoSecundario,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            if (perfilMemoria.edad != null ||
                                perfilMemoria.nivelJuego != null ||
                                perfilMemoria.posicion != null) ...[
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                alignment: WrapAlignment.center,
                                children: [
                                  if (perfilMemoria.edad != null)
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
                                            '${perfilMemoria.edad} años',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColores.texto,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (perfilMemoria.nivelJuego != null &&
                                      perfilMemoria.nivelJuego!.isNotEmpty)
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
                                            perfilMemoria.nivelJuego!,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColores.dorado,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (perfilMemoria.posicion != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColores.suave,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: AppColores.divisor,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.location_on_rounded,
                                            size: 14,
                                            color: AppColores.principal,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '${perfilMemoria.posicion!.latitude.toStringAsFixed(2)}°, ${perfilMemoria.posicion!.longitude.toStringAsFixed(2)}°',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColores.principal,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ],
                            if (perfilMemoria.biografiaMTG != null &&
                                perfilMemoria.biografiaMTG!.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text(
                                perfilMemoria.biografiaMTG!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColores.textoSecundario,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    // Botón Editar perfil en la esquina superior derecha de la tarjeta
                    Positioned(
                      top: 8,
                      right: 8,
                      child: OutlinedButton.icon(
                        onPressed: _mostrarModalEdicionPerfil,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColores.principal,
                          backgroundColor: AppColores.suave,
                          side: const BorderSide(color: AppColores.principal),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 15),
                        label: const Text(
                          'Editar perfil',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Banner / Botón de Mazos MTG
              Card(
                color: AppColores.suave,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadios.campo),
                  side: const BorderSide(color: AppColores.divisor),
                ),
                child: ListTile(
                  leading: const Icon(
                    Icons.style_outlined,
                    color: AppColores.principal,
                    size: 28,
                  ),
                  title: const Text(
                    'Biblioteca de Mazos MTG',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColores.texto,
                    ),
                  ),
                  subtitle: const Text(
                    'Gestiona tus barajas clasificadas por formatos',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                  ),
                  onTap: () {
                    Navigator.pushNamed(context, '/mazos');
                  },
                ),
              ),
              const SizedBox(height: 20),

              const Text('ACCESOS RÁPIDOS', style: AppTextos.seccion),
              const SizedBox(height: 10),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pushNamed(context, '/edit_profile');
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        foregroundColor: AppColores.texto,
                        side: const BorderSide(color: AppColores.divisor),
                        backgroundColor: AppColores.tarjeta,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadios.campo),
                        ),
                      ),
                      icon: const Icon(Icons.groups_outlined, size: 18),
                      label: const Text('Mesas MTG'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pushNamed(context, '/mapa');
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        foregroundColor: AppColores.principal,
                        side: const BorderSide(color: AppColores.principal),
                        backgroundColor: AppColores.suave,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadios.campo),
                        ),
                      ),
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: const Text('Mapa'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pushNamed(context, '/conversaciones');
                      },
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: AppColores.oscuro,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadios.campo),
                        ),
                      ),
                      icon: const Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 18,
                      ),
                      label: const Text('Chats'),
                    ),
                  ),
                ],
              ),
            ],
          ),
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
