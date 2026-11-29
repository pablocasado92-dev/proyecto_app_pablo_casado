import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../admins/device_admin.dart';
import '../admins/firebase_admin.dart';
import '../admins/location_admin.dart';
import '../admins/queries_admin.dart';
import '../admins/scryfall_admin.dart';
import '../admins/storage_admin.dart';
import '../fb_objects/conversacion.dart';
import '../fb_objects/mensaje.dart';
import '../fb_objects/partida.dart';
import '../fb_objects/perfil.dart';

export '../admins/location_admin.dart';
export '../admins/queries_admin.dart';
export '../admins/scryfall_admin.dart';
export '../fb_objects/carta_scryfall.dart';
export '../fb_objects/conversacion.dart';
export '../fb_objects/mensaje.dart';
export '../fb_objects/partida.dart';
export '../fb_objects/perfil.dart';

/// ============================================================================
/// ESTADO COMPARTIDO DE LA APLICACIÓN (DataHolder)
/// ============================================================================
/// Almacén global de datos de la app (patrón Singleton).
/// Mantiene en memoria el perfil del usuario, mensajes seleccionados,
/// contacto del chat activo, administradores auxiliares y estado de navegación.
class DataHolder {
  /// Instancias de administradores auxiliares (inicializados perezosamente)
  StorageAdmin? _storageAdmin;
  StorageAdmin get storageAdmin => _storageAdmin ??= StorageAdmin();

  FirebaseAdmin? _firebaseAdmin;
  FirebaseAdmin get firebaseAdmin => _firebaseAdmin ??= FirebaseAdmin();

  LocationAdmin? _locationAdmin;
  LocationAdmin get locationAdmin => _locationAdmin ??= LocationAdmin();

  QueriesAdmin? _queriesAdmin;
  QueriesAdmin get queriesAdmin => _queriesAdmin ??= QueriesAdmin();

  ScryfallAdmin? _scryfallAdmin;
  ScryfallAdmin get scryfallAdmin => _scryfallAdmin ??= ScryfallAdmin();

  DeviceAdmin? deviceAdmin;

  /// Acceso a Cloud Firestore
  FirebaseFirestore? _db;
  FirebaseFirestore get db => _db ??= FirebaseFirestore.instance;

  /// Constructor privado para el patrón Singleton
  DataHolder._internal();

  /// Instancia única accesible globalmente
  static final DataHolder instance = DataHolder._internal();

  /// Factory constructor para poder instanciar con `DataHolder()` o `DataHolder.instance`
  factory DataHolder() => instance;

  // ==========================================================================
  // DATOS DEL USUARIO Y DE LA APLICACIÓN
  // ==========================================================================

  Perfil? _perfilUsuario;

  /// Perfil completo del usuario con sesión iniciada
  Perfil get perfilUsuario => _perfilUsuario ??= Perfil(
    uid: FirebaseAuth.instance.currentUser?.uid ?? "",
    name: FirebaseAuth.instance.currentUser?.displayName ?? "Usuario",
  );

  set perfilUsuario(Perfil p) => _perfilUsuario = p;

  /// Mensaje actualmente seleccionado
  Mensaje? mensajeSeleccionado;

  /// Contacto (UID o Email) con el que se está chateando en privado en ChatScreen
  String? contactoChatSeleccionado;

  /// Perfil de contacto seleccionado para inspeccionar su ficha y biblioteca
  Perfil? perfilContactoSeleccionado;

  /// Partida activa cuyo chat grupal de mesa se está visualizando
  Partida? partidaChatSeleccionada;

  /// Variables de compatibilidad
  String userEmail = '';
  String userName = '';

  /// Cachés en memoria para no consultar Firestore repetidamente
  final Map<String, String> _userEmailCache = {};
  final Map<String, String> _userNameCache = {};
  final Map<String, String> _emailToUidCache = {};

  /// Obtiene de forma síncrona el correo si ya está en caché
  String getEmailCached(String uid) => _userEmailCache[uid] ?? '';

  /// Obtiene de forma síncrona el UID si ya está en caché
  String getUidCached(String email) =>
      _emailToUidCache[email.trim().toLowerCase()] ?? '';

