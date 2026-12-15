# Quito Collector

Aplicación Flutter basada en `fotosygps_flutter` para tomar y guardar fotos con GPS y registrar lugares visitados de Quito. El estado actual incluye cámara, galería y una pantalla de colección; la disponibilidad de funciones no implica que la presentación final ni la validación en dispositivos físicos estén cerradas.

## Funcionalidad implementada

- Catálogo curado inicial de 11 lugares de Quito en `assets/data/lugares_quito.json`.
- Consulta de lugares de interés a Overpass/OpenStreetMap, con clasificación de categoría y zona cuando hay datos disponibles.
- Caché local del catálogo y uso del asset como respaldo cuando la caché o la actualización remota no están disponibles.
- Modelos validados para lugares y visitas; estado compartido con `Provider`.
- Registro local de visitas en una clave de preferencias separada de la persistencia de fotos.
- Verificación de visitas a partir de la lectura GPS asociada a la captura, con estados para visitas válidas, fuera de rango y pendientes.
- Progreso de lugares únicos activos, total y por zona.
- Navegación principal entre Cámara, Galería y Colección.

## Arquitectura y flujo de datos

### Catálogo

1. `assets/data/lugares_quito.json` aporta el catálogo inicial versionado. Incluye nombres, zonas, categorías, coordenadas aproximadas, radios, estado y fuente.
2. `LugarQuito` (`lib/models/lugar_quito.dart`) valida campos requeridos, coordenadas y radio.
3. `PlacesCatalogSource` (`lib/services/places_catalog_source.dart`) define la fuente remota y los errores de catálogo.
4. `OverpassPlacesService` (`lib/services/overpass_places_service.dart`) consulta Overpass para nodos, vías y relaciones de interés dentro de un área acotada de Quito. Rechaza respuestas HTTP/JSON inválidas y convierte los elementos con nombre y coordenadas válidos a `LugarQuito`. La zona se obtiene de etiquetas de OpenStreetMap o de reglas geográficas; si no se puede clasificar, usa `Quito`.
5. `PlacesCatalogRepository` (`lib/services/places_catalog_repository.dart`) intenta cargar primero la caché `quito_collector.catalog.v1`; cuando no hay caché utilizable, carga el asset. Al refrescar, combina los datos remotos con el respaldo local:
   - Un ID coincidente se actualiza con el registro remoto.
   - Para IDs diferentes, considera duplicado un lugar si el nombre normalizado coincide y está a 120 m o menos; conserva el registro existente y completa su descripción si le faltaba.
   - Agrega lugares remotos que no coinciden por ID ni por esa regla de proximidad.
   - Guarda el resultado y la fecha UTC en la caché.
6. `PlacesCatalogProvider` expone lugares, lugares activos, origen, fecha, estados de carga/refresco y errores o advertencias. `load()` muestra el catálogo disponible e inicia el refresco; también existe `refresh()` manual.

Si falla la actualización remota, se conserva el catálogo local disponible y se informa la advertencia. Los fallos al leer un asset inválido se propagan como error de catálogo, no como una lista vacía.

### Visitas y persistencia

`main.dart` crea `SharedPreferences`, el cliente HTTP y conecta los providers con `MultiProvider`:

- `PlacesCatalogProvider` administra catálogo y actualización.
- `CollectionProvider` administra visitas y recibe los cambios del catálogo mediante `ChangeNotifierProxyProvider`.
- `VisitsRepository` serializa y restaura visitas versionadas usando la clave `quito_collector.visits.v1`.
- `VisitaRegistrada` contiene el lugar, fecha, estado, datos disponibles de GPS, distancia y una referencia opcional `fotoId`.
- `PhotoStorageService` sigue a cargo de los archivos y exportaciones de fotos; borrar o exportar una foto no es el mecanismo de persistencia del historial de visitas.

Al finalizar el flujo de captura/edición, la cámara registra la visita con el GPS guardado en la foto. Si no hay GPS, permite asociar un lugar desde la cámara, dejando la visita pendiente de ubicación. Si no hay un lugar activo al cual asociarla, no se crea una visita de lugar. La cámara mantiene local su ciclo de vida de `CameraController` y su stream GPS; consulta el provider puntualmente para registrar la visita.

`SharedPreferences` es persistencia local sencilla; no es una base de datos cifrada.

## Regla de validación y cálculo de progreso

`VisitVerificationService` calcula la distancia con Haversine. Para que el estado sea `coleccionado`, deben cumplirse todas estas condiciones:

- Distancia menor o igual a `min(lugar.radioMetros, 100 m)`.
- Precisión GPS disponible, válida y menor o igual a `30 m`.
- Marca temporal GPS disponible, no posterior a la captura y con antigüedad estrictamente menor a `30 s`.

Los valores predeterminados son configurables en el constructor del servicio. Los estados de `EstadoVerificacionVisita` son:

