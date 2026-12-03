import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../screens/home.dart';
import '../screens/login.dart';
import '../services/auth_service.dart';

/// Pantalla de arranque ("/"): si Firebase restaura una sesión activa
/// muestra Home; si no, Login.
///
/// Solo mira el PRIMER estado de autenticación. No reacciona a cambios
/// posteriores, para no pelearse con la navegación que ya hace tu Login
/// después de iniciar sesión.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Future<User?> _inicial = AuthService().estadoAuth.first;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<User?>(
      future: _inicial,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError || snap.data == null) {
          return LoginScreen();
        }
        return HomeScreen();
      },
    );
  }
}
