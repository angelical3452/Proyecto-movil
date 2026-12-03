import 'package:flutter/material.dart';

import '../models/Perfil.dart';
import '../services/auth_service.dart';
import '../widgets/avatar.dart';
import '../screens/home_docente.dart';
import '../screens/home_estudiante.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Perfil?>(
      stream: AuthService().perfilActual(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final perfil = snapshot.data;
        final esDocente = perfil?.rol ?? false;

        // Detectar el tema actual
        final dark = Theme.of(context).brightness == Brightness.dark;

        return Scaffold(
          appBar: AppBar(
            surfaceTintColor: Colors.transparent,
            elevation: 1,
            shadowColor: Colors.black26,
            toolbarHeight: 80,
            automaticallyImplyLeading: false,
            titleSpacing: 20,

            title: Row(
              children: [
                Image.asset('assets/images/unilogo.png', width: 50, height: 50),

                const Spacer(),

                Flexible(
                  child: Text(
                    '${esDocente ? 'Prof.' : 'Estudiante'} ${perfil?.usuario ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: dark ? Colors.white : const Color(0xFF1C1C1C),
                    ),
                  ),
                ),
              ],
            ),

            // El avatar queda anclado al extremo derecho.
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(child: MyAvatar()),
              ),
            ],
          ),

          body: esDocente ? HomeDocenteScreen() : const EstudianteHomeScreen(),
        );
      },
    );
  }
}
