# proyecto_app_pablo_casado — Entrega PMDM / AD / PSP (App MTG)

Aplicación multiplataforma (**Android y Web**) desarrollada en **Flutter** e integrada con **Google Firebase (Authentication, Cloud Firestore, Storage y Hosting)** para la comunidad de **Magic: The Gathering (MTG)** en los módulos de **2º DAM (0489 PMDM · 0486 AD · 0490 PSP)**.

> 🌐 **Aplicación Web desplegada en Firebase Hosting (Multi-site):**  
> **[https://mtg-pablo-casado.web.app](https://mtg-pablo-casado.web.app)** *(configurada con sitio dedicado `"site": "mtg-pablo-casado"` en `firebase.json` dentro del proyecto `testdb-3b42e`, sin interferir con el sitio por defecto).*

---

## 🚀 1. Guía de Arranque en un Equipo Limpio

Sigue estos pasos en orden para clonar, configurar y poner en marcha el proyecto desde cero en cualquier ordenador sin configuraciones previas.

### 1.1. Prerrequisitos del Sistema
1. **Flutter SDK** (versión `^3.13.4` o superior, con Dart incluido).
2. **Git** instalado en el sistema.
3. **Android Studio** (con Android SDK y un emulador AVD creado) y/o **Google Chrome** (para ejecución en navegador web).
4. **Node.js** (opcional pero recomendado para instalar Firebase CLI y FlutterFire CLI).

### 1.2. Comprobar el Entorno
Abre una terminal y verifica que Flutter reconoce el SDK, el emulador Android y el navegador:
```bash
flutter doctor
```

### 1.3. Clonar el Repositorio e Instalar Dependencias
> **Nota importante:** El nombre real de la carpeta al clonar desde GitHub es `proyecto_app_pablo_casado`.
```bash
git clone https://github.com/pablocasado92-dev/proyecto_app_pablo_casado.git
cd proyecto_app_pablo_casado
flutter pub get
```

### 1.4. Configuración de Firebase en un Equipo Limpio (Paso Requerido)
Por seguridad y buenas prácticas, los ficheros con credenciales nativas (`lib/firebase_options.dart` y `android/app/google-services.json`) están excluidos en `.gitignore` y **no se suben al repositorio**.

Sin el archivo `lib/firebase_options.dart`, la aplicación **no compilará**, ya que `lib/main.dart` invoca:
```dart
await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
```

Para generar los ficheros necesarios en un equipo limpio, dispones de dos métodos:

#### Opción A (Recomendada y Automática): Con FlutterFire CLI
1. Instala Firebase CLI (si no lo tienes instalado) e inicia sesión:
   ```bash
   npm install -g firebase-tools
   firebase login
   ```
2. Activa la herramienta oficial FlutterFire CLI:
   ```bash
   dart pub global activate flutterfire_cli
   ```
3. Ejecuta la vinculación en la raíz del proyecto (`proyecto_app_pablo_casado`):
   ```bash
   flutterfire configure
   ```
   * Selecciona tu proyecto de Firebase en la lista interactiva (o crea uno nuevo).
   * Marca las plataformas objetivo (**android** y **web**).
   * **Resultado:** FlutterFire CLI generará automáticamente `lib/firebase_options.dart` con tus claves de proyecto y descargará/ubicará `android/app/google-services.json` en su carpeta correspondiente.

#### Opción B (Manual): Aportando los Ficheros Existentes
Si ya dispones de los archivos de configuración descargados de la Consola de Firebase:
1. Copia el archivo `firebase_options.dart` dentro de `lib/`:
   * Ruta destino: `lib/firebase_options.dart`
2. Copia el archivo `google-services.json` dentro de `android/app/`:
   * Ruta destino: `android/app/google-services.json`

---

### 1.5. Ejecutar la Aplicación
* **Para ejecutar en el Emulador Android:**
  1. Inicia tu emulador Android desde el *Device Manager* de Android Studio (o conecta un móvil físico por USB con depuración habilitada).
  2. Ejecuta:
     ```bash
     flutter run -d android
     ```
* **Para ejecutar en el Navegador Web (Chrome):**
  ```bash
  flutter run -d chrome
  ```

### 1.6. Comprobación de Análisis Estático y Tests Automatizados
Para verificar la ausencia de errores de compilación, linter y validar la lógica de negocio completa:
```bash
flutter analyze
flutter test
```

El proyecto cuenta con una suite completa de **29 pruebas unitarias automatizadas** distribuidas en 7 suites sin dependencias de emulador:
* `test/firestore_queries_test.dart`: Valida las consultas de Firestore (doble `where`, `orderBy` con `limit`, rango de fechas `Timestamp`, paginación con `startAfterDocument` y lógica de unión a mesas de juego MTG). *(0486 AD RA4.e · RA4.g)*.
* `test/distance_isolate_test.dart`: Valida el cálculo trigonométrico de Haversine y la ordenación de contactos por cercanía en segundo plano. *(0490 PSP RA2.c · 0489 PMDM RA2.k)*.
* `test/avatar_base64_test.dart`: Valida la compresión multihilo y la generación de miniaturas Base64 para carga instantánea offline. *(0490 PSP RA2.e)*.
* `test/location_test.dart`: Valida la encapsulación tipada de `LocationResult`, conversión a `GeoPoint`, control de timeouts y geocodificación Nominatim para mesas. *(0489 PMDM)*.
* `test/google_auth_test.dart`: Valida el flujo de datos del perfil autenticado con Google y la detección del `primerLogin`. *(0489 PMDM)*.
* `test/mtg_models_test.dart`: Valida la serialización de modelos MTG (`Perfil`, `Partida` con `direccion`, `Mazo`). *(0486 AD)*.
* `test/scryfall_ai2_test.dart`: Valida los 4 bloques de concurrencia de red con Scryfall (`Stopwatch` + `Isolate.run`, pool `K` con backoff, 100 ejecuciones sin duplicados y cola con prioridad anti-inanición). *(0490 PSP UT02 AI2)*.

---

## 🔐 2. Conexión con Firebase y Archivos de Configuración

La aplicación se inicializa en `lib/main.dart` mediante `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)` antes de arrancar `runApp()`.

### ¿Qué ficheros de configuración intervienen?
1. **`lib/firebase_options.dart`**: Archivo Dart generado automáticamente por **FlutterFire CLI** (`flutterfire configure`). Contiene las opciones multiplataforma (`DefaultFirebaseOptions`) necesarias para que tanto **Web** como **Android/iOS** identifiquen el proyecto de Firebase.
2. **`android/app/google-services.json`**: Archivo de configuración nativo exigido por el plugin de Gradle `com.google.gms.google-services` para compilar en Android.
3. **`ios/Runner/GoogleService-Info.plist`**: Archivo equivalente para compilaciones en iOS/macOS.
4. **`firebase.json` y `.firebaserc`**: Archivos de vinculación del proyecto con Firebase CLI y reglas de despliegue.

### ⚠️ ¿Qué ficheros NO se suben al repositorio (y por qué)?
En el archivo **`.gitignore`** están excluidos expresamente y desvinculados del historial (`git rm --cached`):
* `lib/firebase_options.dart`
* `android/app/google-services.json`
* `ios/Runner/GoogleService-Info.plist`
* `**/firebase_app_id_file.json`
* Claves privadas de cuentas de servicio (`*service-account*.json`, `*adminsdk*.json`) y archivos `.env`.

**Motivo:** Estos ficheros contienen identificadores nativos sensibles, claves de API y credenciales vinculadas a la infraestructura de Firebase. No subirlos a repositorios públicos evita fugas de credenciales y accesos no autorizados.

---

## 🏛️ 3. Estructura de Carpetas del Proyecto (`lib/`) y Justificación

El código fuente dentro de `lib/` está dividido siguiendo el principio de **Separación de Responsabilidades (SoC)**:

```text
lib/
├── views/             # 1. PANTALLAS (Capa de Presentación / UI)
│   ├── splash_screen.dart         # Pantalla inicial con imagen por URL y evaluación de sesión
│   ├── onboarding_screen.dart     # Carrusel de 3 pantallas deslizables temático MTG
│   ├── login_screen.dart          # Acceso con correo, contraseña y Google Sign-In
│   ├── register_screen.dart       # Registro en Auth + guardado de Perfil en Firestore
│   ├── home_view.dart             # Panel principal, edición de perfil y accesos directos
│   ├── edit_profile_view.dart     # Directorio de Mesas MTG con las 4 consultas Firestore + Isolate
│   ├── mapa_view.dart             # Mapa OpenStreetMap con marcadores exclusivos de mesas MTG
│   ├── conversaciones_view.dart   # Contactos (añadidos y cerca < 25 km persistente) + chats
│   ├── perfil_contacto_view.dart  # Ficha pública de contacto, mazos y acceso a chat 1 a 1
│   ├── chat_screen.dart           # Chat privado 1 a 1 en tiempo real
│   ├── chat_partida_view.dart     # Chat grupal de mesa / torneo MTG
│   ├── mazos_view.dart            # Biblioteca de mazos Firestore en GridView.builder (con alternador a lista)
│   ├── detalle_mazo_scryfall_view.dart # Galería visual del mazo con pool K y Scryfall
│   └── catalogo_scryfall_view.dart     # Explorador Scryfall (Stopwatch HTTP vs Isolate.run)
├── fb_objects/        # 2. MODELOS DE DATOS (Capa de Dominio / DTOs con withConverter)
│   ├── perfil.dart                # Modelo Perfil con presencia TTL, GPS, formatos MTG y bio
│   ├── mensaje.dart               # Modelo Mensaje con soporte privado 1 a 1 y grupal
│   ├── conversacion.dart          # Modelo agrupador de hilos 1 a 1 y playgroups
│   ├── partida.dart               # Modelo Partida (mesas/torneos con direccion y GeoPoint propio)
│   ├── mazo.dart                  # Modelo Mazo con parser de cartas de texto plano
│   └── carta_scryfall.dart        # Modelo CartaScryfall para la API pública de Scryfall
├── admins/            # 3. SERVICIOS (Capa de Acceso a Datos, Red y Dispositivo)
│   ├── firebase_admin.dart        # Servicio de autenticación con Google y perfil
│   ├── storage_admin.dart         # Compresión en Isolate (RootIsolateToken) y Firebase Storage
│   ├── location_admin.dart        # GPS geolocator, Nominatim e Isolate.spawn con SendPort/ReceivePort
│   ├── queries_admin.dart         # Consultas Firestore (.withConverter), runTransaction y sembrado MTG
│   ├── scryfall_admin.dart        # Cliente HTTP Scryfall (Isolate.run, pool K, coalescing y cola prioridad)
│   └── device_admin.dart          # Consulta de dimensiones y plataforma (Web/Android)
├── data/              # 4. ESTADO COMPARTIDO (Singleton)
│   └── data_holder.dart           # Almacén central en memoria, presencia heartbeat y limpieza de sesión
├── ins_lib/           # 5. COMPONENTES REUTILIZABLES Y SISTEMA DE DISEÑO
│   ├── bot_bars/ins_bot_bar_style1.dart # Barra inferior de 5 secciones con Badges
│   ├── widgets/miniatura_carta_scryfall.dart # Miniatura de comandante con deduplicación en vuelo
│   ├── widgets/selector_ubicacion_mapa.dart  # Selector de ubicación en mapa/dirección para mesas
│   ├── theme/app_theme.dart       # Tema global (AppTheme), paleta granate/borgoña y tipografía
│   └── theme/wubrg_badge_bar.dart # Indicadores de identidad de color MTG (WUBRG)
├── firebase_options.dart          # Configuración multiplataforma de Firebase (excluido en .gitignore)
└── main.dart                      # Punto de entrada, ciclo de vida de presencia y rutas nombradas
```

### ¿Por qué está dividido así?
1. **Mantenibilidad y Orden**: Si hay que cambiar el diseño visual de una pantalla (por ejemplo, mejorar los colores o formularios en `views/` e `ins_lib/theme/`), se hace sin tocar ni romper las consultas a Firebase.
2. **Desacoplamiento y Tipado Fuerte (`fb_objects/`)**: Al aislar los modelos (`Perfil`, `Mensaje`, `Conversacion`) con sus conversores `fromFirestore` y `toFirestore`, las pantallas trabajan con objetos Dart seguros (`perfil.name`, `mensaje.cuerpo`) en lugar de mapas sueltos (`Map<String, dynamic>`) propensos a errores de escritura en las claves.
3. **Reutilización (`admins/` y `data/`)**: Varias pantallas necesitan consultar Firestore o acceder al perfil activo. Centralizarlo en servicios (`FirebaseAdmin`, `StorageAdmin`, `DeviceAdmin`) y en el Singleton `DataHolder` evita duplicar código en cada widget.

---

## ✅ 4. Cumplimiento de los Criterios de la Entrega

### 4.1. Pantalla de Splash con Imagen por URL (`lib/views/splash_screen.dart`)
* Carga un GIF animado remoto mediante `Image.network(...)`.
* **Estado de carga (`loadingBuilder`)**: Mientras los paquetes de la imagen se descargan, muestra un `CircularProgressIndicator` centrado.
* **Estado de error (`errorBuilder`)**: Si no hay conexión a internet o el enlace falla, renderiza un icono de respaldo (`Icons.movie_creation_outlined`) junto al título de la aplicación, garantizando que **la pantalla nunca se quede en blanco**.

### 4.2. Onboarding de 3 Pantallas Deslizables (`lib/views/onboarding_screen.dart`)
* Implementado con un `PageView.builder` de 3 diapositivas con indicadores dinámicos, botón **"Siguiente / Comenzar"** y botón superior **"Saltar"**.
* **Flujo basado en el campo `primerLogin` de Firestore**: El Onboarding no depende de las preferencias locales del dispositivo, sino del estado del perfil del usuario en Firestore (`Perfiles/{uid}`).
  * Al registrarse o iniciar sesión por primera vez, el campo `primerLogin` del documento de perfil se establece a `true`.
  * La app redirige al **Onboarding justo antes de entrar a Home**.
  * Al completar o saltar el Onboarding, `OnboardingScreen` actualiza `primerLogin: false` en Firestore y en memoria, y navega directamente a la pantalla principal `/home`.
  * **Revisión y configuración desde el Perfil (`EditProfileView`)**: En el panel modal de edición de perfil, el usuario cuenta con un conmutador para activar/desactivar la bienvenida y un botón para volver a ver el Onboarding en cualquier momento.

### 4.3. Registro y Acceso con Tratamiento de Errores (`login_screen.dart` y `register_screen.dart`)
Ambos formularios validan los campos localmente (`Form` + `GlobalKey<FormState>`) y capturan las excepciones `FirebaseAuthException` mostrando un mensaje específico en un `SnackBar` para cada código de error:
* **En Registro (`register_screen.dart`)**:
  * `email-already-in-use` → *"Este correo electrónico ya está registrado."*
  * `weak-password` → *"La contraseña es demasiado débil."*
  * `invalid-email` → *"El formato del correo electrónico no es válido."*
* **En Inicio de Sesión (`login_screen.dart`)**:
  * `user-not-found` → *"No existe una cuenta con este correo electrónico."*
  * `wrong-password` → *"Contraseña incorrecta."*
  * `invalid-credential` → *"Credenciales incorrectas o usuario no encontrado."*
  * `invalid-email` → *"El formato del correo electrónico no es válido."*

### 4.4. Cerrar Sesión y Cancelación de Suscripciones (`dispose`)
* **Al destruir una pantalla (`dispose()`)**:
  * En `HomeView.dispose()`, `ConversacionesView.dispose()` y `ChatScreen.dispose()` se invoca `perfil.removeListener(...)` para desuscribir la pantalla de los eventos en tiempo real, y se liberan todos los `TextEditingController` y `ScrollController`.
* **Al cerrar sesión (`HomeView._signOut`)**:
  * Se invoca `DataHolder.instance.clearData()`, el cual llama a `_perfilUsuario?.dispose()`, ejecutando `_messagesSubscription?.cancel()` sobre el `StreamSubscription` de Firestore antes de hacer `FirebaseAuth.instance.signOut()` y redirigir a `/login` limpiando la pila de rutas (`Navigator.pushNamedAndRemoveUntil`).

### 4.5. Colecciones en Firestore y Conversión Tipada (`withConverter`)
La base de datos en Cloud Firestore cuenta con dos colecciones principales pobladas con documentos de prueba:
1. **`Perfiles`** (`Perfiles/{uid}`): Contiene los documentos de los usuarios registrados (`name`, `email`, `edad`, `urlAvatar`, `fechaRegistro`, `primerLogin`).
2. **`Mensajes`** (`Mensajes/{id}`): Contiene los documentos de contenido/mensajes listados en la aplicación (`cuerpo`, `remitenteUID`, `destinatarioUID`, `fecha`, `leido`).

**Uso de `.withConverter<T>`:**
Tanto `Perfil` (`lib/fb_objects/perfil.dart`) como `Mensaje` (`lib/fb_objects/mensaje.dart`) implementan sus constructores `factory ...fromFirestore(...)` y métodos `toFirestore()`. Las lecturas y escrituras en `FirebaseAdmin`, `Perfil`, `Mensaje`, `RegisterScreen` y `EditProfileView` encadenan `.withConverter<Perfil>(...)` y `.withConverter<Mensaje>(...)` para trabajar siempre con instancias tipadas y nunca con mapas sueltos.

### 4.6. Rutas Declaradas en `MaterialApp` y Paso de Parámetros
Todas las rutas están declaradas en la tabla `routes` de `MaterialApp` (`lib/main.dart`):
* `/`, `/splash`, `/onboarding`, `/login`, `/register`, `/home`, `/edit_profile`, `/perfiles`, `/conversaciones`, `/messages`, `/chat`.
* **Paso de parámetros por ruta nombrada**: Al pulsar sobre una conversación en `ConversacionesView` o sobre el botón *Chatear* de un perfil en la cuadrícula de `EditProfileView`, se navega usando:
  ```dart
  Navigator.pushNamed(context, '/chat', arguments: contactoUidOrEmail);
  ```
  Y en `ChatScreen.build()` se recupera el parámetro con:
  ```dart
  final String? argContacto = ModalRoute.of(context)?.settings.arguments as String?;
  ```

### 4.7. Barra Inferior de 5 Secciones (Lista, Cuadrícula sobre Firestore y Mapa con Estados de Carga, Vacío y Error)
El widget reutilizable `InsBotBarStyle1` conecta las 5 secciones principales de la aplicación:
1. **Principal (`/home` - `HomeView`)**: Panel de bienvenida con tarjeta resumen del usuario, edición de perfil (nombre, edad, avatar comprimido en Isolate, ubicación GPS, formatos MTG y conmutador de onboarding), y accesos directos.
2. **Mesas MTG (`/edit_profile` - `EditProfileView` — Sección en LISTA con Consultas Firestore)**:
   * Directorio de partidas y torneos MTG conectado a las **4 consultas avanzadas de `QueriesAdmin`** (`Commander Abiertas`, `Próximas Top 5`, `Esta Semana`, `Catálogo Paginado`) más el filtro geodésico `Cerca de mí` en `Isolate.spawn`.
   * Permite convocar nuevas mesas eligiendo ubicación independiente (por mapa interactivo `'/seleccionar_ubicacion'` o dirección con Nominatim), unirse mediante `runTransaction` y abrir el chat grupal de mesa (`'/chat_partida'`).
3. **Mapa Interactivo y Proximidad (`/mapa` - `MapaView` — Bloque 6)**:
   * Integración con `flutter_map` y OpenStreetMap mostrando exclusivamente las mesas/torneos activos (`Partida.posicion`), preservando la privacidad de los perfiles.
   * Pestaña «Cerca de mí» ordenada mediante **Isolate secundario (`Isolate.spawn` + `SendPort`/`ReceivePort`)** con barra de progreso porcentual real.
4. **Contactos (`/conversaciones` - `ConversacionesView` — Sección en LISTA en tiempo real)**:
   * Utiliza `ListView.builder` alimentado en tiempo real desde Firestore con dos filtros persistentes en `SharedPreferences`: **«Contactos añadidos»** y **«Gente cerca de mí (< 25 km)»**, además de badges de presencia (`estaEnLinea` con TTL) y mensajes no leídos.
   * Gestiona explícitamente el **estado de carga**, **estado de error** (con botón de reintento) y **estado vacío**.
5. **Mazos (`/mazos` - `MazosView` — Sección en CUADRÍCULA `GridView.builder` sobre colección Firestore)**:
   * Muestra los documentos de la colección `Mazos` de Cloud Firestore en una **cuadrícula adaptativa (`GridView.builder`)** con la miniatura del comandante/carta representativa, formato, conteo de cartas e identidad WUBRG, e incluye un botón en la barra superior para alternar entre cuadrícula y lista (persistido en `SharedPreferences`).
   * Gestiona explícitamente los estados de **carga, vacío y error** con reintento, y permite CRUD completo (con confirmación de borrado) además de abrir el detalle con Scryfall (`'/mazo_scryfall'`).

---

## 🎨 5. Sistema de Diseño y Tema Visual Aplicado (`AppTheme`)

Se ha centralizado la apariencia de la aplicación en `lib/ins_lib/theme/app_theme.dart` mediante la clase `AppTheme.tema`:
* Se aplica una **paleta elegante en tonos granate borgoña (`AppColores.oscuro`), granate vibrante (`AppColores.principal`) y fondo crema cálido (`AppColores.fondo`)**.
* Estilo unificado para `AppBar`, tarjetas (`CardThemeData` con bordes redondeados suaves), campos de texto rellenos (`InputDecorationTheme`) y botones (`ElevatedButtonThemeData`).

---

## 🧪 6. Tabla de Pruebas: Dispositivo Físico / Emulador Android vs Navegador Web (Chrome)

Se ha probado exhaustivamente la aplicación de extremo a extremo tanto en **Dispositivo Físico Android (Pixel 8 / API 37)** mediante automatización ADB como en **Navegador Web (Google Chrome / WebAssembly & CanvasKit)** tras la compilación de producción (`flutter build web`):

| Caso de Prueba | Qué se probó | Qué se esperaba | Qué pasó (Resultado) | Diferencias entre Android y Navegador Web |
| :--- | :--- | :--- | :--- | :--- |
| **1. Splash Screen (Con red)** | Carga del GIF remoto desde URL en `SplashScreen`. | Mostrar indicador de carga y luego renderizar el GIF animado durante 2.5 s antes de redirigir. | ✅ Correcto en ambas plataformas. | En Web la descarga tras la primera vez es casi instantánea por la caché del navegador; en Android se aprecia mejor el `loadingBuilder`. |
| **2. Splash Screen (Error de URL / Sin red)** | Simulación de fallo de carga de la imagen remota. | Que la app no quede en blanco y ejecute `errorBuilder` mostrando el icono alternativo. | ✅ Correcto. Se muestra el icono de respaldo. | Comportamiento visual idéntico en ambas plataformas. |
| **3. Onboarding y Persistencia** | Deslizar las 3 tarjetas, pulsar *Saltar* o *Comenzar*, y reiniciar la app. | Que la primera vez muestre el Onboarding y en siguientes logins lo omita leyendo `primerLogin`. | ✅ Correcto. Se actualiza la variable y no vuelve a salir al relogear. | Comportamiento idéntico en ambas plataformas, ya que el estado del campo `primerLogin` se sincroniza directamente en Cloud Firestore. |
| **4. Registro y Errores de Auth** | Registro con correo existente, contraseña de <6 caracteres y registro válido. | Mostrar `SnackBar` con el mensaje específico de cada error; con datos válidos, crear usuario y documento en `Perfiles`. | ✅ Correcto. Errores capturados y documento creado con `.withConverter<Perfil>`. | En Android se despliega automáticamente el teclado virtual ajustando el scroll (`SingleChildScrollView`); en Web se usa el teclado físico. |
| **5. Login con Credenciales** | Inicio de sesión con contraseña errónea y con credenciales válidas. | Mensaje de credenciales incorrectas en fallo; redirección a `/home` en acierto. | ✅ Correcto en ambas plataformas. | En Web el navegador ofrece autocompletar usuario/contraseña nativamente. |
| **6. Google Sign-In (Bloque 1)** | Inicio de sesión con cuenta de Google y creación automática de perfil. | Autenticación federada, lectura de credenciales y redirección a `/home` o `/onboarding`. | ✅ Correcto en ambas plataformas. | En Android utiliza el SDK nativo de Google Play Services; en Web lanza el popup seguro de `GoogleAuthProvider`. |
| **7. Geolocalización GPS (Bloque 5)** | Lectura de coordenadas actuales con `LocationAdmin` y timeout de 10s. | Obtener `GeoPoint`, mostrar chip en `HomeView` y persistir coordenadas en Firestore. | ✅ Correcto. Coordenadas reales detectadas (`40.58°, -3.29°`). | En Android usa el chip de hardware GPS; en Web utiliza la API de geolocalización HTML5 del navegador con diálogo de permiso. |
| **8. Filtro «Mis Contactos» (Bloque 2)** | Directorio en cuadrícula de perfiles con chat activo y estados de conexión. | Mostrar únicamente a los contactos agregados con badges reactivos (🟢 En línea / ⚪ Desconectado). | ✅ Correcto. Carga reactiva de perfiles y actualización en vivo. | En Android cuadrícula vertical de 2 columnas; en Web diseño responsivo horizontal adaptable al ancho de ventana. |
| **9. Filtro Geodésico «Descubrir < 25 km»** | Filtro de proximidad Haversine de usuarios no agregados. | Listar perfiles a $\le 25\text{ km}$ ordenados por cercanía con badge de distancia (`«A 3.4 km»`). | ✅ Correcto. Algoritmo probado en ambas plataformas. | Comportamiento lógico idéntico; en Web el cálculo matemático corre en microtareas y en Android en hilos nativos. |
| **10. Mapa con OpenStreetMap (Bloque 6)** | Mapa interactivo con `flutter_map` y marcadores geolocalizados. | Renderizar teselas OSM con `userAgentPackageName`, centrar en el usuario y marcar contactos con chat. | ✅ Correcto. Mapa navegable y fluido. | En Android se interactúa mediante gestos táctiles de pinza y arrastre; en Web mediante rueda del ratón y `MyCustomScrollBehavior`. |
| **11. Lista «Cerca de mí» en Isolate (Bloque 6)** | Ordenación trigonométrica de contactos por distancia en segundo plano. | Evitar congelación de la interfaz ejecutando la ordenación en Isolate secundario (`compute`). | ✅ Correcto. 100% de fluidez en la tasa de refresco. | En Android instancia un Isolate nativo en memoria aislada; en Web (`kIsWeb`) delega en microtareas asíncronas para respetar el bucle JS. |
| **12. Avatar con Isolate y Base64 (Bloque 4)** | Selección de foto de perfil con compresión y miniatura offline. | Generar miniatura Base64 instantánea y subir original a Firebase Storage. | ✅ Correcto en ambas plataformas. | En Android se accede a la cámara y galería nativa; en Web se despliega el selector de archivos del navegador (`HTMLInputElement`). |
| **13. Mensajería en Tiempo Real (Fase 1a / 1b)** | Lista de conversaciones y chat individual bidireccional. | Sincronización instantánea con `snapshots()`, formato de hora y confirmación de lectura. | ✅ Correcto en ambas plataformas. | En Web la URL de la barra de direcciones del navegador cambia reflejando la ruta nombrada (`/#/chat`). |
| **14. Borrado Seguro con Confirmación (Bloque 3)** | Pulsación prolongada (*long press*) sobre mensaje propio y borrado `delete()`. | Mostrar `AlertDialog` de confirmación destructiva; eliminar en Firestore si se confirma. | ✅ Correcto. Blindado por `firestore.rules`. | En Android se activa por pulsación táctil prolongada; en Web responde a clic sostenido del ratón. |
| **15. Cierre de Sesión y `dispose()`** | Cerrar sesión en `/home` y cambiar entre pantallas. | Cancelar listeners en `dispose()`, cancelar el `StreamSubscription` de Firestore y volver a `/login`. | ✅ Correcto. Sin errores de `setState() called after dispose()` ni fugas de memoria. | Comportamiento idéntico del ciclo de vida en ambas plataformas. |
| **16. Permiso de cámara / galería denegado** | Intentar cambiar la foto de perfil en `HomeView` denegando el permiso nativo de cámara o galería. | No bloquear ni cerrar la app; mostrar aviso claro en `SnackBar` y conservar el avatar previo sin corrupción. | ✅ Correcto. Excepción controlada en `HomeView` sin pantalla rota. | En Android muestra el diálogo nativo de permisos (y guía a Ajustes si se deniega permanentemente); en Web depende del permiso de cámara/selector de archivos del navegador. |
| **17. Permiso de ubicación denegado / GPS apagado** | Pulsar «Obtener ubicación actual» en `HomeView` tras denegar el permiso o desactivar el GPS. | Devolver `LocationResultStatus.permissionDenied` / `permissionDeniedForever` / `serviceDisabled` con mensaje claro sin congelar la UI. | ✅ Correcto. Se informa al usuario y puede seguir usando el mapa o fijar dirección manual en Mesas MTG. | En Android gestiona permisos del sistema (`ACCESS_FINE_LOCATION`) y abre Ajustes; en Web usa el permiso de geolocalización HTML5 del navegador. |
| **18. Uso sin conexión (Modo avión / Offline)** | Activar modo avión o desconectar red al abrir Mesas MTG, Mazos, Contactos, Mapa y Catálogo Scryfall. | Mostrar estados de error controlados con botón *Reintentar*, mantener renderizado instantáneo de `avatarBase64` en caché y aplicar backoff en Scryfall. | ✅ Correcto. Cero pantallas en blanco y recuperación automática al volver la red. | En Android Cloud Firestore mantiene caché persistente local en SQLite; en Web la persistencia offline depende de la sesión activa en memoria. |

---

## 🌐 7. Fase 1b — Bloque 1: Autenticación con Google (Google Sign-In)

En esta fase se añade la autenticación federada con Google, interoperable tanto en **Android** como en **Web**.

### 7.1. Características Implementadas
1. **Inicio de sesión nativo y Web (`lib/admins/firebase_admin.dart`)**:
   - En **Android/iOS**, utiliza el SDK nativo de Google Play Services mediante el paquete oficial `google_sign_in: ^6.2.2`.
   - En **Web**, lanza de forma segura el popup oficial de `GoogleAuthProvider` sin requerir bibliotecas JavaScript externas.
2. **Tratamiento silencioso y seguro de la cancelación (`RF-04`)**:
   - Si el usuario cierra el selector de cuentas de Google o cancela el modal, la función `iniciarSesionConGoogle()` retorna `null`. La pantalla de login desactiva el indicador de carga y no muestra mensajes de error molestos.
3. **Sincronización automática de perfil en Firestore (`RF-05`)**:
   - **Usuario nuevo**: Si el `uid` no existe en la colección `Perfiles`, se crea automáticamente su documento con el `name` (displayName), `email`, `urlAvatar` (photoURL) de Google y `primerLogin: false`.
   - **Usuario recurrente**: Si el perfil ya existe, se descargan sus datos respetando su información personalizada previa y actualizando su estado a `conectado: true`.
4. **Activación de Presencia y Navegación**:
   - Tras el acceso exitoso, se activa el servicio de presencia online (`DataHolder.instance.iniciarPresencia()`) y se redirige a `/home`.

### 7.2. Configuración Requerida en Firebase Console (Guía para Evaluación)
Para que Google Sign-In funcione correctamente al compilar y probar la aplicación:

#### 1. Habilitar el Proveedor en Firebase Console:
1. Ve a tu proyecto en [Firebase Console](https://console.firebase.google.com/).
2. Entra en **Authentication** ➔ pestaña **Sign-in method**.
3. Pulsa sobre **Google**, activa el interruptor de habilitación, selecciona el correo de soporte del proyecto y pulsa **Guardar**.

#### 2. Registrar la Huella Digital SHA-1 de Depuración (en Android):
En Android, Google Play Services valida la identidad de la aplicación mediante la huella digital del certificado de firma (`debug.keystore`).

Para obtener tu huella SHA-1 de depuración local:
* **En Windows (PowerShell / CMD):**
  ```powershell
  keytool -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android
  ```
* **En macOS / Linux (Terminal):**
  ```bash
  keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android
  ```
* **O mediante Gradle:**
  ```bash
  cd android
  ./gradlew signingReport
  ```

Una vez obtenida la huella (ejemplo: `AA:BB:CC:...:11:22`):
1. En Firebase Console, entra en **Configuración del proyecto** (icono de engranaje).
2. En la sección **Tus apps**, selecciona la aplicación de **Android**.
3. En el apartado **Huellas digitales de certificados SHA**, pulsa en **Añadir huella digital** y pega tu SHA-1.
4. Vuelve a descargar el archivo `google-services.json` actualizado y colócalo en `android/app/google-services.json`.

---

### 7.3. Arquitectura del Cliente OAuth 2.0 y Flujo Criptográfico
El inicio de sesión federado implementa el estándar **OAuth 2.0 / OpenID Connect** coordinado entre Google Play Services, Google Cloud Identity y Firebase Authentication:

```text
┌──────────────────────┐        ┌─────────────────────────┐        ┌──────────────────────────┐
│  Dispositivo Android │        │  Google Identity (APIs) │        │  Firebase Authentication │
└──────────┬───────────┘        └────────────┬────────────┘        └────────────┬─────────────┘
           │                                 │                                  │
           │ 1. Solicita Sign-In             │                                  │
           │ (Package + SHA-1 Cert)          │                                  │
           ├────────────────────────────────►│                                  │
           │                                 │                                  │
           │ 2. Valida Client ID Android     │                                  │
           │    y retorna idToken + authCode │                                  │
           │◄────────────────────────────────┤                                  │
           │                                                                    │
           │ 3. GoogleAuthProvider.credential(idToken, accessToken)             │
           │    FirebaseAuth.instance.signInWithCredential(...)                 │
           ├───────────────────────────────────────────────────────────────────►│
           │                                                                    │
           │ 4. Verifica firma asimétrica del token JWT, emite UID              │
           │    y credencial Firebase (request.auth)                            │
           │◄───────────────────────────────────────────────────────────────────┤
```

* **ID de Cliente Android (`client_type: 1` en `google-services.json`)**: Vinculado de forma unívoca a la combinación de `package_name` (`com.example.proyecto_app_pablo_casado`) y la huella digital **SHA-1** del keystore de firma. Google Play Services rechaza cualquier intento de suplantación si la firma no coincide exactamente.
* **ID de Cliente Web (`client_type: 3` en `google-services.json`)**: Utilizado por Firebase Auth como servidor de backend (*Audience*) para validar el `idToken` y generar la sesión de Firebase en el dispositivo.

---

### 7.4. Auditoría de Seguridad: Análisis del Historial Git y Ficheros de Configuración

#### ¿Por qué `google-services.json` y `firebase_options.dart` aparecían en commits antiguos?
Durante las fases tempranas del desarrollo inicial, estos ficheros fueron incluidos en los commits fundacionales para facilitar la compilación directa antes de la configuración formal de exclusiones del repositorio.

#### Análisis de Riesgo Técnico Real (Modelo de Seguridad de Firebase):
1. **Los ficheros cliente de Firebase no contienen secretos de backend**:
   - Según la [documentación oficial de seguridad de Google Firebase](https://firebase.google.com/docs/projects/learn-more#config-files):
     > *"El archivo de configuración de Firebase contiene identificadores no secretos que asocian tu aplicación con tu proyecto de Firebase. Las claves de API de Firebase no se utilizan para controlar el acceso a la base de datos o almacenamiento, sino para identificar tu proyecto en las APIs de Google."*
   - Cuando se compila un APK o se despliega una web, `google-services.json` y `firebase_options.dart` se empaquetan en el binario final y quedan expuestos públicamente por diseño en el dispositivo de cualquier usuario que descargue la app.
2. **El verdadero perímetro de seguridad: Reglas de Backend y Restricción de Claves**:
   - La seguridad de los datos **nunca** depende de ocultar el ID de proyecto o la clave de API cliente, sino de las **reglas de seguridad del servidor** (`firestore.rules` y `storage.rules`), las cuales se evalúan en la nube de Google y no pueden ser burladas por un cliente modificado.
   - Además, en **Google Cloud Console**, la clave de API está restringida por huella digital **SHA-1** y **Nombre de Paquete Android**, impidiendo que sea utilizada por aplicaciones externas no autorizadas.

#### Medidas de Remediación Aplicadas en el Proyecto:
1. **Exclusión estricta en `.gitignore`**: Los patrones `android/app/google-services.json`, `lib/firebase_options.dart` e `ios/Runner/GoogleService-Info.plist` están declarados en `.gitignore`.
2. **Desindexación de la rama de trabajo**: Se ejecutó `git rm --cached` para que los ficheros dejen de rastrearse en el árbol de trabajo actual.
3. **Procedimiento estándar de saneamiento en entornos de producción**: En caso de requerir un saneamiento histórico absoluto en producción empresarial, se aplica `git-filter-repo` (o *BFG Repo-Cleaner*) para reescribir el historial de commits y se regeneran las credenciales (*Rotate API Keys*) en Firebase Console.

---

## 📍 8. Fase 1b — Bloque 5: Dónde estoy (Geolocalización)

En este bloque se implementa el subsistema de geolocalización del usuario siguiendo las especificaciones académicas de la Fase 1b (`Fase1b_Fotos_posicion_y_consultas.pdf`). La funcionalidad permite obtener las coordenadas geográficas del dispositivo en tiempo real, almacenarlas de forma tipada en Firestore y presentarlas tanto en la tarjeta del perfil (`HomeView`) como en el modal de edición (`EditProfileView`).

### 8.1. Arquitectura y Componentes Implementados

```text
               ┌────────────────────────────────────────────────────────┐
               │         EditProfileView / HomeView (UI)                │
               └──────────────────────────┬─────────────────────────────┘
                                          │ solicita ubicación
                                          ▼
               ┌────────────────────────────────────────────────────────┐
               │    DataHolder.instance.obtenerPosicionActual()         │
               └──────────────────────────┬─────────────────────────────┘
                                          │ delega en
                                          ▼
               ┌────────────────────────────────────────────────────────┐
               │      LocationAdmin (Servicio Resiliente)               │
               │   - Chequeo de servicio GPS activo                     │
               │   - Solicitud de permisos Just-in-Time                 │
               │   - Timeout controlado de 10s (sin congelar UI)        │
               └──────────────────────────┬─────────────────────────────┘
                                          │ emite LocationResult
                                          ▼
┌─────────────────────────────────────────┴──────────────────────────────────────────┐
│  STATUS OK                                                STATUS ERROR             │
│  - GeoPoint(lat, lng)                                     - gpsDesactivado         │
│  - Guardado en Perfil Firestore                           - permisoDenegado        │
│  - Timestamp(fechaPosicion)                               - timeout (10s)          │
└────────────────────────────────────────────────────────────────────────────────────┘
```

1. **Servicio Resiliente (`lib/admins/location_admin.dart`)**:
   - Encapsula el paquete oficial `geolocator: ^13.0.2`.
   - Modela las respuestas a través de la clase tipada `LocationResult` con el enum `LocationResultStatus` (`exito`, `gpsDesactivado`, `permisoDenegado`, `permisoDenegadoPermanente`, `timeout`, `errorGeneral`).
   - Aplica un **timeout estricto de 10 segundos** (`LocationSettings(timeLimit: Duration(seconds: 10))`) para evitar bloqueos de la UI en interiores o zonas sin cobertura satelital.
2. **Modelo Firestore Tipado (`lib/fb_objects/perfil.dart`)**:
   - Campos `posicion` (`GeoPoint?`) y `fechaPosicion` (`Timestamp?`).
   - Integrados en `toFirestore()` y `fromFirestore()`, permitiendo queries geoespaciales y almacenamiento nativo de alta precisión con `.withConverter<Perfil>`.
3. **Persistencia y Estado Global (`lib/data/data_holder.dart`)**:
   - Método `actualizarPosicionUsuario(GeoPoint posicion)` que persiste inmediatamente en Firestore y sincroniza la instancia en memoria `perfilUsuario`.
4. **Permisos y Manifiesto de Android (`android/app/src/main/AndroidManifest.xml`)**:
   - Declarados `ACCESS_FINE_LOCATION` (GPS satelital) y `ACCESS_COARSE_LOCATION` (red celular/Wi-Fi).
   - Características de hardware marcadas como opcionales (`android.hardware.location.gps` y `android.hardware.location.network` con `required="false"`) para compatibilidad universal con dispositivos o tabletas sin chip GPS dedicado.

---

### 8.2. Comparativa Técnica: Tecnologías de Posicionamiento en Dispositivos Móviles

A continuación se detalla la comparativa técnica entre las tres tecnologías fundamentales de localización disponibles en Android y dispositivos móviles modernos:

#### 1. GPS (Global Positioning System / GNSS)
* **Principio de Funcionamiento**: El dispositivo móvil cuenta con un receptor de radiofrecuencia que capta las señales de tiempo y efemérides emitidas por constelaciones de satélites en órbita (GPS estadounidense, Galileo europeo, GLONASS ruso o BeiDou chino). Mediante trilateración de al menos 4 satélites visibles, el receptor calcula latitud, longitud, altitud y tiempo.
* **Precisión**: Es la tecnología de **mayor precisión métrica absoluta**, típicamente entre **1 y 5 metros** en condiciones de cielo despejado al aire libre.
* **Consumo de Batería**: **Muy elevado**. Mantener el chip GNSS activo requiere amplificar señales débiles de microondas y realizar constantes cálculos matemáticos de correlación y reloj, lo que agota la batería con rapidez si se usa de forma continua.
* **Limitaciones**: Sufre de "Time-To-First-Fix" (TTFF) elevado en frío (hasta 30-60 segundos) y es ineficaz en interiores de edificios, túneles o cañones urbanos densos debido al bloqueo físico de señales y rebotes multipath.
* **Casos de Uso Ideales**: Navegación giro a giro en carretera (Google Maps, Waze), aplicaciones de entrenamiento deportivo outdoor (Strava) y topografía de campo.

#### 2. Red Móvil y Wi-Fi (Cell Towers & Wi-Fi Triangulation)
* **Principio de Funcionamiento**: Utiliza bases de datos mundiales de antenas de telefonía móvil (Cell ID) y puntos de acceso Wi-Fi (BSSID / MAC). El dispositivo escanea los identificadores de radio y la intensidad de señal (RSSI) que percibe a su alrededor y consulta una base de datos local o en la nube para estimar su posición geográfica por triangulación y proximidad.
* **Precisión**: Media a baja. En entornos urbanos con alta densidad de antenas y redes Wi-Fi oscila entre **20 y 100 metros**. En áreas rurales sin Wi-Fi y con antenas de telefonía distantes, la precisión puede degradarse entre **500 metros y varios kilómetros**.
* **Consumo de Batería**: **Muy bajo / Casi despreciable**. El teléfono ya mantiene activas las radios celular y Wi-Fi para su conectividad ordinaria de datos, por lo que no se requiere encender ningún hardware adicional.
* **Ventajas**: Funciona de forma excelente en interiores de centros comerciales, oficinas y subterráneos, y la fijación de la posición es prácticamente instantánea (<1 segundo).
* **Casos de Uso Ideales**: Detección de ciudad para previsión meteorológica, adaptación de zona horaria e idioma, y etiquetado geotécnico aproximado cuando se prioriza la autonomía del dispositivo.

#### 3. Proveedor Combinado (Fused Location Provider - Google Play Services)
* **Principio de Funcionamiento**: Es una capa de abstracción algorítmica de software inteligente desarrollada por Google. Fusiona dinámicamente datos de múltiples sensores: satélites GNSS, antenas de telefonía, redes Wi-Fi, balizas Bluetooth de baja energía (BLE), acelerómetro, giroscopio y barómetro. Mediante filtrado de Kalman y reconocimiento de actividad (*Activity Recognition* — quieto, caminando, en coche, en bicicleta), adapta la fuente activa sin intervención manual del desarrollador.
* **Precisión**: **Óptima y adaptativa**, típicamente entre **5 y 15 metros**. Si el usuario entra a un edificio, el proveedor cambia suavemente a Wi-Fi sin perder la señal; si sale al exterior y empieza a desplazarse rápido, activa el GPS de forma dosificada.
* **Consumo de Batería**: **Equilibrado e inteligente**. Optimiza drásticamente el uso de energía respecto al GPS puro (ahorro estimado del 60% al 80%), evitando encender el chip GNSS si detecta que el usuario está estático en su escritorio.
* **Casos de Uso Ideales**: Es el estándar recomendado por Google para la inmensa mayoría de aplicaciones modernas: redes sociales, perfiles de usuario (como el presente proyecto), geocercas (*geofencing*), aplicaciones de entrega a domicilio y seguimiento de flotas equilibrado.

#### 📊 Tabla Comparativa Resumen

| Criterio / Parámetro | GPS Puro (GNSS) | Red (Antenas / Wi-Fi) | Proveedor Combinado (Fused Location) |
| :--- | :--- | :--- | :--- |
| **Precisión Típica** | 1 a 5 metros | 20 a 500+ metros | 5 a 15 metros (adaptativa) |
| **Consumo de Batería** | Muy alto (drena la batería) | Mínimo (reutiliza señales) | Equilibrado / Optimizado |
| **Tiempo de Respuesta (TTFF)** | Lento (15 - 45 segundos en frío) | Casi instantáneo (< 1 seg) | Rápido (< 2 segundos) |
| **Rendimiento en Interiores** | Muy deficiente o nulo | Excelente | Excelente (transición transparente) |
| **Dependencia de Hardware** | Requiere chip GNSS y vista al cielo | Requiere módulo de radio móvil/Wi-Fi | Requiere Google Play Services (en Android) |
| **Uso en este Proyecto** | Soportado para precisión fina | Soportado para modo ahorro | **Recomendado por defecto** mediante `geolocator` |

---

### 8.3. Guía de Prueba y Verificación del Bloque 5

#### Prueba en el Emulador de Android Studio:
1. Con el emulador Android en marcha, abre la barra de herramientas lateral del emulador y pulsa en los tres puntos (`...` - *Extended Controls*).
2. En la ventana emergente, selecciona la pestaña **Location**.
3. En los campos de coordenadas, introduce una ubicación de prueba (por ejemplo, Madrid: `Latitude: 40.4168`, `Longitude: -3.7038`).
4. Haz clic en el botón **Send** situado en la esquina inferior derecha para inyectar la posición mock en el sistema del emulador.
5. En la aplicación:
   * Pulsa en tu tarjeta de perfil en `HomeView` o accede a **Editar Perfil**.
   * Pulsa el botón **"Obtener mi ubicación actual"**.
   * Concede el permiso de ubicación en el diálogo nativo de Android ("Mientras la app esté en uso").
   * Verifica que se muestran los chips de latitud (`40.4168°`) y longitud (`-3.7038°`) con el estado "Ubicación actualizada con éxito".
   * Pulsa **"Guardar Cambios"** y comprueba que en `HomeView` aparece el badge con las coordenadas.

#### Prueba de Resiliencia ante Fallos (GPS Apagado):
1. Desliza hacia abajo la barra de notificaciones del emulador para abrir los ajustes rápidos de Android.
2. Desactiva el interruptor **Ubicación (Location)**.
3. En la aplicación, pulsa **"Obtener mi ubicación actual"**.
4. **Resultado Verificado**: La aplicación no se congela ni genera excepciones no controladas. Muestra un aviso en tono ámbar informando que el servicio de GPS está desactivado y solicita amablemente su activación.

---

## 📸 9. Fase 1b — Bloque 4: Cámara/Galería, Compresión en Isolate y Miniatura Base64

En este bloque se da respuesta a los criterios de evaluación de **0490 PSP** (concurrencia y programación multihilo), **0486 AD** (persistencia optimizada en base de datos documental) y **0489 PMDM** (manejo de sensores y contenidos multimedia).

### 9.1. Concurrencia y Hilos: ¿Qué va a un Isolate y qué no? (0490 PSP RA2.a, RA2.c, RA2.e)

En Flutter/Dart, todo el código se ejecuta por defecto en un único hilo denominado **UI Thread** (Event Loop principal). Si se ejecutan operaciones intensivas de CPU en este hilo (como decodificar matrices de píxeles, interpolar imágenes de alta resolución o comprimir a formato JPEG), el hilo se satura y no puede renderizar los fotogramas a 60 o 120 cuadros por segundo, provocando caídas de frames (*jank*) o congelando completamente la pantalla del usuario.

```text
  [Hilo Principal / UI Thread]                [Hilo Secundario / Isolate (PSP)]
   - Dibuja la UI a 60/120 fps                  - Memoria aislada independiente
   - Atiende toques y scroll del usuario        - Carga pesada de CPU (compresión JPEG)
   - Muestra LinearProgressIndicator            - Escala píxeles a máx 800x800
         │                                              │
         ├─── Lanza compute(_procesarBytesEnIsolate) ──►│
         │                                              ├── Procesa bytes crudos
         │◄── Comunica progreso y resultado tipado ─────┤   (bytes < 300 KB y Base64)
         │
   - Desactiva indicador de progreso
   - Renderiza vista previa al instante
```

#### Análisis Técnico de Decisiones de Concurrencia:
1. **Qué se delega a un Isolate (`compute` / `Isolate.run`)**:
   - **Compresión y remuestreo de imágenes**: Redimensionar una fotografía capturada por una cámara moderna (que puede tener 12 MP o 64 MP y pesar más de 10 MB) a una miniatura de 800x800 píxeles a calidad controlada exige millones de cálculos matemáticos. Esta tarea se ejecuta íntegramente en un **Isolate secundario**, comunicando el progreso a la interfaz y asegurando que el usuario pueda desplazarse por el formulario o mover la pantalla sin ningún tipo de bloqueo.
   - **Canales de plataforma en Isolate secundario (`BackgroundIsolateBinaryMessenger` y `RootIsolateToken`)**:
     * En Flutter, los plugins nativos como `FlutterImageCompress` utilizan **Platform Channels** binarios para comunicarse con las APIs del sistema operativo Android (ej. `BitmapFactory` o librerías C++ nativas).
     * Por defecto, un isolate secundario de Dart carece de acceso al mensajero binario de la plataforma, lo que provoca una excepción en tiempo de ejecución (`MissingPluginException` / fallo de canal) y hace que los bloques `catch` devuelvan la imagen cruda sin comprimir.
     * **Solución técnica implementada (`StorageAdmin`)**: Antes de invocar el isolate, el hilo principal captura el token raíz del proceso mediante `RootIsolateToken.instance`. Dentro del worker del isolate secundario, se inicializa el canal con:
       ```dart
       if (params.rootToken != null) {
         BackgroundIsolateBinaryMessenger.ensureInitialized(params.rootToken!);
       }
       ```
       Esto enlaza el isolate secundario con el despachador binario nativo de Android, permitiendo que la compresión hardware se ejecute a máxima velocidad en segundo plano sin errores.
2. **Qué NO se delega a un Isolate (y por qué)**:
   - **Llamadas I/O asíncronas de red a Firebase Storage y Firestore**: Las operaciones de red y subida de archivos no son intensivas en CPU, sino asíncronas basadas en descriptores de socket del sistema operativo (`Future` / `Stream`). Delegarlas a un isolate añadiría una sobrecarga innecesaria de serialización de memoria entre hilos (*overhead*) sin aportar ningún beneficio de fluidez.
   - **Manipulaciones de estado sencillas**: Actualizaciones de variables locales o controladores de texto se gestionan eficientemente en el Event Loop ordinario.

---

### 9.2. Persistencia en Cloud Firestore: Límite de 1 MB y Miniatura Base64 (0486 AD RA4.d)

#### Límite Estricto de Cloud Firestore:
Cada documento individual dentro de Cloud Firestore tiene un **límite máximo de tamaño de 1.048.576 bytes (1 MiB)**. Si una aplicación intenta persistir una imagen cruda sin comprimir dentro de un documento Firestore:
1. La petición será rechazada por el backend con un error `RESOURCE_EXHAUSTED` o `INVALID_ARGUMENT`.
2. Las lecturas de ese documento consumirían todo el ancho de banda del cliente, encareciendo los costes de cuota y ralentizando la carga de listas y cuadrículas.

#### Estrategia Híbrida Implementada:
1. **Imagen Principal en Firebase Storage**: El archivo binario de resolución media se almacena en `usuarios/{uid}/imagenes/avatar.jpg`, accesible mediante `urlAvatar`.
2. **Miniatura Base64 en el Documento Firestore**: La imagen se comprime en el isolate garantizando un peso **estrictamente inferior a 300 KB** (típicamente entre 30 KB y 90 KB), se codifica en texto plano `base64` y se persiste en el campo `avatarBase64` del documento `Perfiles/{uid}`.
3. **Ventaja de Rendimiento UX**: La aplicación prioriza renderizar la miniatura `avatarBase64` de forma instantánea (`MemoryImage`) al leer el perfil, eliminando cualquier parpadeo de carga o tiempo de espera de red hacia servidores externos.

---

### 9.3. Guía de Prueba y Verificación del Bloque 4

1. Abre la pantalla de **Editar Perfil** pulsando sobre la tarjeta o el botón de edición.
2. Pulsa en el icono de cámara sobre el avatar y selecciona una imagen de prueba desde la **Galería** o tómala con la **Cámara**.
3. **Comprobación de no congelamiento**:
   - Observa cómo aparece la barra de progreso `LinearProgressIndicator` con el mensaje descriptivo *"Comprimiendo imagen en hilo secundario (Isolate)..."*.
   - Mientras dura la compresión, desplaza la pantalla arriba y abajo: la interfaz responde con suavidad y fluidez sin tirones.
4. Al terminar el isolate, se muestra el mensaje de éxito indicando el tamaño obtenido en KB (siempre inferior a 300 KB).
5. Pulsa **"Guardar Cambios"**:
   - Se actualizan simultáneamente `urlAvatar` (Storage) y `avatarBase64` (Firestore).
   - En `HomeView` y en `EditProfileView` el avatar se muestra de forma inmediata a partir de los bytes en memoria.

---

## 🗺️ 10. Fase 1b — Bloque 6: El Mapa y Lista «Cerca de mí» con Isolate

En este bloque se satisfacen los criterios curriculares de **0489 PMDM (RA2.k)** mediante la integración del mapa interactivo libre sobre **OpenStreetMap** y de **0490 PSP (RA2.a, RA2.c, RA2.e)** mediante el cálculo y ordenación de distancias relativas en un **hilo secundario (Isolate)** comunicando el progreso a la interfaz.

### 10.1. Mapa con `flutter_map` sobre OpenStreetMap (0489 PMDM RA2.k)

1. **Uso de Teselas Libres (OpenStreetMap)**:
   - Se integra la biblioteca nativa en Flutter `flutter_map: ^7.0.2` en conjunto con `latlong2: ^0.9.1`.
   - **Cumplimiento estricto de la política de OpenStreetMap (Tile Usage Policy)**:
     - `userAgentPackageName: 'com.example.proyecto_app_pablo_casado'` configurado obligatoriamente en `TileLayer` para identificar la aplicación y evitar el bloqueo por parte de los servidores de OSM.
     - Atribución legal visible (`SimpleAttributionWidget(source: Text('© OpenStreetMap contributors'))`) ubicada en la esquina inferior derecha del mapa.
2. **Marcadores Interactivos**:
   - **Marcador del Usuario Actual**: Representado con un círculo azul y el icono `person_pin_circle_rounded`, centrado dinámicamente en su `GeoPoint` de Firestore.
   - **Marcadores de Contactos**: Círculos granate/borgoña (`AppColores.principal`) para cada documento de la colección `Perfiles` que posea coordenadas válidas.
   - **Interacción y Detalle**: Al tocar cualquier marcador, se despliega un diálogo inferior (*modal bottom sheet*) mostrando la foto del contacto (con prioridad a la miniatura Base64 instantánea o Storage), su nombre, correo, distancia calculada y un botón de acceso directo para abrir el chat individual (`/chat`).

---

### 10.2. Justificación Curricular: ¿Qué fue en Isolate, qué no y por qué? (0490 PSP RA2.a, RA2.c, RA2.e)

```text
    [Hilo Principal / UI Thread]               [Hilo Secundario / Isolate (PSP)]
     - Atiende gestos de arrastre y zoom         - Memoria y heap aislados (Isolate.spawn)
     - Mantiene 60/120 fps constantes            - Cálculo trigonométrico Haversine
     - Escucha ReceivePort (stream de eventos)     * d = 2R · atan2(√a, √(1-a))
     - Actualiza LinearProgressIndicator         - Streaming de progreso bidireccional
           │                                       * {'tipo': 'progreso', 'porcentaje': 0.25, ...}
           ├─── Isolate.spawn(entryPoint, params) ────►│
           │                                           ├── Procesa lotes y emite progreso
           │◄── SendPort.send(mensajes de progreso) ───┤
           │◄── SendPort.send(resultado final) ────────┤
           │
     - Pinta ListView «Cerca de mí» / «Mesas MTG»
```

#### Análisis Técnico y Comunicación Inter-Hilos con `SendPort` y `ReceivePort`:
1. **Superación de las limitaciones de `compute`**:
   - La función básica `compute()` de Flutter sólo permite enviar un único valor de entrada y esperar una única respuesta de salida al terminar. En implementaciones ingenuas, el hilo principal escribe un mensaje de progreso antes de lanzar el cálculo y otro al terminar, pero el isolate en sí no transmite ningún avance intermedio.
   - **Solución implementada (`LocationAdmin`)**: Se utiliza `Isolate.spawn` con un par de puertos `ReceivePort` y `SendPort`. A medida que el isolate procesa la colección de mesas o perfiles geolocalizados, envía mensajes continuos en tiempo real:
     ```dart
     sendPort.send({
       'tipo': 'progreso',
       'porcentaje': (i + 1) / total,
       'mensaje': 'Calculando distancia mesa ${i + 1} de $total...',
     });
     ```
     La interfaz de usuario en `EditProfileView` y `MapaView` escucha el puerto de recepción y actualiza directamente la barra de progreso `LinearProgressIndicator` con el porcentaje exacto y el estado textual en vivo, sin saturar el hilo principal.
2. **Escalabilidad y prevención de bloqueo**:
   - Ejecutar trigonometría iterativa en el hilo principal sobre colecciones amplias congelaría el *Event Loop* durante varios fotogramas (*frame drops / jank*).
   - Con el isolate independiente, el usuario puede desplazarse suavemente por la vista, interactuar con el mapa o abrir menús mientras las distancias se computan en paralelo.

---

### 10.3. Guía de Prueba y Verificación del Bloque 6

1. Inicia sesión en la aplicación y accede a la pestaña **"Mapa"** en la barra inferior (o pulsa el botón rápido "Mapa" en `HomeView`).
2. **Verificación del Mapa**:
   - Comprueba que las teselas de OpenStreetMap cargan correctamente con la atribución legal abajo a la derecha.
   - Verifica que tu posición aparece como un marcador azul y las mesas MTG y contactos como marcadores interactivos.
   - Pulsa sobre el marcador de cualquier mesa o contacto: verifica que se abre la tarjeta inferior con sus datos, plazas, distancia y botones de "Unirme" o "Chatear".
3. **Verificación de la Lista «Cerca de mí»**:
   - En la sección **Mesas MTG** (`/edit_profile`), pulsa el filtro **"Cerca de mí"**.
   - Observa cómo la barra `LinearProgressIndicator` muestra el porcentaje de progreso numérico (ej. 25%, 50%, 100%) y los mensajes transmitidos en tiempo real por el Isolate.
   - Comprueba que las mesas aparecen ordenadas de menor a mayor distancia con su badge visual (ej. `0.8 km`, `2.4 km`, `15.2 km`).

---

## 🔍 11. Fase 1b — Bloque 2: Consultas que Responden Preguntas (0486 AD RA4.e · RA4.g · RA4.d)

En este bloque se da cumplimiento a los criterios curriculares de **Acceso a Datos (0486 AD)** mediante la persistencia estructurada, la creación de índices compuestos y la implementación de **4 consultas avanzadas** sobre Cloud Firestore, garantizando un catálogo con $\ge 20$ documentos para su evaluación determinista.

### 11.1. Colección de Contenido y Sembrado Asistido ($\ge 20$ documentos)
Para asegurar que la corrección de las consultas sea verificable inmediatamente en cualquier entorno limpio, la clase `QueriesAdmin` (`lib/admins/queries_admin.dart`) incorpora la función `sembrar20PerfilesPrueba()`, accesible tanto mediante el botón interactivo de matraz en la barra superior (`Icons.science_outlined`) como automáticamente si la colección cuenta con menos de 20 documentos.
- **Datos sembrados**: Nombres reales, edades entre 19 y 45 años, estados `conectado` alternados, fechas de registro escalonadas en los últimos 70 días y coordenadas geográficas reales a lo largo del eje **Madrid Capital**, **Corredor del Henares** (Coslada, San Fernando, Torrejón de Ardoz, Alcalá de Henares, Meco, Azuqueca de Henares, Alovera, Cabanillas del Campo) y **Guadalajara**.

---

### 11.2. Consultas Avanzadas y Matchmaking de Mesas MTG («Mesas MTG» - `EditProfileView`)

En lugar de crear pantallas artificiales o desconectadas del producto, la aplicación integra las consultas avanzadas y los filtros de Firestore de forma funcional para resolver un problema de negocio real: **el matchmaking de jugadores y mesas de Magic: The Gathering en tiendas y clubes locales**.

Los usuarios no buscan desconocidos al azar; en su lugar, descubren y crean mesas de juego (`Partidas`) con ubicación física, formato y horario, pudiendo unirse, coordinar por chat o competir en torneos.

#### Los 6 Filtros Conectados en la Interfaz:
1. **Filtro 1 («Commander Abiertas» — Consulta 1 Compuesta con Índice)**:
   - *Pregunta de negocio*: ¿Qué mesas de Commander están abiertas para unirse ahora mismo?
   - *Consulta Firestore*: `where("estado", isEqualTo: "abierta").where("formato", isEqualTo: "Commander")`.
   - *Índice Compuesto en `firestore.indexes.json`*: Colección `Partidas`, campos `estado ASC` y `formato ASC`.
2. **Filtro 2 («Próximas (Top 5)» — Consulta 2 con `orderBy` y `limit`)**:
   - *Pregunta de negocio*: ¿Cuáles son los próximos 5 encuentros programados más inminentes?
   - *Consulta Firestore*: `where("estado", isEqualTo: "abierta").orderBy("fechaHora", descending: false).limit(5)`.
   - *Índice Compuesto en `firestore.indexes.json`*: Colección `Partidas`, campos `estado ASC` y `fechaHora ASC`.
3. **Filtro 3 («Esta Semana» — Consulta 3 con Rango sobre `Timestamp`)**:
   - *Pregunta de negocio*: ¿Qué partidas y torneos se celebrarán durante los próximos 7 días?
   - *Consulta Firestore*: `where("fechaHora", isGreaterThanOrEqualTo: ahora).where("fechaHora", isLessThanOrEqualTo: dentroDe7Dias).orderBy("fechaHora", descending: false)`.
4. **Filtro 4 («Catálogo Paginado» — Consulta 4 con `startAfterDocument`)**:
   - *Pregunta de negocio*: ¿Cómo explorar todas las mesas registradas en lotes sucesivos de 4 en 4 sin sobrecoste de lecturas?
   - *Consulta Firestore*: `orderBy("titulo").limit(4).startAfterDocument(ultimoDoc)`.
   - Incluye botón dinámico **"Cargar más mesas (Paginación)"** en la parte inferior del listado.
5. **Filtro 5 («Cerca de mí» — Algoritmo Geodésico en Isolate)**:
   - *Pregunta de negocio*: ¿Cuáles son las mesas más próximas a mi ubicación GPS actual?
   - Ejecuta el cálculo Haversine en **Isolate secundario** con streaming continuo en vivo de porcentaje y estado (`LinearProgressIndicator`).
6. **Filtro 6 («Mis Contactos» — Red y Mensajería)**:
   - Muestra los duelistas con los que se mantiene chat activo para acceder a conversaciones directas.

#### Acciones Reales en Cada Mesa:
* **Unirme / Desapuntarme**: Actualiza la lista `jugadoresUIDs` mediante `FieldValue.arrayUnion` / `FieldValue.arrayRemove` controlando el cupo `maxJugadores`.
* **Chatear con el Organizador**: Botón directo que abre `/chat` con el creador de la mesa para acordar detalles (Rule 0, proxies, premios).
* **Convocar Mesa MTG (FAB)**: Botón flotante para publicar una nueva mesa con formato, ubicación, selector de fecha/hora y coordenadas GPS.
* **Eliminar Mesa**: Si el usuario es el creador, puede cancelar y borrar la mesa con confirmación destructiva.

---

### 11.3. Decisión Arquitectónica: ¿Escuchar (`snapshots`) o Leer una Vez (`get`)?

> *"Escucharlo todo siempre no es una decisión, es no haberla tomado."*

En la arquitectura de este proyecto, cada pantalla y funcionalidad justifica su estrategia de lectura en base al principio de **eficiencia de costes, latencia y ciclo de vida de la batería**:

| Pantalla / Funcionalidad | Estrategia | Justificación Técnica |
|---|:---:|---|
| **Chat Individual (`ChatScreen`)** | `snapshots()` *(Tiempo Real)* | La mensajería instantánea exige latencia cero y sincronización bidireccional reactiva. El usuario no debe recargar manualmente para recibir mensajes nuevos de su interlocutor. |
| **Bandeja de Entrada (`ConversacionesView`)** | `snapshots()` *(Tiempo Real)* | Permite actualizar inmediatamente el contador de mensajes no leídos y la última hora del mensaje sin interacción del usuario. |
| **Mapa Interactivo (`MapaView`)** | `get()` *(Puntual)* | La geolocalización y los marcadores de los contactos y mesas se consultan al entrar a la pantalla o mediante recarga explícita. Mantener una escucha abierta sobre cientos de coordenadas consumiría excesivo ancho de banda y batería de GPS/red en segundo plano. |
| **Mesas MTG y Filtros (`EditProfileView`)** | `get()` *(Puntual)* | Las consultas analíticas (formatos, fechas y paginación) son operaciones exploratorias desencadenadas a petición del usuario (*on-demand*). Usar `snapshots()` en consultas paginadas generaría múltiples suscripciones abiertas, rompería la estabilidad de los cursores `startAfterDocument` y multiplicaría exponencialmente las lecturas facturables de Firestore. |

---

## 🗑️ 12. Fase 1b — Bloque 3: Modificar y Borrar con Seguridad (0486 AD RA4.f)

En este bloque se implementan las operaciones de modificación (`update()`) y eliminación (`delete()`) sobre documentos propios, con cuadros de diálogo modales de confirmación y blindaje mediante reglas de seguridad en Cloud Firestore.

### 12.1. Modificación de Documentos Propios (`update()`)
- En el modal de edición de perfil (`_mostrarModalEdicionPerfil`), cuando el documento de Firestore ya existe, se ejecuta formalmente `db.collection("Perfiles").doc(uid).update(...)` actualizando únicamente los campos modificados (`name`, `edad`, `urlAvatar`, `avatarBase64`, `posicion`, `fechaPosicion`, `formatosPreferidos`, `nivelJuego`, `biografiaMTG`).

### 12.2. Borrado de Documentos Propios con Diálogo de Confirmación (`delete()`)
1. **Borrado de Mensajes Propios (`ChatScreen`)**:
   - En el hilo de conversación, al realizar una **pulsación prolongada (*long press*)** sobre cualquier mensaje enviado por el usuario actual (`remitenteUID == currentUid`), se despliega un diálogo modal de confirmación `showDialog`:
     - *"¿Estás seguro de que deseas eliminar este mensaje? Esta acción no se puede deshacer."*
     - Botones: "Cancelar" y "Eliminar" (en color rojo destructivo).
   - Al confirmar, se invoca `db.collection("Mensajes").doc(mensaje.uid).delete()`. Si la operación falla, se captura el error y se notifica al usuario mediante un `SnackBar` con fondo rojo.
   - **Regla de interfaz**: Si el mensaje pertenece a la otra persona, la opción de eliminar **no se muestra**.
2. **Borrado de Perfil Propio (`EditProfileView`)**:
   - En el modal de edición se incluye el botón destructivo *"Eliminar mi perfil y cuenta"*.
   - Muestra un diálogo de confirmación antes de proceder.
   - Al confirmar, ejecuta `db.collection("Perfiles").doc(uid).delete()`, detiene el servicio de presencia en tiempo real, cancela las suscripciones, cierra sesión en Firebase Auth y redirige a la pantalla de `/login`.

### 12.3. Blindaje de Seguridad en `firestore.rules` (0486 AD RA4.f)
Las reglas de Firestore impiden estrictamente cualquier manipulación ilegítima desde clientes externos. Siguiendo las directrices del profesor, **la actualización del estado de lectura está restringida exclusivamente al destinatario legítimo del mensaje**:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    function isAuthenticated() { return request.auth != null; }
    function isOwner(userId) { return isAuthenticated() && request.auth.uid == userId; }

    // Colección: Perfiles
    match /Perfiles/{userId} {
      allow read: if isAuthenticated();
      allow create, update: if isOwner(userId) || (isAuthenticated() && userId.matches('mock_user_.*'));
      allow delete: if isOwner(userId);
    }

    // Colección: Mensajes
    match /Mensajes/{messageId} {
      allow read: if isAuthenticated();
      allow create: if isAuthenticated() && (
        request.resource.data.remitenteUID == request.auth.uid ||
        request.resource.data.remitenteUID == request.auth.token.email
      );
      // REGLA ESTRICTA: Solo el autor puede editar su mensaje O el destinatario legítimo marcarlo como leído
      allow update: if isAuthenticated() && (
        resource.data.remitenteUID == request.auth.uid ||
        resource.data.remitenteUID == request.auth.token.email ||
        (
          (resource.data.destinatarioUID == request.auth.uid || resource.data.destinatarioUID == request.auth.token.email) &&
          request.resource.data.diff(resource.data).affectedKeys().hasOnly(['leido', 'leidoPor'])
        )
      );
      // Solo el autor puede eliminar el mensaje
      allow delete: if isAuthenticated() && (
        resource.data.remitenteUID == request.auth.uid ||
        resource.data.remitenteUID == request.auth.token.email
      );
    }

    // Colección: Partidas
    match /Partidas/{partidaId} {
      allow read: if isAuthenticated();
      allow create: if isAuthenticated() && (
        request.resource.data.creadorUID == request.auth.uid ||
        partidaId.matches('partida_mock_.*')
      );
      allow update: if isAuthenticated() && (
        resource.data.creadorUID == request.auth.uid ||
        partidaId.matches('partida_mock_.*') ||
        request.resource.data.diff(resource.data).affectedKeys().hasOnly(['jugadoresUIDs', 'estado'])
      );
      allow delete: if isAuthenticated() && (
        resource.data.creadorUID == request.auth.uid ||
        partidaId.matches('partida_mock_.*')
      );
    }

    // Colección: Mazos
    match /Mazos/{mazoId} {
      allow read: if isAuthenticated();
      allow create: if isAuthenticated() &&
        request.resource.data.propietarioUID == request.auth.uid;
      allow update, delete: if isAuthenticated() &&
        resource.data.propietarioUID == request.auth.uid;
    }

    // Colección: Conversaciones
    match /Conversaciones/{conversacionId} {
      allow read, update: if isAuthenticated() && (
        resource.data.creadorUID == request.auth.uid ||
        (resource.data.participantesUIDs != null && request.auth.uid in resource.data.participantesUIDs)
      );
      allow create: if isAuthenticated() && (
        request.resource.data.creadorUID == request.auth.uid ||
        (request.resource.data.participantesUIDs != null && request.auth.uid in request.resource.data.participantesUIDs)
      );
    }
  }
}
```

---

## 🧪 13. Suite de Pruebas Unitarias Automatizadas (29 Tests en Verde)

El proyecto incluye una batería exhaustiva de **29 pruebas unitarias automatizadas** ejecutables mediante `flutter test`, cubriendo la lógica matemática, compresión en Isolate, consultas de base de datos, geocodificación, modelos MTG y concurrencia de red con Scryfall:

```bash
flutter test
# +29: All tests passed!
```

| Archivo de Test | Pruebas Unitarias | Aspecto Evaluado |
| :--- | :--- | :--- |
| **`test/avatar_base64_test.dart`** | 1 test | Serialización y deserialización de miniatura `avatarBase64` en `Perfil`. |
| **`test/distance_isolate_test.dart`** | 2 tests | Precisión trigonométrica de Haversine (Madrid–Barcelona ~505 km) y ordenación ascendente por proximidad. |
| **`test/firestore_queries_test.dart`** | 10 tests | Las 4 consultas de `QueriesAdmin` (`where` doble, `orderBy + limit`, rango `Timestamp`, paginación con `startAfterDocument`), DTOs y lógica de unión a mesas. |
| **`test/google_auth_test.dart`** | 3 tests | Mapeo de `Perfil` desde Google Auth, manejo de `photoURL` nulo y compatibilidad `Mensaje` email/UID. |
| **`test/location_test.dart`** | 3 tests | Serialización de `GeoPoint`/`Timestamp` en `Perfil` y geocodificación directa/inversa con Nominatim para mesas MTG. |
| **`test/mtg_models_test.dart`** | 3 tests | Serialización MTG de `Perfil`, plazas y `direccion` en `Partida`, y conteo de cartas en `Mazo`. |
| **`test/widget_test.dart`** | 1 test | Verificación básica de widgets de la aplicación. |
| **`test/scryfall_ai2_test.dart`** | 6 tests | AI2 UT02: `Stopwatch` HTTP vs `Isolate.run` + cierre limpio, pool `K` con backoff `503`, 100 ejecuciones antes vs después (0 duplicados) y cola con prioridad anti-inanición. |
