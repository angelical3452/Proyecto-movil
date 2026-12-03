import 'package:flutter/material.dart';

import '../services/asignatura_service.dart';

class HomeDocenteScreen extends StatefulWidget {
  const HomeDocenteScreen({super.key});

  @override
  State<HomeDocenteScreen> createState() => _HomeDocenteScreenState();
}

class _HomeDocenteScreenState extends State<HomeDocenteScreen> {
  final AsignaturaService _asignaturaService = AsignaturaService();

  late Future<Map<String, dynamic>> _resumenFuture;

  @override
  void initState() {
    super.initState();
    _cargarResumen();
  }

  void _cargarResumen() {
    _resumenFuture = _asignaturaService.obtenerResumenDocente();
  }

  Future<void> _actualizar() async {
    setState(() {
      _cargarResumen();
    });

    await _resumenFuture;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;

    final fondoTarjeta = theme.cardColor;
    final textoPrincipal = colors.onSurface;

    final textoSecundario = dark
        ? const Color(0xFFA9B0A8)
        : const Color(0xFF666666);

    final fondoSuave = dark ? const Color(0xFF232B25) : const Color(0xFFF4F6F4);

    return SafeArea(
      child: FutureBuilder<Map<String, dynamic>>(
        future: _resumenFuture,
        builder: (context, snapshot) {
          final cargando = snapshot.connectionState == ConnectionState.waiting;

          final error = snapshot.hasError;

          final resumen = snapshot.data;

          final materias = resumen?['materias'] ?? 0;
          final estudiantes = resumen?['estudiantes'] ?? 0;

          final proximaClase =
              resumen?['proximaClase'] as Map<String, dynamic>?;

          return RefreshIndicator(
            onRefresh: _actualizar,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                // ---------- Resumen ----------
                Row(
                  children: [
                    Expanded(
                      child: _tarjetaResumen(
                        valor: cargando
                            ? '...'
                            : error
                            ? '--'
                            : materias.toString(),
                        titulo: 'Materias Activas',
                        fondo: fondoTarjeta,
                        textoSecundario: textoSecundario,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _tarjetaResumen(
                        valor: cargando
                            ? '...'
                            : error
                            ? '--'
                            : estudiantes.toString(),
                        titulo: 'Estudiantes',
                        fondo: fondoTarjeta,
                        textoSecundario: textoSecundario,
                      ),
                    ),
                  ],
                ),

                if (error) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () {
                      setState(_cargarResumen);
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reintentar estadísticas'),
                  ),
                ],

                const SizedBox(height: 12),

                // ---------- Próxima clase ----------
                _tarjetaProximaClase(
                  cargando: cargando,
                  error: error,
                  clase: proximaClase,
                  fondoTarjeta: fondoTarjeta,
                ),

                const SizedBox(height: 24),

                // ---------- Acciones principales ----------
                Text(
                  'Acciones Principales',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: textoPrincipal,
                  ),
                ),

                const SizedBox(height: 16),

                _tarjetaAccion(
                  context: context,
                  titulo: 'Crear Asignatura',
                  etiqueta: 'Nuevo',
                  descripcion: 'Registrar nueva materia, vincular programa académico y definir horarios',
                  icono: Icons.add_circle,
                  color: const Color(0xFF005A2B),
                  colorIcono: const Color(0xFFD5F8D9),
                  colorEtiqueta: dark
                      ? const Color(0xFF303A33)
                      : const Color(0xFFE4E7E1),
                  textoEtiqueta: textoPrincipal,
                  textoPrincipal: textoPrincipal,
                  textoSecundario: textoSecundario,
                  fondoTarjeta: fondoTarjeta,
                  ruta: 'crear_asignatura',
                ),

                _tarjetaAccion(
                  context: context,
                  titulo: 'Mis Clases',
                  etiqueta: 'En curso',
                  descripcion: 'Gestionar clases activas, listado de estudiantes inscritos y asistencia',
                  icono: Icons.groups,
                  color: const Color(0xFF3D7A52),
                  colorIcono: const Color(0xFFD5F8D9),
                  colorEtiqueta: const Color(0xFFD5F8D9),
                  textoEtiqueta: const Color(0xFF005A2B),
                  textoPrincipal: textoPrincipal,
                  textoSecundario: textoSecundario,
                  fondoTarjeta: fondoTarjeta,
                  ruta: 'ver_asignaturas_prof',
                ),

                _tarjetaAccion(
                  context: context,
                  titulo: 'Historial de Asistencia',
                  etiqueta: 'Auditoría',
                  descripcion: 'Consultar reportes de asistencia pasados, bitácora de cambios y registros',
                  icono: Icons.history,
                  color: const Color(0xFFD50000),
                  colorIcono: const Color(0xFFFFE3E3),
                  colorEtiqueta: dark
                      ? const Color(0xFF303A33)
                      : const Color(0xFFE4E7E1),
                  textoEtiqueta: textoSecundario,
                  textoPrincipal: textoPrincipal,
                  textoSecundario: textoSecundario,
                  fondoTarjeta: fondoTarjeta,
                  ruta: 'docenteHistorial',
                ),

                // ---------- Herramientas rápidas ----------
                const SizedBox(height: 12),

                Text(
                  'HERRAMIENTAS RÁPIDAS',
                  style: TextStyle(
                    fontSize: 14,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w700,
                    color: textoSecundario,
                  ),
                ),

                const SizedBox(height: 12),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: fondoSuave,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.headset_mic_outlined,
                        size: 30,
                        color: Color(0xFF005A2B),
                      ),
                      const SizedBox(width: 14),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Soporte TIC Académico',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: textoPrincipal,
                              ),
                            ),
                            Text(
                              '¿Dificultades con el registro de clase?',
                              style: TextStyle(
                                fontSize: 13,
                                color: textoSecundario,
                              ),
                            ),
                          ],
                        ),
                      ),

                      TextButton(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Contacta al área de soporte TIC académico.',
                              ),
                            ),
                          );
                        },
                        child: const Text(
                          'Contactar',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF005A2B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ---------- Tarjeta de resumen ----------
  Widget _tarjetaResumen({
    required String valor,
    required String titulo,
    required Color fondo,
    required Color textoSecundario,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            valor,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Color(0xFF005A2B),
            ),
          ),
          const SizedBox(height: 2),
          Text(titulo, style: TextStyle(fontSize: 14, color: textoSecundario)),
        ],
      ),
    );
  }

  // ---------- Próxima clase ----------
  Widget _tarjetaProximaClase({
    required bool cargando,
    required bool error,
    required Map<String, dynamic>? clase,
    required Color fondoTarjeta,
  }) {
    final nombre = clase?['nombre']?.toString();
    final dia = clase?['dia']?.toString();
    final inicio = clase?['inicio']?.toString();
    final fin = clase?['fin']?.toString();
    final lugar = clase?['lugar']?.toString();

    String titulo;
    String detalle;

    if (cargando) {
      titulo = 'Cargando horario...';
      detalle = 'Consultando tus próximas clases';
    } else if (error) {
      titulo = 'No disponible';
      detalle = 'No se pudo consultar el horario';
    } else if (clase == null) {
      titulo = 'Sin clases programadas';
      detalle = 'Todavía no tienes horarios registrados';
    } else {
      titulo = nombre ?? 'Sin nombre';
      detalle = '$dia · $inicio - $fin · $lugar';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF00843D),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: fondoTarjeta.withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.timer_outlined,
              size: 28,
              color: Color(0xFFD5F8D9),
            ),
          ),

          const SizedBox(width: 16),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.circle, size: 9, color: Color(0xFF8DFFA3)),
                    SizedBox(width: 6),
                    Text(
                      'PRÓXIMA CLASE',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF8DFFA3),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 2),

                Text(
                  titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),

                Text(
                  detalle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFD5F8D9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Tarjetas de acciones ----------
  Widget _tarjetaAccion({
    required BuildContext context,
    required String titulo,
    required String etiqueta,
    required String descripcion,
    required IconData icono,
    required Color color,
    required Color colorIcono,
    required Color colorEtiqueta,
    required Color textoEtiqueta,
    required Color textoPrincipal,
    required Color textoSecundario,
    required Color fondoTarjeta,
    required String ruta,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: fondoTarjeta,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Navigator.pushNamed(context, ruta);
        },
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: color),

              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 70,
                        height: 70,
                        decoration: BoxDecoration(
                          color: colorIcono,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(icono, size: 30, color: color),
                      ),

                      const SizedBox(width: 18),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 5,
                              children: [
                                Text(
                                  titulo,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'serif',
                                    fontSize: 23,
                                    fontWeight: FontWeight.w500,
                                    color: textoPrincipal,
                                  ),
                                ),

                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorEtiqueta,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    etiqueta,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: textoEtiqueta,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 6),

                            Text(
                              descripcion,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                height: 1.4,
                                color: textoSecundario,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(width: 8),

                      Container(
                        width: 36,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDEDED),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.arrow_forward,
                          size: 22,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
