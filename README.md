# Quito Collector

## Alcance implementado

Quito Collector extiende `fotosygps_flutter`: la aplicación ya tiene un catálogo de lugares, estado compartido con Provider, persistencia local de visitas y verificación de una visita usando la lectura GPS asociada a una foto guardada.

La integración todavía no incluye una pantalla de colección/progreso. `HomeScreen` continúa mostrando Cámara y Galería; los providers exponen el estado para que las pantallas del Bloque B puedan consumirlo. La fuente Overpass tampoco clasifica las zonas de Quito: los lugares que obtiene usan `Quito (zona por asignar)`.

### Dependencias relevantes

Las dependencias necesarias ya están declaradas en `pubspec.yaml`:

- `provider`: `MultiProvider`, providers y estado reactivo con `ChangeNotifier`.
- `http`: cliente HTTP usado por la fuente Overpass.
- `shared_preferences`: caché del catálogo y persistencia de visitas, con claves independientes.
- `geolocator`: permisos y lecturas GPS de la cámara.

No se agregó una dependencia para esta etapa de documentación.

## Arquitectura y flujo de datos

### Catálogo

1. `assets/data/lugares_quito.json` contiene el catálogo curado incluido con la aplicación. El documento usa una versión de formato y una lista `places`.
2. `LugarQuito` representa cada lugar (`id`, nombre, zona, categoría, coordenadas, radio, estado activo y fuente). Su parseo valida campos requeridos, coordenadas y radio.
3. `PlacesCatalogSource` define el contrato de consulta remota y el tipo de error recuperable (`CatalogException`).
4. `OverpassPlacesService` implementa ese contrato con una consulta HTTP a Overpass para lugares de interés dentro de un área de Quito. Convierte elementos con nombre y coordenadas a `LugarQuito`; los IDs se identifican con `osm:` y su zona queda como `Quito (zona por asignar)`.
5. `PlacesCatalogRepository` coordina persistencia y fuentes. Lee primero la caché; si no está disponible o es inválida, carga el asset curado. Al refrescar, conserva el respaldo local, consulta la fuente remota, combina por ID y guarda el resultado en caché. Los registros remotos sustituyen campos del mismo ID; los IDs remotos nuevos se agregan.
6. `PlacesCatalogProvider` expone `places`, `activePlaces`, `origin`, `updatedAt`, `error`, `isLoading` e `isRefreshing`. Su `load()` muestra primero el resultado local y luego inicia una actualización remota en segundo plano. También ofrece `refresh()` y `nearestActivePlace(gps)`.

El estado `error` puede contener una advertencia junto con un catálogo local utilizable; por ejemplo, si falla Overpass pero el respaldo local está disponible.

### Visitas y estado compartido

`main.dart` obtiene `SharedPreferences`, crea el cliente HTTP y conecta las dependencias con `MultiProvider`:

- `PlacesCatalogProvider` recibe un `PlacesCatalogRepository` y comienza la carga del catálogo.
- `CollectionProvider` recibe un `VisitsRepository` y sincroniza los lugares del catálogo mediante `ChangeNotifierProxyProvider`.
- `VisitsRepository` serializa y restaura `VisitaRegistrada` desde la clave local `quito_collector.visits.v1`.
- `VisitaRegistrada` guarda identificador, lugar, fecha, estado de verificación, coordenadas y precisión GPS disponibles, fecha de la lectura GPS, distancia calculada y `fotoId`.

Al volver del editor con una foto guardada, `camera_screen.dart` utiliza el GPS de `saved.exif.gps`. Con GPS, `CollectionProvider.registerNearestVisit()` busca el lugar activo más cercano y registra la visita. Sin GPS, la cámara permite escoger el lugar y registra la visita como pendiente de GPS. Si no hay lugares activos no crea una visita asociada.

La cámara conserva su propio ciclo de vida de `CameraController` y de la suscripción GPS. Solo lee Provider de forma puntual al guardar la foto; no envuelve el árbol completo de cámara en un `Consumer`.

## Regla de colección y progreso

`VisitVerificationService` calcula la distancia entre la ubicación GPS y el lugar con la fórmula de Haversine. Para que una visita cuente como colección válida, se deben cumplir las tres condiciones:

- **Distancia:** hasta `min(lugar.radioMetros, 100 m)`, inclusive.
- **Precisión:** lectura disponible y `<= 30 m`.
- **Antigüedad:** la lectura tiene marca temporal y su diferencia respecto a la captura es `>= 0` y `< 30 s`.

Los umbrales son configurables en el constructor del verificador, con esos valores como predeterminados.

### Estados `EstadoVerificacionVisita`

- `coleccionado`: la lectura cumple precisión y antigüedad, y la distancia está dentro del límite.
- `fueraDeRango`: GPS, precisión y antigüedad son válidos, pero la distancia excede el límite. Se almacena `distanciaMetros` para mostrar una aproximación.
- `pendienteGps`: no hay lectura GPS.
- `pendientePrecision`: falta la precisión, no es válida o supera `30 m`.
- `pendienteAntiguedad`: falta la marca temporal, es posterior a la captura o tiene `30 s` o más.

La validación se efectúa en ese orden: GPS, precisión, antigüedad y distancia. Un resultado pendiente o fuera de rango se conserva como visita/recuerdo, pero no cuenta para el progreso.

### Recuerdos repetidos y conteo

Cada llamada a `registerVisit()` agrega y persiste una nueva visita; no reemplaza los recuerdos anteriores de ese lugar. `CollectionProvider.collectedPlaceIds` deriva un conjunto de IDs de lugar desde las visitas `coleccionado`. Por eso varias visitas válidas al mismo lugar no duplican el progreso.

`overallProgress` calcula:

`lugares activos únicos coleccionados / lugares activos del catálogo`

