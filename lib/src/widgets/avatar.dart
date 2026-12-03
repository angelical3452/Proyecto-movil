import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/auth_service.dart';

class MyAvatar extends StatefulWidget {
  const MyAvatar({super.key});

  @override
  State<MyAvatar> createState() => _MyAvatarState();
}

class _MyAvatarState extends State<MyAvatar> {
  final AuthService _auth = AuthService();

  String? _fotoBase64;
  String _correo = '';
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargarPerfil();
  }

  Future<void> _cargarPerfil() async {
    try {
      final perfil = await _auth.obtenerPerfil();

      if (!mounted) return;

      setState(() {
        _fotoBase64 = perfil?['fotoBase64'] as String?;
        _correo = _auth.usuarioActual?.email ?? '';
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _correo = _auth.usuarioActual?.email ?? '';
        _cargando = false;
      });
    }
  }

  // Obtiene las iniciales del correo.
  // Ejemplo: m.o@udla.edu.co -> MO
  String _obtenerIniciales(String correo) {
    final usuario = correo.split('@').first;

    final partes = usuario
        .split(RegExp(r'[._-]+'))
        .where((parte) => parte.isNotEmpty)
        .toList();

    if (partes.isEmpty) return '?';

    return partes.take(2).map((parte) => parte[0].toUpperCase()).join();
  }

  Widget _construirImagen() {
    if (_cargando) {
      return const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Color(0xFF005A2B),
          ),
        ),
      );
    }

    if (_fotoBase64 != null && _fotoBase64!.isNotEmpty) {
      try {
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(
            base64Decode(_fotoBase64!),
            width: 52,
            height: 52,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _construirIniciales(),
          ),
        );
      } catch (_) {
        return _construirIniciales();
      }
    }

    return _construirIniciales();
  }

  Widget _construirIniciales() {
    return Center(
      child: Text(
        _obtenerIniciales(_correo),
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: Color(0xFF005A2B),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    // Colores dinámicos
    final fondoMenu = dark ? const Color(0xFF1E2420) : Colors.white;

    final colorTexto = dark ? Colors.white : const Color(0xFF1C1C1C);

    final colorSecundario = dark
        ? const Color(0xFFA9B0A8)
        : const Color(0xFF555B55);

    final colorIcono = dark ? const Color(0xFF6FD98A) : const Color(0xFF005A2B);

    final colorDivisor = dark
        ? const Color(0xFF2F3731)
        : const Color(0xFFE4E7E1);

    return PopupMenuButton<String>(
      offset: const Offset(0, 56),
      color: fondoMenu,
      surfaceTintColor: fondoMenu,
      elevation: 8,
      constraints: const BoxConstraints(minWidth: 280),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (value) {},
      itemBuilder: (context) => [
        // Información del usuario
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _auth.usuarioActual?.displayName ?? 'Mi cuenta',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: colorTexto,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _correo,
                style: TextStyle(fontSize: 13, color: colorSecundario),
              ),
            ],
          ),
        ),

        PopupMenuDivider(height: 1, color: colorDivisor),

        // Mi perfil
        PopupMenuItem<String>(
          value: 'perfil',
          onTap: () => Navigator.pushNamed(context, 'perfil'),
          height: 56,
          child: Row(
            children: [
              Icon(Icons.person_outline, size: 22, color: colorIcono),
              const SizedBox(width: 14),
              Text(
                'Mi perfil',
                style: TextStyle(fontSize: 16, color: colorTexto),
              ),
            ],
          ),
        ),

        // Configuración
        PopupMenuItem<String>(
          value: 'config',
          onTap: () => Navigator.pushNamed(context, 'configuracion'),
          height: 56,
          child: Row(
            children: [
              Icon(Icons.settings_outlined, size: 22, color: colorSecundario),
              const SizedBox(width: 14),
              Text(
                'Configuración',
                style: TextStyle(fontSize: 16, color: colorTexto),
              ),
            ],
          ),
        ),

        // Cerrar sesión
        PopupMenuItem<String>(
          value: 'logout',
          onTap: () async {
            await _auth.cerrarSesion();

            if (!context.mounted) return;

            Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
          },
          height: 56,
          child: const Row(
            children: [
              Icon(Icons.logout, size: 22, color: Color(0xFFD50000)),
              SizedBox(width: 14),
              Text(
                'Cerrar sesión',
                style: TextStyle(fontSize: 16, color: Color(0xFFD50000)),
              ),
            ],
          ),
        ),
      ],

      // Avatar
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF293A2D) : const Color(0xFFD5F8D9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: dark ? const Color(0xFF6FD98A) : const Color(0xFFA8E6B0),
              ),
            ),
            child: _construirImagen(),
          ),

          Positioned(
            right: -3,
            bottom: -3,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: const Color(0xFF5E9E6E),
                shape: BoxShape.circle,
                border: Border.all(
                  color: dark
                      ? const Color(0xFF1A1F1B)
                      : const Color(0xFFF6F8F3),
                  width: 2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