  /// Resuelve un identificador (Email o UID) devolviendo siempre el UID canónico
  Future<String> resolverContactoUid(String? uidOrEmail) async {
    if (uidOrEmail == null || uidOrEmail.trim().isEmpty) return '';
    final String clean = uidOrEmail.trim();
    final String cleanLower = clean.toLowerCase();

    // Si no contiene '@', ya es un UID directo
    if (!cleanLower.contains('@')) {
      return clean;
    }

    // Si es un email y ya está en caché
    if (_emailToUidCache.containsKey(cleanLower)) {
      return _emailToUidCache[cleanLower]!;
    }

    try {
      // Buscar en Firestore el perfil cuyo campo email coincida
      final query = await db
          .collection("Perfiles")
          .where("email", isEqualTo: cleanLower)
          .limit(1)
          .get();

      if (query.docs.isNotEmpty) {
        final String resolvedUid = query.docs.first.id;
        _emailToUidCache[cleanLower] = resolvedUid;
        _userEmailCache[resolvedUid] = cleanLower;
        final docData = query.docs.first.data();
        if (docData['name'] != null) {
          _userNameCache[resolvedUid] = docData['name'] as String;
        }
        return resolvedUid;
      }
    } catch (e) {
      debugPrint("Error resolviendo UID para email $cleanLower: $e");
    }

    return clean;
  }

  /// Referencia tipada con `.withConverter<Perfil>` para lecturas seguras de perfiles
  CollectionReference<Perfil> get _perfilesRef => db
      .collection("Perfiles")
      .withConverter<Perfil>(
        fromFirestore: Perfil.fromFirestore,
        toFirestore: (Perfil p, _) => p.toFirestore(),
      );

  /// Obtiene el correo electrónico asociado a un UID consultando la colección "Perfiles"
  Future<String> getEmailByUid(String? uid) async {
    if (uid == null || uid.isEmpty) return 'Anónimo';
    if (uid.contains('@')) {
      return uid; // Si el campo ya contiene un correo directo
    }

    if (_userEmailCache.containsKey(uid)) {
      return _userEmailCache[uid]!;
    }

    try {
      final doc = await _perfilesRef.doc(uid).get();
      final perfil = doc.data();
      if (doc.exists && perfil != null) {
        final String emailEncontrado = (perfil.email ?? '').isNotEmpty
            ? perfil.email!
            : (perfil.name ?? uid);
        _userEmailCache[uid] = emailEncontrado;
        if (emailEncontrado.contains('@')) {
          _emailToUidCache[emailEncontrado.trim().toLowerCase()] = uid;
        }
        return emailEncontrado;
      }
    } catch (e) {
      debugPrint("Error buscando email para $uid: $e");
    }

    _userEmailCache[uid] = uid;
    return uid;
  }

  /// Obtiene el NOMBRE del usuario asociado a un UID o Email consultando la colección "Perfiles"
  Future<String> getNombreByUid(String? uid) async {
    if (uid == null || uid.isEmpty) return 'Anónimo';

    if (_userNameCache.containsKey(uid)) {
      return _userNameCache[uid]!;
    }

    try {
      if (uid.contains('@')) {
        // Buscar perfil por correo electrónico en Firestore con conversor tipado
        final query = await _perfilesRef
            .where("email", isEqualTo: uid.trim().toLowerCase())
            .get();

        if (query.docs.isNotEmpty) {
          final String? nombre = query.docs.first.data().name;
          if (nombre != null && nombre.isNotEmpty) {
            _userNameCache[uid] = nombre;
            return nombre;
          }
        }
        _userNameCache[uid] = uid;
        return uid;
      }

      final doc = await _perfilesRef.doc(uid).get();
      final perfil = doc.data();
      if (doc.exists && perfil != null) {
        final String nombreEncontrado = (perfil.name ?? '').isNotEmpty
            ? perfil.name!
            : (perfil.email ?? uid);
        _userNameCache[uid] = nombreEncontrado;
        return nombreEncontrado;
      }
    } catch (e) {
      debugPrint("Error buscando nombre para $uid: $e");
    }

    _userNameCache[uid] = uid;
    return uid;
  }

