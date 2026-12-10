<div align="center">

# 📸 Fotos y GPS · Flutter

**Fotografía móvil, filtros digitales y geolocalización en un solo proyecto.**

![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-%5E3.14.0-0175C2?logo=dart&logoColor=white)
![Version](https://img.shields.io/badge/version-1.0.0%2B1-blue)
![EXIF](https://img.shields.io/badge/EXIF-2.3-orange)
![Platforms](https://img.shields.io/badge/platforms-Android%20%7C%20iOS%20%7C%20Web-green)

[Instalación](#-instalación) · [Arquitectura](#-arquitectura) · [EXIF](#-metadatos-exif) · [Pruebas](#-pruebas) · [Retos](#-retos-de-aprendizaje)

</div>

## 🎯 Descripción

Aplicación educativa que integra la cámara, la ubicación del dispositivo y el procesamiento digital de imágenes mediante Flutter. Su propósito es generar fotografías JPEG que transporten información geográfica y descriptiva dentro del propio archivo, sin depender de una base de datos externa para interpretar esos datos.

El proyecto permite estudiar la interacción entre hardware, permisos del sistema operativo, programación asíncrona, servicios y almacenamiento multiplataforma.

## ✨ Funcionalidades

| Módulo | Funcionalidad |
|---|---|
| 📷 Cámara | Captura, selección de lente y control de flash según disponibilidad. |
| 🎨 Filtros | Nueve estilos con previsualización y procesamiento final. |
| 📍 Ubicación | Coordenadas, altitud y precisión estimada; alternativa de última posición conocida. |
| 📝 Editor | Importación de imágenes, modificación de efectos, actualización de ubicación y notas. |
| 💾 Almacenamiento | Archivos locales y exportación a galería en móvil; descarga JPEG en web. |
| 🔍 Inspector | Consulta de información EXIF y copia de coordenadas. |

### Experiencia de usuario

1. Abrir la cámara y conceder los permisos necesarios.
2. Elegir un efecto y capturar una imagen, o importar una existente.
3. Revisar la fotografía, actualizar la ubicación si corresponde y añadir una nota.
4. Guardar el JPEG y consultar sus metadatos desde la galería de la aplicación.

> Una ubicación disponible no implica necesariamente una medición reciente: la última posición conocida puede corresponder a otro lugar o momento.

## 🏗 Arquitectura

```mermaid
flowchart TB
    subgraph UI[Presentación]
        H[HomeScreen] --> C[CameraScreen]
        H --> G[GalleryScreen]
        C --> E[PhotoEditorScreen]
        G --> D[PhotoDetailScreen]
    end
    subgraph S[Servicios]
        L[LocationService]
        P[PhotoProcessorService]
        A[PhotoStorageService]
    end
    C --> L
    E --> L
    E --> P
    P -->|JPEG con EXIF| A
    A --> M[Archivos locales y galería móvil]
    A --> W[Memoria web y descarga]
    G --> A
    D --> P
    L --> GPS[Proveedor de ubicación]
    C --> CAM[Cámara del dispositivo]
```

El diseño separa la interfaz de la lógica de ubicación, transformación de imágenes y persistencia. La fachada de almacenamiento permite utilizar implementaciones diferentes según la plataforma.

### Organización del código

```text
fotosygps_flutter/
├── android/
├── ios/
├── web/
├── lib/
│   ├── main.dart
│   ├── models/
│   │   ├── gps_metadata.dart
│   │   ├── photo_effect.dart
│   │   └── saved_photo.dart
│   ├── screens/
│   │   ├── home_screen.dart
│   │   ├── camera_screen.dart
│   │   ├── photo_editor_screen.dart
│   │   ├── gallery_screen.dart
│   │   └── photo_detail_screen.dart
│   ├── services/
│   │   ├── location_service.dart
│   │   ├── photo_processor_service.dart
│   │   ├── photo_storage_service.dart
│   │   └── storage/
│   │       ├── photo_storage_io.dart
│   │       └── photo_storage_web.dart
│   └── widgets/
│       ├── effect_preview_wrapper.dart
│       ├── effect_selector_bar.dart
│       └── gps_status_pill.dart
├── test/
│   └── widget_test.dart
└── pubspec.yaml
```

### Flujo de procesamiento

```mermaid
sequenceDiagram
    actor U as Usuario
    participant E as Cámara / Editor
    participant L as LocationService
    participant P as PhotoProcessorService
    participant S as PhotoStorageService
    U->>E: Capturar o importar imagen
    E->>L: Consultar ubicación
    L-->>E: Coordenadas disponibles
    U->>E: Elegir filtro y nota
    E->>P: Imagen, efecto y metadatos
    P->>P: Corregir orientación y transformar píxeles
    P->>P: Codificar JPEG con EXIF
    P-->>E: Bytes JPEG
    E->>S: Guardar resultado
    S-->>U: Archivo disponible
```

En plataformas nativas, `compute()` permite delegar trabajo intensivo a otro isolate. En Flutter Web, `compute()` se ejecuta en el mismo event loop; no debe interpretarse como garantía de procesamiento en un hilo independiente.

## 🎨 Procesamiento digital de imágenes

| Identificador | Efecto |
|---|---|
| `original` | Sin filtro |
| `bw` | Escala de grises |
| `sepia` | Estética clásica |
| `vivid` | Saturación reforzada |
| `warm` | Temperatura cálida |
| `cool` | Temperatura fría |
| `dramatic` | Contraste y viñeta |
| `retro` | Estilo vintage con viñeta |
| `invert` | Colores negativos |

Una matriz de color 4 × 5 transforma los canales RGBA de cada píxel. Por ejemplo, la inversión RGB puede representarse con esta matriz conceptual:

```dart
const negative = <double>[
  -1,  0,  0, 0, 255,
   0, -1,  0, 0, 255,
   0,  0, -1, 0, 255,
   0,  0,  0, 1,   0,
];
```

La vista previa modifica la representación visual; para que el filtro permanezca al abrir el archivo en otra aplicación, es necesario transformar los píxeles del JPEG exportado. La viñeta añade una variación espacial de luminosidad.

## 📍 Geolocalización

| Dato | Interpretación |
|---|---|
| Latitud | Posición norte/sur en grados. |
| Longitud | Posición este/oeste en grados. |
| Altitud | Elevación reportada por el proveedor, en metros. |
| Precisión | Estimación de incertidumbre horizontal, en metros. |
| Fecha y hora | Referencia temporal de la medición o captura. |

La ubicación puede proceder de GNSS, redes Wi-Fi u otros mecanismos del sistema operativo. En web no se garantiza el acceso a un receptor GPS físico.

Ejemplo didáctico con coordenadas aproximadas de Quito:

```text
Latitud:   -0.1807°  =  0° 10′ 50.52″ S
Longitud: -78.4678°  = 78° 28′  4.08″ W
```

Para convertir grados decimales a DMS se toma el valor absoluto, se extrae la parte entera como grados, se multiplica la fracción por 60 para obtener minutos y se vuelve a multiplicar la fracción restante por 60 para obtener segundos. El signo determina el hemisferio.

## 🏷 Metadatos EXIF

EXIF permite almacenar información descriptiva dentro de un archivo fotográfico. A diferencia de una marca de agua, estos datos no necesitan aparecer dibujados sobre la imagen.

| Grupo | Etiquetas utilizadas |
|---|---|
| Referencia geográfica | `GPSVersionID`, `GPSMapDatum` |
| Coordenadas | `GPSLatitude`, `GPSLatitudeRef`, `GPSLongitude`, `GPSLongitudeRef` |
| Elevación | `GPSAltitude`, `GPSAltitudeRef` |
| Tiempo GPS | `GPSDateStamp`, `GPSTimeStamp` (UTC) |
| Información fotográfica | `DateTime`, `DateTimeOriginal`, `DateTimeDigitized` |
| Descripción | `ImageDescription`, `Software`, `UserComment` |

El comentario de usuario incluye información específica de la aplicación, como el efecto, la nota y la precisión. Ejemplo ilustrativo:

```json
{
  "effectId": "sepia",
  "effectLabel": "Sepia",
  "note": "Práctica de geolocalización",
  "accuracyMeters": 8.5
}
```

No todos los visores interpretan comentarios personalizados de la misma forma. Además, una ubicación añadida a una fotografía importada puede representar el lugar de edición, no el lugar original de captura.

## 🛠 Tecnologías y dependencias

Versiones declaradas en `pubspec.yaml` (restricciones, no necesariamente versiones resueltas):

| Paquete | Versión | Responsabilidad |
|---|---|---|
| [`material_ui`](https://pub.dev/packages/material_ui) | `^1.1.0` | Dependencia de interfaz declarada |
| [`camera`](https://pub.dev/packages/camera) | `^0.11.1` | Captura y control de cámara |
| [`geolocator`](https://pub.dev/packages/geolocator) | `^14.0.0` | Ubicación y permisos |
| [`image`](https://pub.dev/packages/image) | `^4.5.4` | Procesamiento y EXIF |
| [`image_picker`](https://pub.dev/packages/image_picker) | `^1.1.2` | Selección de fotografías |
| [`gal`](https://pub.dev/packages/gal) | `^2.3.1` | Exportación a galería |
| [`path_provider`](https://pub.dev/packages/path_provider) | `^2.1.5` | Directorios locales |
| [`path`](https://pub.dev/packages/path) | `^1.9.1` | Manejo de rutas |
| [`intl`](https://pub.dev/packages/intl) | `^0.20.2` | Formato de fechas |
| [`web`](https://pub.dev/packages/web) | `^1.1.0` | Integración con APIs del navegador |
| `cupertino_icons` | `^1.0.8` | Iconografía |
| `flutter_lints` | `^6.0.0` | Análisis estático (desarrollo) |

## 🚀 Instalación

### 1. Preparar el entorno

- Flutter SDK compatible con Dart `^3.14.0` (el README original indica Flutter 3.50.0 o superior).
- Git y VS Code con extensiones Flutter/Dart, o Android Studio.
- Android SDK para Android; Xcode en macOS para iOS.
- Chrome para pruebas web y un teléfono físico recomendado para cámara y ubicación.

```bash
flutter --version
flutter doctor -v
```

### 2. Clonar e instalar

```bash
git clone https://github.com/jzaldumbide/fotosygps_flutter.git
cd fotosygps_flutter
flutter pub get
```

### 3. Ejecutar

```bash
flutter devices
flutter run -d chrome
```

Para un teléfono Android, activar las opciones de desarrollador y la depuración USB, conectar el dispositivo, aceptar la autorización y ejecutar:

```bash
flutter devices
flutter run -d ID_DEL_DISPOSITIVO
```

### 4. Generar una APK

```bash
flutter build apk --release
```

Resultado habitual: `build/app/outputs/flutter-apk/app-release.apk`.

Con ADB configurado y el teléfono autorizado:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

### 5. Otras compilaciones

```bash
flutter build appbundle --release
flutter build web
flutter build web --wasm
flutter build ios --release
```

La compilación iOS requiere macOS, Xcode y configuración de firma cuando corresponda. La publicación en tiendas requiere pasos adicionales de firma y distribución. WebAssembly depende de la compatibilidad del SDK, los paquetes y el navegador.

## 🔐 Permisos y plataformas

| Plataforma | Configuración |
|---|---|
| Android | `android/app/src/main/AndroidManifest.xml`: cámara, ubicación precisa/aproximada y escritura heredada según versión. |
| iOS | `ios/Runner/Info.plist`: cámara, ubicación durante el uso, acceso y adición a fotos. |
| Web | Autorización del navegador para cámara y ubicación en HTTPS o localhost. |

En móvil, las imágenes se conservan en almacenamiento de la aplicación y pueden exportarse a la galería. En web, la galería de sesión no equivale a almacenamiento permanente: descargar el archivo antes de cerrar o recargar la página.

## 🧪 Pruebas

```bash
flutter analyze
flutter test
```

La documentación del proyecto describe pruebas de lectura/escritura EXIF, filtros y widgets. Para una validación funcional adicional:

- [ ] Capturar una foto con permisos concedidos.
- [ ] Denegar ubicación y comprobar que la interfaz informa del estado.
- [ ] Probar cámara frontal y trasera cuando existan.
- [ ] Importar una foto y aplicar un filtro diferente.
- [ ] Guardar una nota y comprobar las coordenadas en el inspector.
- [ ] Exportar el JPEG y verificar sus etiquetas con una herramienta externa.
- [ ] Probar descarga web y comportamiento al recargar la página.

### Inspección externa con ExifTool

Instalar [ExifTool](https://exiftool.org/) según el sistema operativo. En macOS con Homebrew:

```bash
brew install exiftool
```

Consultar un archivo (sustituir el nombre por el real):

```bash
exiftool -G -GPS:all -DateTimeOriginal -Software -ImageDescription -UserComment foto.jpg
exiftool -n -GPSLatitude -GPSLongitude -GPSAltitude foto.jpg
```

## 🧰 Solución de problemas

| Síntoma | Acción sugerida |
|---|---|
| Error de versión Dart | Revisar `flutter --version` y la restricción del SDK. |
| No aparece el teléfono | Revisar cable, depuración USB y `flutter devices`. |
| Cámara no disponible | Revisar permisos, disponibilidad física y otras apps que la utilicen. |
| Ubicación imprecisa | Probar al aire libre y revisar la antigüedad de la medición. |
| Cámara o ubicación bloqueada en web | Usar localhost o HTTPS y revisar permisos del sitio. |
| EXIF ausente tras compartir | Inspeccionar el JPEG original; algunas plataformas eliminan metadatos. |

## 🛡 Privacidad y uso responsable

Las coordenadas de una fotografía pueden revelar domicilios, rutinas y otros lugares sensibles. Solicitar consentimiento antes de fotografiar o compartir información de terceros. No publicar imágenes de prueba con ubicaciones privadas.

Para eliminar exclusivamente las etiquetas GPS de una **copia** antes de compartirla:

```bash
cp foto.jpg foto_publica.jpg
exiftool -overwrite_original -GPS:all= foto_publica.jpg
```

Revisar también notas, otros metadatos y el contenido visible de la imagen; eliminar el grupo GPS no garantiza anonimización completa.

## 🎓 Retos de aprendizaje

| Nivel | Reto propuesto | Evidencia |
|---|---|---|
| Básico | Añadir un nuevo filtro | Comparación antes/después |
| Básico | Mostrar coordenadas decimales y DMS | Pruebas de conversión |
| Intermedio | Advertir cuando la ubicación sea antigua o imprecisa | Prueba con permisos y señal variable |
| Intermedio | Añadir marca de agua opcional | JPEG exportado |
| Avanzado | Incorporar mapa y marcadores de fotografías | Demostración funcional |
| Avanzado | Exportar una copia sin ubicación | Comparación EXIF de ambos archivos |

Estas actividades son extensiones propuestas, no funcionalidades que se afirme estén implementadas.

## 📚 Referencias

- [Documentación de Flutter](https://docs.flutter.dev/)
- [Documentación de Dart](https://dart.dev/guides)
- [Paquetes Flutter y Dart](https://pub.dev/)
- [Referencia de etiquetas EXIF](https://exiftool.org/TagNames/EXIF.html)

## 👨‍💻 Autor y contribuciones

Proyecto de [Juan Pablo Zaldumbide](https://github.com/jzaldumbide), orientado al aprendizaje de desarrollo de aplicaciones móviles.

Para proponer mejoras, documentar el problema o cambio, incluir evidencias y abrir un issue o pull request en el repositorio. Consultar al autor sobre las condiciones de reutilización si no existe una licencia explícita.

---

<div align="center">

**Flutter · Cámara · Geolocalización · Procesamiento de imágenes · EXIF**

</div>
