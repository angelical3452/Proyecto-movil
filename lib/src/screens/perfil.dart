import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../services/asignatura_service.dart';

class PerfilScreen extends StatefulWidget {
  const PerfilScreen({super.key});

  @override
  State<PerfilScreen> createState() => _PerfilScreenState();
}

class _PerfilScreenState extends State<PerfilScreen> {
  final AuthService _auth = AuthService();
  final AsignaturaService _asignaturaService = AsignaturaService();

  late Future<Map<String, dynamic>?> _perfilFuture;
  late Future<Map<String, num>> _estadisticasFuture;

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  void _cargarDatos() {
    _perfilFuture = _auth.obtenerPerfil();
    _estadisticasFuture = _asignaturaService.obtenerEstadisticasDocente();
  }

  Future<void> _cerrarSesion() async {
    try {
      await _auth.cerrarSesion();

      // MyApp escucha authStateChanges y se encarga
      // de regresar automáticamente a la pantalla de login.
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error al cerrar sesión: $e')));
    }
  }

  Future<void> _copiarCorreo(String correo) async {
    await Clipboard.setData(ClipboardData(text: correo));

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Correo copiado al portapapeles'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;

    final verde = oscuro ? const Color(0xFF6FD98A) : const Color(0xFF005A2B);

    final tarjeta = oscuro ? const Color(0xFF1E2420) : Colors.white;

    final secundario = oscuro
        ? const Color(0xFF29332C)
        : const Color(0xFFF1F2EC);

    final texto = oscuro ? const Color(0xFFE8EDE8) : const Color(0xFF1C1C1C);

    final textoSecundario = oscuro ? Colors.white70 : Colors.grey.shade600;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: const Text(
          'Perfil Institucional',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        centerTitle: false,
      ),

      body: FutureBuilder<Map<String, dynamic>?>(
        future: _perfilFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError || !snapshot.hasData || snapshot.data == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 45, color: textoSecundario),
                  const SizedBox(height: 12),
                  Text(
                    'No se pudo cargar el perfil',
                    style: TextStyle(color: texto),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _cargarDatos();
                      });
                    },
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            );
          }

          final perfil = snapshot.data!;

          final usuario = perfil['usuario']?.toString() ?? 'Usuario';

          final correo =
              _auth.usuarioActual?.email ?? perfil['correo']?.toString() ?? '';

          final esDocente = perfil['rol'] == true;

          final rol = esDocente ? 'DOCENTE TITULAR' : 'ESTUDIANTE';

          final fotoBase64 = perfil['fotoBase64']?.toString();

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // TARJETA PRINCIPAL DEL PERFIL
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: tarjeta,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(oscuro ? 0.15 : 0.06),
                        blurRadius: 15,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Icon(
                          Icons.eco_outlined,
                          size: 100,
                          color: verde.withOpacity(0.06),
                        ),
                      ),

                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // AVATAR, INDICADOR Y ROL
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Stack(
                                children: [
                                  Container(
                                    width: 100,
                                    height: 100,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: verde,
                                        width: 3,
                                      ),
                                    ),
                                    child: ClipOval(
                                      child: _construirAvatar(
                                        fotoBase64,
                                        secundario,
                                        textoSecundario,
                                      ),
                                    ),
                                  ),

                                  Positioned(
                                    bottom: 2,
                                    right: 2,
                                    child: Container(
                                      width: 23,
                                      height: 23,
                                      decoration: BoxDecoration(
                                        color: verde,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: tarjeta,
                                          width: 3,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.check,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(width: 18),

                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: verde.withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        rol,
                                        style: TextStyle(
                                          color: verde,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 1,
                                        ),
                                      ),
                                    ),

                                    const SizedBox(height: 8),

                                    Text(
                                      usuario,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Georgia',
                                        fontSize: 25,
                                        fontWeight: FontWeight.bold,
                                        color: texto,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 24),

                          // CORREO Y BOTÓN COPIAR
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: secundario,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.mail_outline,
                                  color: verde,
                                  size: 20,
                                ),

                                const SizedBox(width: 10),

                                Expanded(
                                  child: Text(
                                    correo,
                                    style: TextStyle(
                                      color: textoSecundario,
                                      fontSize: 13,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),

                                IconButton(
                                  tooltip: 'Copiar correo',
                                  onPressed: correo.isEmpty
                                      ? null
                                      : () => _copiarCorreo(correo),
                                  icon: Icon(
                                    Icons.copy,
                                    color: verde,
                                    size: 19,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // ESTADÍSTICAS
                if (esDocente)
                  FutureBuilder<Map<String, num>>(
                    future: _estadisticasFuture,
                    builder: (context, estadisticasSnapshot) {
                      if (estadisticasSnapshot.connectionState ==
                          ConnectionState.waiting) {
                        return Row(
                          children: [
                            Expanded(
                              child: _tarjetaEstadistica(
                                valor: '...',
                                titulo: 'Materias Activas',
                                icono: Icons.menu_book_outlined,
                                tarjeta: tarjeta,
                                verde: verde,
                                texto: texto,
                                textoSecundario: textoSecundario,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: _tarjetaEstadistica(
                                valor: '...',
                                titulo: 'Horas Semanales',
                                icono: Icons.access_time,
                                tarjeta: tarjeta,
                                verde: verde,
                                texto: texto,
                                textoSecundario: textoSecundario,
                              ),
                            ),
                          ],
                        );
                      }

                      if (estadisticasSnapshot.hasError ||
                          !estadisticasSnapshot.hasData) {
                        return Column(
                          children: [
                            Text(
                              'No se pudieron cargar las estadísticas',
                              style: TextStyle(color: textoSecundario),
                            ),
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  _estadisticasFuture = _asignaturaService
                                      .obtenerEstadisticasDocente();
                                });
                              },
                              child: const Text('Reintentar'),
                            ),
                          ],
                        );
                      }

                      final estadisticas = estadisticasSnapshot.data!;

                      final materias = estadisticas['materias'] ?? 0;

                      final horas = estadisticas['horas'] ?? 0;

                      final horasTexto = horas % 1 == 0
                          ? horas.toStringAsFixed(0)
                          : horas.toStringAsFixed(1);

                      return Row(
                        children: [
                          Expanded(
                            child: _tarjetaEstadistica(
                              valor: materias.toString(),
                              titulo: 'Materias Activas',
                              icono: Icons.menu_book_outlined,
                              tarjeta: tarjeta,
                              verde: verde,
                              texto: texto,
                              textoSecundario: textoSecundario,
                            ),
                          ),

                          const SizedBox(width: 16),

                          Expanded(
                            child: _tarjetaEstadistica(
                              valor: '${horasTexto}h',
                              titulo: 'Semanales',
                              icono: Icons.access_time,
                              tarjeta: tarjeta,
                              verde: verde,
                              texto: texto,
                              textoSecundario: textoSecundario,
                            ),
                          ),
                        ],
                      );
                    },
                  ),

                const SizedBox(height: 35),

                // CERRAR SESIÓN
                SizedBox(
                  height: 55,
                  child: ElevatedButton.icon(
                    onPressed: _cerrarSesion,
                    icon: const Icon(Icons.logout, color: Colors.white),
                    label: const Text(
                      'Cerrar Sesión Institucional',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF005A2B),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // CONSTRUCCIÓN DEL AVATAR
  Widget _construirAvatar(
    String? fotoBase64,
    Color secundario,
    Color textoSecundario,
  ) {
    if (fotoBase64 != null && fotoBase64.isNotEmpty) {
      try {
        final bytes = base64Decode(fotoBase64);

        return Image.memory(
          bytes,
          width: 100,
          height: 100,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return _avatarPredeterminado(secundario, textoSecundario);
          },
        );
      } catch (e) {
        return _avatarPredeterminado(secundario, textoSecundario);
      }
    }

    return _avatarPredeterminado(secundario, textoSecundario);
  }

  Widget _avatarPredeterminado(Color secundario, Color textoSecundario) {
    return Container(
      color: secundario,
      child: Icon(Icons.person, size: 55, color: textoSecundario),
    );
  }

  // TARJETAS DE ESTADÍSTICAS
  Widget _tarjetaEstadistica({
    required String valor,
    required String titulo,
    required IconData icono,
    required Color tarjeta,
    required Color verde,
    required Color texto,
    required Color textoSecundario,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
      decoration: BoxDecoration(
        color: tarjeta,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icono, color: verde, size: 25),

          const SizedBox(height: 10),

          Text(
            valor,
            style: TextStyle(
              color: texto,
              fontSize: 27,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 5),

          Text(
            titulo,
            textAlign: TextAlign.center,
            style: TextStyle(color: textoSecundario, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
