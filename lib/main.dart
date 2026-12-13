import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'providers/collection_provider.dart';
import 'providers/places_catalog_provider.dart';
import 'services/overpass_places_service.dart';
import 'services/places_catalog_repository.dart';
import 'services/visits_repository.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  runApp(FotosYGpsApp(preferences: preferences));
}

class FotosYGpsApp extends StatelessWidget {
  const FotosYGpsApp({super.key, required this.preferences});

  final SharedPreferences preferences;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<SharedPreferences>.value(value: preferences),
        Provider<http.Client>(
          create: (_) => http.Client(),
          dispose: (_, client) => client.close(),
        ),
        Provider<VisitsRepository>(
          create: (context) =>
              VisitsRepository(preferences: context.read<SharedPreferences>()),
        ),
        ChangeNotifierProvider<PlacesCatalogProvider>(
          create: (context) => PlacesCatalogProvider(
            repository: PlacesCatalogRepository(
              remoteSource: OverpassPlacesService(
                client: context.read<http.Client>(),
              ),
              preferences: context.read<SharedPreferences>(),
            ),
          )..load(),
        ),
        ChangeNotifierProxyProvider<PlacesCatalogProvider, CollectionProvider>(
          create: (context) => CollectionProvider(
            visitsRepository: context.read<VisitsRepository>(),
          )..load(),
          update: (_, catalog, collection) =>
              collection!..setCatalog(catalog.places),
        ),
      ],
      child: MaterialApp(
        title: 'Fotos y GPS',
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.dark,
        darkTheme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF00BFA5),
            brightness: Brightness.dark,
          ),
        ),
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF00897B),
            brightness: Brightness.light,
          ),
        ),
        home: const HomeScreen(),
      ),
    );
  }
}
