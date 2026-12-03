import 'dart:async';

import 'package:flutter/material.dart';

import '../routers/routers.dart';
import '../services/auth_service.dart';
import '../services/theme_controller.dart';

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _auth = AuthService();
  final _navKey = GlobalKey<NavigatorState>();

  StreamSubscription? _sub;
  bool _huboSesion = false;

  @override
  void initState() {
    super.initState();

    _sub = _auth.estadoAuth.listen((user) async {
      if (user == null) {
        ThemeController.setDark(false);

        if (_huboSesion) {
          _volverAlLogin();
        }

        _huboSesion = false;
        return;
      }

      _huboSesion = true;

      try {
        final perfil = await _auth.obtenerPerfil();

        if (!mounted) return;

        ThemeController.setDark(perfil?['tema'] == 'oscuro');
      } catch (e) {
        debugPrint('Error al cargar el tema: $e');
      }
    });
  }

  void _volverAlLogin() {
    final nav = _navKey.currentState;
    if (nav == null) return;

    nav.pushNamedAndRemoveUntil('/', (route) => false);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  ThemeData _tema(Brightness brightness) {
    final dark = brightness == Brightness.dark;

    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF007A33),
      brightness: brightness,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,

      scaffoldBackgroundColor: dark
          ? const Color(0xFF121613)
          : const Color(0xFFF8FAF6),

      cardColor: dark ? const Color(0xFF1E2420) : Colors.white,

      dividerColor: dark ? const Color(0xFF2F3731) : const Color(0xFFE4E7E1),

      appBarTheme: AppBarTheme(
        backgroundColor: dark ? const Color(0xFF1A1F1B) : Colors.white,
        foregroundColor: dark ? Colors.white : Colors.black,
        surfaceTintColor: Colors.transparent,
      ),

      textTheme: ThemeData(brightness: brightness).textTheme
          .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface),

      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: dark ? const Color(0xFF1A1F1B) : Colors.white,
        selectedItemColor: dark
            ? const Color(0xFF6FD98A)
            : const Color(0xFF007A33),
        unselectedItemColor: dark ? const Color(0xFFA9B0A8) : Colors.grey,
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF007A33),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.mode,
      builder: (context, mode, child) {
        return MaterialApp(
          navigatorKey: _navKey,
          title: 'Assistence App',
          initialRoute: '/',
          debugShowCheckedModeBanner: false,
          theme: _tema(Brightness.light),
          darkTheme: _tema(Brightness.dark),
          themeMode: mode,
          routes: getAplicationRouter(),
        );
      },
    );
  }
}
