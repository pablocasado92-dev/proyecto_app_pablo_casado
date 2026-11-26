// =====================================================================
// mensaje.dart — MODELO DE DATOS DE UN MENSAJE (CON CONVERSOR TIPADO)
// ---------------------------------------------------------------------
// Representa un documento de la colección "Mensajes" en Cloud Firestore:
//   Mensajes/{uidMensaje} -> { cuerpo, destinatarioUID, remitenteUID, fecha, leido }
// Incluye los métodos fromFirestore y toFirestore para trabajar con
// conversión tipada (.withConverter<Mensaje>) en lugar de mapas sueltos.
// =====================================================================
import 'package:cloud_firestore/cloud_firestore.dart';

/// Clase modelo que representa un mensaje individual de chat (no es un widget).
class Mensaje {
  /// Instancia de Cloud Firestore (acceso perezoso para pruebas unitarias deterministas).
  FirebaseFirestore get db => FirebaseFirestore.instance;

  /// Identificador único (ID) del documento en la colección "Mensajes".
  String? uid;

  /// Contenido de texto del mensaje.
  String? cuerpo;

  /// UID o correo electrónico del usuario que recibe el mensaje.
  String? destinatarioUID;

  /// UID o correo electrónico del usuario que envía el mensaje.
  String? remitenteUID;

  /// Marca de tiempo (Timestamp) del envío del mensaje.
  Timestamp? fecha;

  /// Indica si el destinatario ya ha leído el mensaje.
  bool leido = false;

  /// Identificador opcional de la conversación o mesa de juego grupal
  String? conversacionId;

  /// Lista de UIDs de los usuarios que han leído el mensaje (para soporte grupal)
  List<String> leidoPor = <String>[];

  /// Indica si el mensaje pertenece al chat grupal de una mesa/partida
  bool get esDePartida =>
      conversacionId != null && conversacionId!.trim().isNotEmpty;

  /// Constructor para inicializar un mensaje nuevo en memoria antes de enviarlo.
  Mensaje.initCampos(
    this.uid,
    this.cuerpo,
    this.destinatarioUID,
    this.remitenteUID,
    this.fecha, {
    this.leido = false,
    this.conversacionId,
    List<String>? leidoPor,
  }) {
    if (leidoPor != null) this.leidoPor = leidoPor;
  }

  /// Constructor a partir de un ID y un mapa de datos de Firestore.
  Mensaje(this.uid, Map<String, dynamic> fila) {
    cuerpo = fila["cuerpo"] as String? ?? "";
    destinatarioUID = fila["destinatarioUID"] as String? ?? "";
    remitenteUID = fila["remitenteUID"] as String? ?? "";
    fecha = (fila["fecha"] as Timestamp?) ?? (fila["enviado"] as Timestamp?);
    leido = fila["leido"] as bool? ?? false;
    conversacionId = fila["conversacionId"] as String?;
    leidoPor =
        (fila["leidoPor"] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        <String>[];
  }

  /// Conversor tipado (fromFirestore): transforma un DocumentSnapshot de Firestore
  /// directamente en una instancia tipada de la clase [Mensaje].
  factory Mensaje.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? options,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    return Mensaje(snapshot.id, data);
  }

  /// Conversor tipado (toFirestore): transforma el objeto [Mensaje] en un Map
  /// clave-valor listo para guardarse en Cloud Firestore.
  Map<String, dynamic> toFirestore() {
    return {
      if (cuerpo != null) "cuerpo": cuerpo,
      if (destinatarioUID != null) "destinatarioUID": destinatarioUID,
      if (remitenteUID != null) "remitenteUID": remitenteUID,
      if (fecha != null) "fecha": fecha,
      "leido": leido,
      if (conversacionId != null) "conversacionId": conversacionId,
      if (leidoPor.isNotEmpty) "leidoPor": leidoPor,
    };
  }

  /// Actualiza este mensaje en Firestore utilizando conversión tipada (.withConverter).
  Future<void> update() async {
    if (uid != null && uid!.isNotEmpty) {
      final docRef = db
          .collection("Mensajes")
          .doc(uid)
          .withConverter<Mensaje>(
            fromFirestore: Mensaje.fromFirestore,
            toFirestore: (Mensaje m, _) => m.toFirestore(),
          );
      await docRef.set(this, SetOptions(merge: true));
    }
  }
}