| Estado | Significado |
| --- | --- |
| `coleccionado` | La lectura GPS pasa precisión y antigüedad, y está dentro del límite de distancia. |
| `fueraDeRango` | Precisión y antigüedad son válidas, pero la distancia excede el límite; se conserva la distancia calculada. |
| `pendienteGps` | No hay lectura GPS. |
| `pendientePrecision` | La precisión falta, no es válida o supera el máximo. |
| `pendienteAntiguedad` | Falta la marca temporal, es posterior a la captura o tiene 30 s o más. |

La validación se resuelve en orden: disponibilidad de GPS, precisión, antigüedad y distancia. Los estados pendientes y fuera de rango se guardan como visitas/recuerdos, pero no aumentan el progreso.

Cada `registerVisit()` agrega una visita nueva, aunque ya exista otra del mismo lugar. `CollectionProvider` obtiene los IDs únicos de lugares con visitas `coleccionado` y los intersecta con el catálogo activo. Por tanto:

- Progreso general = lugares activos únicos coleccionados / lugares activos del catálogo.
- Progreso por zona = el mismo cálculo dentro de cada zona.
- Visitas repetidas no duplican el numerador; lugares inactivos o fuera del catálogo no cuentan.
- `CollectionProgress.fraction` devuelve cero cuando el total es cero.

## Pantallas y pruebas existentes

`HomeScreen` ofrece tres destinos: Cámara, Galería y Colección. `CollectionScreen` ya muestra el origen/estado del catálogo, advertencias, progreso general y por zona, catálogo filtrable por zona, filtro de pendientes, refresco manual e historial de visitas. La cámara también permite registrar una visita pendiente de GPS eligiendo un lugar.

Hay pruebas en:

- `test/places_catalog_test.dart`: catálogo, modelo, caché/respaldo, respuestas remotas, errores y combinación de lugares.
- `test/collection_state_test.dart`: validación GPS, persistencia, estados de visita y progreso único.
- `test/collection_screen_test.dart`: presentación de progreso, filtros, refresco del catálogo y mensajes de error.
- `test/widget_test.dart`: pruebas existentes del proyecto de cámara/fotos y widgets.

Para ejecutar las pruebas y el análisis desde la raíz:

```shell
flutter test
flutter analyze
```

La existencia de estos tests no sustituye la validación manual en dispositivos físicos. No se afirma en este README que esos comandos se hayan vuelto a ejecutar al editar esta documentación.

## Pendiente antes del cierre

- Revisar con el equipo el diseño y los flujos finales de las pantallas existentes; confirmar la navegación y los casos vacíos/error en el dispositivo objetivo.
- Validar en dispositivos físicos permisos de cámara/ubicación, precisión y antigüedad GPS, visitas sin ubicación, funcionamiento sin red, persistencia tras reiniciar y comportamiento al eliminar una foto asociada.
- Confirmar la calidad de las coordenadas del catálogo curado y la clasificación de zonas de resultados remotos; el fallback remoto puede ser simplemente `Quito`.
- Verificar atribución de OpenStreetMap y el uso de los datos según corresponda antes de publicar.
- Generar y probar el APK que se vaya a entregar, y preparar/verificar el video demostrativo. Este README no registra un APK ni un video como entregables ya validados.
- Completar la fila del otro integrante con sus propios aportes, archivos, commits y validaciones.
- Revisar conjuntamente el registro de interacciones con IA y confirmar que las decisiones y resultados anotados coincidan con el trabajo que se presentará.

## Registro de aportes del equipo

Los commits indicados abajo corresponden al historial actual del repositorio. La lista de archivos destaca los cambios de las contribuciones de Gabriel; no atribuye a Gabriel los commits posteriores del otro integrante.

| Integrante | Aportes y archivos comprobables | Commits reales | Validación registrada |
| --- | --- | --- | --- |
| Gabriel | Idea/documentación inicial y README (`README.md`); catálogo curado, modelos, fuente Overpass y repositorio/caché (`assets/data/lugares_quito.json`, `lib/models/lugar_quito.dart`, `lib/models/visita_registrada.dart`, `lib/services/overpass_places_service.dart`, `lib/services/places_catalog_repository.dart`, `lib/services/places_catalog_source.dart`, `test/places_catalog_test.dart`, `pubspec.yaml`, `pubspec.lock`, `android/app/src/main/AndroidManifest.xml`); providers, persistencia de visitas y verificación (`lib/main.dart`, `lib/providers/collection_provider.dart`, `lib/providers/places_catalog_provider.dart`, `lib/services/visit_verification_service.dart`, `lib/services/visits_repository.dart`, `lib/screens/camera_screen.dart`, `test/collection_state_test.dart`). | `53f51fd — Idea inicial`; `471819e — agregar modelos, catálogo inicial de Quito, servicio Overpass y caché`; `2d631a8 — se añadio logica de validacion para fotos/localizacion, Provider state  y persistencia de visitas`; `5c7ff47 — Update README.md`. | En interacciones registradas se reportaron `flutter test` y `flutter analyze` exitosos para los cambios de catálogo y colección, y `git diff --check` limpio para la documentación de entonces. No representa una ejecución hecha durante esta actualización. |
| Jossue | Clasificación de zonas de Overpass y fusión/deduplicación de lugares cercanos (`lib/services/overpass_places_service.dart`, `lib/services/places_catalog_repository.dart`); pantalla de colección, progreso e historial e integración en navegación (`lib/screens/collection_screen.dart`, `lib/screens/home_screen.dart`); ajustes de captura/edición, GPS/timestamp y compatibilidad de captura en web (`lib/screens/camera_screen.dart`, `lib/screens/photo_editor_screen.dart`); pruebas de catálogo, estado y pantalla (`test/places_catalog_test.dart`, `test/collection_state_test.dart`, `test/collection_screen_test.dart`); compilación y prueba de APK móvil. | Commits progresivos del Bloque B (registrar hashes exactos de cada commit local). | `flutter analyze` sin incidencias, `flutter test` en verde, verificación en navegador (Chrome) y compilación/prueba de APK móvil funcionando. |