  /// Agrupa la lista de mensajes en conversaciones individuales por contacto y las ordena por fecha más reciente
  List<Conversacion> getConversaciones() {
    final Map<String, List<Mensaje>> grupos = {};
    final String myUidClean = perfilUsuario.uid.trim().toLowerCase();
    final String myEmailClean =
        (FirebaseAuth.instance.currentUser?.email ?? userEmail)
            .trim()
            .toLowerCase();

    for (Mensaje m in perfilUsuario.mensajes) {
      if (m.esDePartida) continue;
      final String rem = (m.remitenteUID ?? "").trim().toLowerCase();

      String rawContactoKey = "";
      if (rem == myUidClean ||
          (myEmailClean.isNotEmpty && rem == myEmailClean)) {
        rawContactoKey = (m.destinatarioUID ?? "").trim();
      } else {
        rawContactoKey = (m.remitenteUID ?? "").trim();
      }

      if (rawContactoKey.isEmpty) continue;

      // Normalizar la clave de contacto: si es un email que mapea a un UID conocido, unificarlo
      final String rawLower = rawContactoKey.toLowerCase();
      String contactoKey = rawContactoKey;
      if (rawLower.contains('@') && _emailToUidCache.containsKey(rawLower)) {
        contactoKey = _emailToUidCache[rawLower]!;
      }

      if (!grupos.containsKey(contactoKey)) {
        grupos[contactoKey] = [];
      }
      grupos[contactoKey]!.add(m);
    }

    final List<Conversacion> lista = [];

    grupos.forEach((contactoKey, msgs) {
      msgs.sort((a, b) {
        final aF = a.fecha?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bF = b.fecha?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0);
        return aF.compareTo(bF);
      });

      final int noLeidos = msgs.where((m) {
        if (m.leido) return false;
        final String dest = (m.destinatarioUID ?? "").trim().toLowerCase();
        final bool esParaMi =
            (myUidClean.isNotEmpty && dest == myUidClean) ||
            (myEmailClean.isNotEmpty && dest == myEmailClean);
        return esParaMi;
      }).length;

      lista.add(
        Conversacion(
          contactoUidOrEmail: contactoKey,
          ultimoMensaje: msgs.last,
          mensajesNoLeidos: noLeidos,
          mensajes: msgs,
        ),
      );
    });

    // Ordenar conversaciones cronológicamente: la que recibió/envió el mensaje más reciente aparece la primera
    lista.sort((a, b) {
      final aF =
          a.ultimoMensaje.fecha?.toDate() ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final bF =
          b.ultimoMensaje.fecha?.toDate() ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return bF.compareTo(aF); // Descendente (más reciente primero)
    });

