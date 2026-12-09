import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'base_datos.dart';
import 'estado.dart';
import 'pantallas/splash_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(RecuPartyApp(estado: await _crearEstado()));
}

// En Android, iOS y macOS los datos se guardan en la base SQLite del
// dispositivo. En web o si la base falla, la app sigue con datos en memoria.
Future<AppState> _crearEstado() async {
  final conSqlite = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);
  if (!conSqlite) return AppState();
  try {
    return await AppState.conBaseDatos(await BaseDatos.abrir());
  } catch (e) {
    debugPrint('No se pudo abrir la base de datos: $e');
    return AppState();
  }
}

class RecuPartyApp extends StatefulWidget {
  const RecuPartyApp({super.key, required this.estado});

  // El estado de toda la app se crea una sola vez en main().
  final AppState estado;

  @override
  State<RecuPartyApp> createState() => _RecuPartyAppState();
}

class _RecuPartyAppState extends State<RecuPartyApp> {
  @override
  void dispose() {
    widget.estado.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      estado: widget.estado,
      child: MaterialApp(
        title: 'RecuParty R1',
        debugShowCheckedModeBanner: false,
        locale: const Locale('es', 'MX'),
        supportedLocales: const [Locale('es', 'MX')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFFE91E63),
            brightness: Brightness.dark,
          ),
        ),
        home: const SplashPage(),
      ),
    );
  }
}