## Registro de interacciones reales con IA 

Registros resumidos de interacciones conservadas en el historial del proyecto. Las validaciones descritas son las que quedaron registradas en esas interacciones, no una declaración de ejecución durante la edición actual del README.

| Fecha | Integrante | Consulta/objetivo | Propuesta evaluada | Decisión | Validación registrada |
| --- | --- | --- | --- | --- | --- |
| 2026-12-12 | Gabriel | Diseñar la arquitectura, opciones de catálogo remoto y regla de colección antes de implementar. | Se propuso catálogo local más Overpass (también se mencionó Wikidata como alternativa), visitas con GPS reciente/preciso y progreso por lugares únicos. | Adaptada: se implementó el respaldo curado con Overpass; Wikidata no forma parte del código. Los límites finales y estados se reflejan en `VisitVerificationService` y `EstadoVerificacionVisita`. | La propuesta quedó reflejada y evolucionó en `assets/data/lugares_quito.json`, `lib/services/overpass_places_service.dart`, `lib/services/places_catalog_repository.dart`, `lib/services/visit_verification_service.dart` y `test/places_catalog_test.dart`; en la interacción de implementación se reportaron `flutter test` (16 pruebas), `flutter analyze` sin problemas y `git diff --check` limpio. |
| 2026-12-13 | Gabriel | Implementar providers, persistencia de visitas separada de fotos y regla GPS/progreso sin reestructurar innecesariamente la cámara. | Se planteó mantener local el ciclo de vida del controlador/stream GPS y leer Provider puntualmente; persistir visitas independientemente de los JPEG. | Aplicada con los nombres y contratos reales del proyecto; `photo_storage_service.dart` no se convirtió en almacenamiento de visitas y la cámara no quedó envuelta en un `Consumer` global. | `lib/main.dart`, `lib/providers/collection_provider.dart`, `lib/providers/places_catalog_provider.dart`, `lib/services/visits_repository.dart`, `lib/services/visit_verification_service.dart`, `lib/screens/camera_screen.dart`, `test/collection_state_test.dart`; en esa interacción se reportaron `flutter analyze` y `flutter test` sin errores. Commit relacionado: `2d631a8`. |
| 2026-12-13 | Gabriel | Documentar arquitectura, comportamiento, pruebas y pendientes del Bloque B en el README. | Se propuso una guía técnica que distinguiera implementación existente de pantallas y validación aún pendientes. | Adaptada al estado de ese momento y registrada en el README; la actualización presente corrige las secciones desfasadas con base en el código e historial posteriores. | `README.md`; en la interacción documental se reportó `git diff --check` limpio y no se ejecutaron tests por ser un cambio solo de documentación. Commit relacionado: `5c7ff47`. |
| 2026-12-14 | Jossue | Revisar arquitectura del Bloque B, sugerir cambios clave para catálogo/colección/cámara y orientar la verificación de pruebas. | Se discutieron criterios de zonificación y deduplicación en el catálogo, estructura de la pantalla de colección/progreso/historial, sincronización de GPS/timestamp al editar, compatibilidad de flash/torch en web y enfoque de pruebas de estado y widgets. | Adaptada a la implementación propia del repositorio; las decisiones finales sobre diseño y código quedaron bajo criterio y ejecución local para los commits progresivos y la compilación del APK. | Orientación aplicada sobre `lib/services/overpass_places_service.dart`, `lib/services/places_catalog_repository.dart`, `lib/screens/collection_screen.dart`, `lib/screens/home_screen.dart`, `lib/screens/camera_screen.dart`, `lib/screens/photo_editor_screen.dart` y las pruebas (`test/places_catalog_test.dart`, `test/collection_state_test.dart`, `test/collection_screen_test.dart`), respaldada por `flutter analyze`, `flutter test`, pruebas en Chrome y validación del APK. |
