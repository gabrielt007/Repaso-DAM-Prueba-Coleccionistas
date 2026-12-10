# Fotos y GPS (`fotosygps_flutter`)

![Flutter](https://img.shields.io/badge/Flutter-3.50%2B-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.14%2B-0175C2?logo=dart&logoColor=white)
![Platforms](https://img.shields.io/badge/Plataformas-Android%20%7C%20iOS%20%7C%20Web-3DDC84)
![EXIF](https://img.shields.io/badge/Metadata-EXIF%202.3%20GPS-FF9800)

Aplicación multiplataforma desarrollada en **Flutter** (Android, iOS y Web) que permite capturar fotografías con vista previa de efectos en tiempo real, obtener la localización GPS del dispositivo o navegador e incrustar las coordenadas, altitud, marca de tiempo y notas directamente como **metadata estándar EXIF 2.3** dentro del archivo JPEG final.

---

## Tabla de contenidos

- [Características principales](#características-principales)
- [Efectos disponibles](#efectos-disponibles)
- [Metadata EXIF 2.3 incrustada](#metadata-exif-23-incrustada)
- [Arquitectura y estructura del proyecto](#arquitectura-y-estructura-del-proyecto)
- [Flujo de procesamiento](#flujo-de-procesamiento)
- [Requisitos previos](#requisitos-previos)
- [Instalación y ejecución](#instalación-y-ejecución)
- [Permisos nativos configurados](#permisos-nativos-configurados)
- [Pruebas y verificación de EXIF](#pruebas-y-verificación-de-exif)
- [Dependencias principales](#dependencias-principales)
- [Posibles mejoras futuras](#posibles-mejoras-futuras)

---

## Características principales

- **Cámara en vivo con filtros en tiempo real**: visor de cámara con aplicación instantánea de matrices de color (`ColorFilter.matrix`) y viñeta radial, control de flash (`auto`, `always`, `off`) y cambio entre cámara trasera y frontal.
- **Importación desde galería**: permite seleccionar fotografías existentes (útil también para probar efectos y etiquetado GPS en simuladores sin cámara).
- **Localización GPS continua y bajo demanda**:
  - Indicador HUD sobre la cámara que muestra el estado del GPS en vivo (`latitud, longitud` y precisión estimada `±m`).
  - Manejo de permisos denegados o GPS apagado con acceso directo a los ajustes del sistema.
  - Respaldo automático a la última ubicación conocida si no hay señal satelital inmediata en interiores.
- **Editor post-captura**: permite cambiar de efecto antes de guardar, refrescar la posición GPS, añadir una nota/etiqueta personalizada en la metadata EXIF y elegir si exportar además a la galería del sistema.
- **Procesamiento en segundo plano (*Isolate*)**: la corrección de orientación EXIF, transformación de píxeles, inyección de etiquetas EXIF 2.3 y codificación JPEG se ejecutan mediante `compute(...)` para mantener la interfaz fluida.
- **Guardado dual (Móvil y Web)**:
  - **Android / iOS**: copia interna en el almacenamiento de la app + exportación opcional al álbum **`FotosYGps`** de la galería nativa (iOS Photos / Android MediaStore) conservando intacta la metadata EXIF.
  - **Web**: almacenamiento de fotos en la sesión del navegador + descarga directa del archivo `FOTO_GPS_*.jpg` con toda su metadata EXIF 2.3 incrustada (compatible con JS y WebAssembly).
- **Inspector de metadata EXIF integrado**: lee directamente las cabeceras EXIF del archivo JPEG guardado (sin necesidad de base de datos externa) y muestra coordenadas decimales y DMS (`° ' "`), altitud, precisión, fecha/hora, resolución, efecto aplicado y botón para copiar las coordenadas al portapapeles.

---

## Efectos disponibles

Cada efecto utiliza la misma matriz RGBA 4×5 tanto en la vista previa en vivo como en el renderizado final píxel a píxel del JPEG:

| ID | Nombre | Descripción | Viñeta |
| :--- | :--- | :--- | :---: |
| `original` | **Original** | Imagen sin alteración de color | No |
| `bw` | **B y N** | Monocromo clásico con ligero contraste | No |
| `sepia` | **Sepia** | Tonos cálidos estilo fotografía clásica | No |
| `vivid` | **Vívido** | Mayor saturación y realce de colores | No |
| `warm` | **Cálido** | Balance dorado tipo luz de atardecer | No |
| `cool` | **Frío** | Tonos azulados cinematográficos | No |
| `dramatic` | **Dramático** | Alto contraste con sombras profundas | Sí |
| `retro` | **Retro** | Desaturación suave cálida con oscurecimiento en bordes | Sí |
| `invert` | **Negativo** | Inversión completa de canales RGB | No |

---

## Metadata EXIF 2.3 incrustada

Al guardar la imagen, `PhotoProcessorService` escribe etiquetas conformes al estándar **EXIF 2.3**, reconocidas por **Apple Photos**, **Google Photos**, **Vista Previa (macOS)**, **Explorador de Windows** y herramientas como `exiftool`:

| IFD | Tag Hex | Nombre EXIF | Formato / Contenido |
| :--- | :---: | :--- | :--- |
| **GPS** | `0x0000` | `GPSVersionID` | 4 bytes (`2.3.0.0`) |
| **GPS** | `0x0001` | `GPSLatitudeRef` | ASCII (`N` o `S`) |
| **GPS** | `0x0002` | `GPSLatitude` | 3 Racionales DMS (`Grados/1`, `Minutos/1`, `Segundos*10000/10000`) |
| **GPS** | `0x0003` | `GPSLongitudeRef` | ASCII (`E` o `W`) |
| **GPS** | `0x0004` | `GPSLongitude` | 3 Racionales DMS (`Grados/1`, `Minutos/1`, `Segundos*10000/10000`) |
| **GPS** | `0x0005` | `GPSAltitudeRef` | Byte (`0` sobre nivel del mar, `1` bajo nivel del mar) |
| **GPS** | `0x0006` | `GPSAltitude` | Racional (`altitud*100/100`) en metros |
| **GPS** | `0x0007` | `GPSTimeStamp` | 3 Racionales UTC (`Hora/1`, `Minuto/1`, `Segundo/1`) |
| **GPS** | `0x0012` | `GPSMapDatum` | ASCII (`WGS-84`) |
| **GPS** | `0x001D` | `GPSDateStamp` | ASCII UTC (`YYYY:MM:DD`) |
| **Image (IFD0)** | `0x010E` | `ImageDescription` | Efecto y nota segura en ASCII |
| **Image (IFD0)** | `0x0131` | `Software` | `FotosYGps Flutter` |
| **Image (IFD0)** | `0x0132` | `DateTime` | Fecha/hora local (`YYYY:MM:DD HH:MM:SS`) |
| **EXIF** | `0x9003` | `DateTimeOriginal` | Fecha/hora de captura (`YYYY:MM:DD HH:MM:SS`) |
| **EXIF** | `0x9004` | `DateTimeDigitized` | Fecha/hora de digitalización (`YYYY:MM:DD HH:MM:SS`) |
| **EXIF** | `0x9286` | `UserComment` | JSON UTF-8 con `effectId`, `effectLabel`, `note` y `accuracyMeters` |

---

## Arquitectura y estructura del proyecto

```text
fotosygps_flutter/
├── android/
│   └── app/src/main/AndroidManifest.xml   # Permisos de cámara, GPS y almacenamiento
├── ios/
│   └── Runner/Info.plist                  # Descripciones de uso de cámara, GPS y fotos
├── web/
│   ├── index.html                         # Punto de entrada Web (viewport + título)
│   └── manifest.json                      # Manifiesto PWA con tema oscuro
├── lib/
│   ├── main.dart                          # Punto de entrada y tema Material 3 oscuro
│   ├── models/
│   │   ├── gps_metadata.dart              # Modelos GpsMetadata, PhotoExifMetadata y formato DMS
│   │   ├── photo_effect.dart              # Enum de 9 efectos + matrices ColorFilter
│   │   └── saved_photo.dart               # Modelo multiplataforma (filePath en móvil, bytes en Web)
│   ├── services/
│   │   ├── location_service.dart          # Permisos, stream en vivo y captura GPS (móvil + Web)
│   │   ├── photo_processor_service.dart   # Filtros, viñeta e inyección/lectura EXIF 2.3 en Isolate
│   │   ├── photo_storage_service.dart     # Fachada multiplataforma con importación condicional
│   │   └── storage/
│   │       ├── photo_storage_io.dart      # Implementación Android/iOS (archivos locales + Gal)
│   │       └── photo_storage_web.dart     # Implementación Web (memoria + descarga Blob JPEG)
│   ├── screens/
│   │   ├── home_screen.dart               # Navegación principal (Cámara / Galería)
│   │   ├── camera_screen.dart             # Cámara en vivo, HUD GPS, flash e importación
│   │   ├── photo_editor_screen.dart       # Editor de efectos, nota EXIF y guardado
│   │   ├── gallery_screen.dart            # Cuadrícula de fotos con insignias de GPS y efecto
│   │   └── photo_detail_screen.dart       # Visor con zoom e inspector de metadata EXIF
│   └── widgets/
│       ├── effect_preview_wrapper.dart    # Contenedor reutilizable de filtro + viñeta
│       ├── effect_selector_bar.dart       # Barra horizontal de selección de efectos
│       └── gps_status_pill.dart           # Píldora HUD de estado y coordenadas GPS
├── test/
│   └── widget_test.dart                   # Pruebas unitarias EXIF/filtros y de widgets
└── pubspec.yaml
```

---

## Flujo de procesamiento

```mermaid
flowchart LR
    A[Cámara / Galería] --> B[PhotoEditorScreen]
    G[LocationService GPS] --> B
    B --> C["PhotoProcessorService (Isolate)"]
    C --> D["bakeOrientation + Matriz de Efecto + Viñeta"]
    D --> E["Escritura de cabecera EXIF 2.3 GPS + JPEG"]
    E --> F[PhotoStorageService]
    F --> H["Almacenamiento local (Galería de la app)"]
    F --> I["Galería del dispositivo (Álbum FotosYGps)"]
    H --> J["PhotoDetailScreen (Lectura directa EXIF)"]
```

---

## Requisitos previos

- **Flutter SDK** `3.50.0` o superior (`Dart >= 3.14.0`).
- **Android Studio / Android SDK** (para compilar y ejecutar en Android).
- **Xcode + CocoaPods** en macOS (para compilar y ejecutar en iOS).
- Dispositivo físico recomendado para probar cámara y GPS reales (en emuladores Android puedes simular ubicación desde *Extended Controls → Location* y en iOS Simulator puedes importar una foto desde la galería).

---

## Instalación y ejecución

1. **Clonar el repositorio**:
   ```bash
   git clone https://github.com/jzaldumbide/fotosygps_flutter.git
   cd fotosygps_flutter
   ```

2. **Instalar dependencias**:
   ```bash
   flutter pub get
   ```

3. **Ejecutar en móvil o en navegador (Web)**:
   ```bash
   # Ver dispositivos disponibles (Chrome, emuladores, teléfonos)
   flutter devices

   # Ejecutar en navegador Chrome (ambiente Web)
   flutter run -d chrome

   # Ejecutar en dispositivo móvil conectado
   flutter run
   ```

4. **Compilar para lanzamiento (opcional)**:
   ```bash
   # Web (carpeta build/web lista para hosting HTTPS)
   flutter build web
   # O compilación WebAssembly:
   flutter build web --wasm

   # Android APK
   flutter build apk --release

   # iOS (requiere macOS y firma en Xcode)
   flutter build ios --release
   ```

> **Nota sobre Web**: los navegadores permiten acceso a la webcam (`MediaDevices`) y a la API de geolocalización únicamente en contextos seguros (`http://localhost` durante desarrollo o `https://` en producción).

---

## Permisos nativos configurados

### Android (`android/app/src/main/AndroidManifest.xml`)
- `android.permission.CAMERA`
- `android.permission.ACCESS_FINE_LOCATION`
- `android.permission.ACCESS_COARSE_LOCATION`
- `android.permission.WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="29"`, para compatibilidad con Android 10 e inferiores; Android 11+ usa MediaStore sin requerir permiso de escritura)

### iOS (`ios/Runner/Info.plist`)
- `NSCameraUsageDescription`
- `NSLocationWhenInUseUsageDescription`
- `NSPhotoLibraryAddUsageDescription`
- `NSPhotoLibraryUsageDescription`

*(La cámara se inicializa con `enableAudio: false`, por lo que no solicita permiso de micrófono.)*

---

## Pruebas y verificación de EXIF

### Análisis estático y suite de tests

```bash
flutter analyze
flutter test
```

Las pruebas incluidas en `test/widget_test.dart` validan:
- Escritura y lectura *round-trip* de metadata EXIF 2.3 GPS en hemisferio Sur/Oeste con altitud positiva y hemisferio Norte/Este con altitud negativa (precisión `< 0.00001°`).
- Aplicación píxel a píxel de los 9 efectos (incluyendo blanco y negro, inversión RGB y viñeta radial en bordes).
- Interacción de los widgets `EffectSelectorBar` y `GpsStatusPill`.

### Verificar la metadata EXIF desde fuera de la app

Una vez guardada una fotografía en el dispositivo o extraída a tu computadora, puedes inspeccionar sus etiquetas EXIF con `exiftool`:

```bash
exiftool -G -GPS* -DateTimeOriginal -Software -ImageDescription -UserComment FOTO_GPS_*.jpg
```

---

## Dependencias principales

| Paquete | Uso principal |
| :--- | :--- |
| [`camera`](https://pub.dev/packages/camera) | Captura de fotos, vista previa en vivo, flash y cambio de lente |
| [`geolocator`](https://pub.dev/packages/geolocator) | Permisos de ubicación, stream en vivo y obtención de coordenadas GPS |
| [`image`](https://pub.dev/packages/image) | Procesamiento de píxeles en Dart puro y lectura/escritura EXIF 2.3 |
| [`gal`](https://pub.dev/packages/gal) | Guardado en la galería del dispositivo preservando metadata EXIF |
| [`image_picker`](https://pub.dev/packages/image_picker) | Importación de fotos existentes desde la galería del dispositivo |
| [`path_provider`](https://pub.dev/packages/path_provider) & [`path`](https://pub.dev/packages/path) | Gestión del almacenamiento local de fotos en Android e iOS |
| [`web`](https://pub.dev/packages/web) | Descarga nativa de archivos JPEG con EXIF en navegador vía `Blob` (JS/Wasm) |
| [`intl`](https://pub.dev/packages/intl) | Formateo de fechas y marcas de tiempo |

---

## Posibles mejoras futuras

- Mapa interactivo dentro de la app agrupando todas las fotos geolocalizadas por pines.
- Geocodificación inversa para mostrar dirección/ciudad junto a las coordenadas.
- Opción para estampar una marca de agua visual configurable con fecha y coordenadas sobre la imagen.
- Exportación y compartición directa de la foto con su metadata intacta.