`progressByZone` aplica el mismo cálculo dentro de cada zona. Solo los IDs que están en el catálogo activo cuentan; visitas pendientes, fuera de rango o a lugares inactivos no aumentan el numerador. `CollectionProgress` expone `collected`, `total` y `fraction` (cero si el total es cero).

## Caché, resiliencia y responsabilidades

- **Catálogo local:** el repositorio intenta leer la caché del catálogo (`quito_collector.catalog.v1`) y recurre al asset curado si falta o no se puede usar. Si el asset es inválido o no se puede cargar, propaga un `CatalogException`; no sustituye el error por una lista vacía.
- **Actualización remota:** al iniciar la aplicación, el provider carga el catálogo disponible y ejecuta el refresco en segundo plano. Una respuesta remota vacía, un fallo HTTP/red/timeout o datos inválidos se exponen como advertencia y se conserva el catálogo local. Si falla el guardado de caché, los lugares remotos obtenidos siguen disponibles en memoria con la advertencia correspondiente.
- **Visitas:** `VisitsRepository` maneja JSON versionado en otra clave de `SharedPreferences` y comunica errores mediante `VisitsRepositoryException`. Las visitas no dependen de conservar el archivo JPEG.
- **Fotos:** `PhotoStorageService` sigue a cargo de guardar, cargar, borrar y exportar archivos/imágenes; sus implementaciones varían por plataforma. La lista de visitas no se almacena como parte de ese servicio.
- **Cámara:** el estado de cámara, captura y flujo GPS sigue siendo local a `CameraScreen`. La interacción con Provider ocurre al terminar el editor y guardar la imagen, reduciendo reconstrucciones innecesarias del preview y evitando transferir el ciclo de vida del controlador a un provider global.

`SharedPreferences` proporciona persistencia local sencilla, no una base de datos cifrada. La caché y las visitas están separadas por clave, pero ambas usan el mismo mecanismo de preferencias.

## Guía rápida para el Bloque B

### Estado que ya se puede consumir desde la UI

Con `context.watch<PlacesCatalogProvider>()` o `Selector` se pueden presentar el catálogo, sus estados de carga/refresco, el origen, fecha de actualización y advertencias; la actualización se solicita con `refresh()`.

Con `context.watch<CollectionProvider>()` se pueden leer `visits`, `collectedPlaceIds`, `overallProgress`, `progressByZone`, `isLoading` y `error`. Para acciones que no deben suscribir/reconstruir el widget, se puede usar `context.read<CollectionProvider>()`. La escritura se realiza con `registerVisit(...)`; para asociar automáticamente la lectura GPS con el lugar activo más cercano existe `registerNearestVisit(...)`.

Los providers ya notifican cambios, pero todavía no hay una pantalla que presente el catálogo, el progreso general/por zona, el historial de recuerdos o una acción manual de refresco. Tampoco se fusionan lugares duplicados de distintas fuentes por similitud geográfica o nombre: el repositorio combina por ID.

### Pruebas existentes

Ejecutar desde la raíz del proyecto:

```shell
flutter test
flutter analyze
```

- `test/collection_state_test.dart`: estados válido, lejos, sin GPS, precisión insuficiente y lectura antigua; persistencia y restauración de visitas; progreso único por lugar y zona, excluyendo lugares inactivos.
- `test/places_catalog_test.dart`: validación/serialización de modelos, carga local, variedad del asset, respaldo ante error remoto, guardado y lectura de caché, actualización de registros del mismo ID y manejo de respuestas Overpass inválidas, HTTP y timeout.
- `test/widget_test.dart`: pruebas existentes del procesamiento EXIF/efectos y widgets GPS/selector; no es una prueba de integración de la nueva pantalla de colección.

### Pendiente de construir y verificar

- Diseñar e implementar las pantallas/controles de catálogo, colección, progreso e historial; decidir con el equipo cómo presentar errores y advertencias.
- Revisar con datos reales si la fusión por ID y las zonas `Quito (zona por asignar)` son suficientes; definir cómo se catalogan o agrupan los lugares remotos.
- Probar en dispositivos físicos permisos GPS, precisión y timestamps, funcionamiento sin conexión, persistencia entre reinicios y el comportamiento al editar/refrescar GPS después de una captura.
- Añadir pruebas de widgets/integración cuando existan las pantallas, además de casos de error de almacenamiento y flujos reales de cámara.
- Completar en pareja los aportes, decisiones de diseño, commits y evaluación de herramientas de IA usando las plantillas siguientes.

## Registro de aportes del equipo

Completar con información comprobable del repositorio. Registrar rutas modificadas y hashes/títulos de commits reales; no atribuir trabajo ni commits antes de verificarlos.

| Integrante | Aporte/tarea | Archivos reales | Commit(s) real(es) | Revisión o validación |
| --- | --- | --- | --- | --- |
| [Nombre] | [Qué implementó o revisó] | `[ruta/archivo.dart]` | `[hash corto — título]` | [Pruebas, revisión conjunta o pendiente] |
| [Nombre] | [Qué implementó o revisó] | `[ruta/archivo.dart]` | `[hash corto — título]` | [Pruebas, revisión conjunta o pendiente] |

### Plantilla para una interacción con IA

Registrar únicamente interacciones que hayan influido en una decisión o cambio del proyecto y completar la validación con resultados reales.

| Fecha | Integrante | Consulta/objetivo | Respuesta o propuesta evaluada | Decisión del equipo y motivo | Validación (archivos, pruebas o dispositivo) |
| --- | --- | --- | --- | --- | --- |
| [AAAA-MM-DD] | [Nombre] | [Consulta resumida] | [Propuesta que se evaluó] | [Aceptada, adaptada o descartada; por qué] | [Rutas y comandos/resultados reales] |