    return lista;
  }

  // ==========================================================================
  // ESTADO COMPARTIDO DE LA BARRA INFERIOR (BottomBar Badges & Navigation)
  // ==========================================================================

  /// Indica si se muestra el punto en la pestaña de Notificaciones
  bool blNotificacionesBadge = true;

  /// Texto del número de mensajes no leídos para el badge
  String sMessagesBadgeText = "";

  /// Índice de la pestaña activa en la barra de navegación
  int iBotBarIndex = 0;

  /// Inicializa la instancia del DeviceAdmin con el contexto actual
  void initDeviceAdmin(BuildContext context) {
    deviceAdmin = DeviceAdmin(context);
  }

  /// Indica si hay al menos un mensaje recibido sin leer en las conversaciones
  bool tieneMensajesSinLeer() {
    final String myUidClean = perfilUsuario.uid.trim().toLowerCase();
    final String myEmailClean =
        (FirebaseAuth.instance.currentUser?.email ?? userEmail)
            .trim()
            .toLowerCase();

    for (Mensaje m in perfilUsuario.mensajes) {
      if (m.esDePartida) continue;
      if (!m.leido) {
        final String dest = (m.destinatarioUID ?? "").trim().toLowerCase();
        if ((myUidClean.isNotEmpty && dest == myUidClean) ||
            (myEmailClean.isNotEmpty && dest == myEmailClean)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Descarga el perfil del usuario en Firestore y actualiza los badges de mensajes
  Future<Perfil> descargarPerfil() async {
    perfilUsuario = await firebaseAdmin.descargarPerfil();
    if (FirebaseAuth.instance.currentUser != null) {
      perfilUsuario.conectado = true;
    }

    int numNoLeido = 0;
    for (Mensaje m in perfilUsuario.mensajes) {
      if (!m.leido) numNoLeido++;
    }

    sMessagesBadgeText = numNoLeido > 0 ? numNoLeido.toString() : "";
    return perfilUsuario;
  }

  // ==========================================================================
  // BLOQUE 5: ACTUALIZACIÓN DE POSICIÓN GEOGRÁFICA EN FIRESTORE
  // ==========================================================================

  /// Actualiza la posición geográfica del usuario actual en Firestore y memoria
  Future<void> actualizarPosicionUsuario(GeoPoint nuevaPosicion) async {
    final uid = perfilUsuario.uid.isNotEmpty
        ? perfilUsuario.uid
        : FirebaseAuth.instance.currentUser?.uid;

    final ahora = Timestamp.now();
    perfilUsuario.posicion = nuevaPosicion;
    perfilUsuario.fechaPosicion = ahora;

    if (uid != null && uid.isNotEmpty) {
      try {
        await db.collection("Perfiles").doc(uid).set({
          "posicion": nuevaPosicion,
          "fechaPosicion": ahora,
        }, SetOptions(merge: true));
        debugPrint(
          "Ubicación guardada en Firestore para $uid: (${nuevaPosicion.latitude}, ${nuevaPosicion.longitude})",
        );
      } catch (e) {
        debugPrint("Error guardando ubicación en Firestore: $e");
        rethrow;
      }
    }
  }

  // ==========================================================================
  // GESTIÓN DE PRESENCIA Y ESTADO DE CONEXIÓN (Heartbeat / TTL)
  // ==========================================================================
  Timer? _heartbeatTimer;

  /// Actualiza en Firestore la bandera 'conectado' y el timestamp 'ultimaConexion',
  /// manteniendo siempre sincronizado el perfil en memoria local.
  Future<void> actualizarEstadoConexion(bool online) async {
    _perfilUsuario?.conectado = online;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      try {
        await db.collection("Perfiles").doc(uid).set({
          "conectado": online,
          "ultimaConexion": FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint("Error actualizando estado de conexión: $e");
      }
    }
  }

  /// Inicia el ciclo periódico de latido (heartbeat).
  /// Se ejecuta cada 2 minutos actualizando 'ultimaConexion' en Firestore
  /// mientras el usuario mantenga la aplicación abierta.
  void iniciarPresencia() {
    _heartbeatTimer?.cancel();
    actualizarEstadoConexion(true);

    _heartbeatTimer = Timer.periodic(const Duration(minutes: 2), (_) {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && uid.isNotEmpty) {
        actualizarEstadoConexion(true);
      } else {
        _heartbeatTimer?.cancel();
      }
    });
  }

  /// Detiene el latido y marca al usuario como desconectado en Firestore.
  Future<void> detenerPresencia() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    await actualizarEstadoConexion(false);
  }

  /// BLOQUE 4: Limpia los datos de sesión almacenados y cancela las suscripciones
  /// activas a Firestore cuando el usuario cierra sesión.
  void clearData() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _perfilUsuario?.dispose(); // Cancela el StreamSubscription de mensajes
    userEmail = '';
    userName = '';
    _perfilUsuario = null;
    mensajeSeleccionado = null;
    contactoChatSeleccionado = null;
    perfilContactoSeleccionado = null;
    partidaChatSeleccionada = null;
    sMessagesBadgeText = "";
    blNotificacionesBadge = true;
    iBotBarIndex = 0;
    _userEmailCache.clear();
    _userNameCache.clear();
    _scryfallAdmin?.limpiarCaches();
  }
}

/// Instancia global de acceso directo para el proyecto
final DataHolder dataHolder = DataHolder.instance;
