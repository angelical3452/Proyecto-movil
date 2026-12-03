import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/asignatura_service.dart';
import '../widgets/avatar.dart';

class DocenteDetalleAsignaturaScreen extends StatefulWidget {
  const DocenteDetalleAsignaturaScreen({super.key});

  @override
  State<DocenteDetalleAsignaturaScreen> createState() =>
      _DocenteDetalleAsignaturaScreenState();
}

class _DocenteDetalleAsignaturaScreenState
    extends State<DocenteDetalleAsignaturaScreen> {
  final AsignaturaService _service = AsignaturaService();
  final TextEditingController _buscador = TextEditingController();

  String? _sesionSeleccionada;
  String _busqueda = '';

  String? _asignaturaId;
  bool _argumentoLeido = false;

  Color get verde => const Color(0xFF007A33);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_argumentoLeido) {
      _argumentoLeido = true;
      _asignaturaId = ModalRoute.of(context)?.settings.arguments as String?;
    }
  }

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    if (_asignaturaId == null || _asignaturaId!.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detalles de asignatura')),
        body: const Center(
          child: Text('No se recibió el identificador de la asignatura.'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        shadowColor: Colors.black26,
        toolbarHeight: 80,
        titleSpacing: 20,
        title: Row(
          children: [
            Expanded(
              child: Text(
                'Detalles de asignatura',
                style: TextStyle(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ),
            const MyAvatar(),
          ],
        ),
      ),
      body: SafeArea(
        child: StreamBuilder(
          stream: _service.asignaturaStream(_asignaturaId!),
          builder: (context, asignaturaSnapshot) {
            if (asignaturaSnapshot.hasError) {
              return _mensaje(
                Icons.error_outline,
                'No se pudo cargar la asignatura.',
              );
            }

            if (asignaturaSnapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (!asignaturaSnapshot.hasData ||
                !asignaturaSnapshot.data!.exists) {
              return _mensaje(
                Icons.menu_book_outlined,
                'La asignatura no existe o fue eliminada.',
              );
            }

            final data = asignaturaSnapshot.data!.data()!;

            final nombre = data['nombre']?.toString() ?? 'Sin nombre';
            final programa = data['programa']?.toString() ?? 'Sin programa';
            final periodo = data['periodo']?.toString() ?? 'Sin periodo';
            final estado = data['estado']?.toString() ?? 'Sin estado';

            final totalEstudiantes =
                (data['totalEstudiantes'] as num?)?.toInt() ?? 0;

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _service.estudiantesStream(_asignaturaId!),
              builder: (context, estudiantesSnapshot) {
                final estudiantes = estudiantesSnapshot.data?.docs ?? [];

                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('Asignaturas')
                      .doc(_asignaturaId)
                      .collection('Sesiones')
                      .snapshots(),
                  builder: (context, sesionesSnapshot) {
                    if (sesionesSnapshot.hasError) {
                      return _mensaje(
                        Icons.error_outline,
                        'No se pudieron cargar las sesiones.',
                      );
                    }

                    if (sesionesSnapshot.connectionState ==
                            ConnectionState.waiting &&
                        !sesionesSnapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final sesiones = sesionesSnapshot.data?.docs ?? [];

                    // Ordenar sesiones por fecha de inicio.
                    sesiones.sort((a, b) {
                      final fechaA = a.data()['inicio'];
                      final fechaB = b.data()['inicio'];

                      if (fechaA is Timestamp && fechaB is Timestamp) {
                        return fechaB.compareTo(fechaA);
                      }

                      return 0;
                    });

                    // Seleccionar la sesión más reciente por defecto.
                    final sesionActual = sesiones.isEmpty
                        ? null
                        : sesiones
                              .cast<
                                QueryDocumentSnapshot<Map<String, dynamic>>
                              >()
                              .firstWhere(
                                (s) => s.id == _sesionSeleccionada,
                                orElse: () => sesiones.first,
                              );

                    return ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        // Navegación y estado.
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Gestión Docente > Historial > $periodo',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: verde,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _estadoBadge(estado, dark),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // Información general.
                        _tarjetaGeneral(
                          nombre: nombre,
                          programa: programa,
                          periodo: periodo,
                          estudiantes: totalEstudiantes,
                          sesiones: sesiones.length,
                          dark: dark,
                        ),

                        const SizedBox(height: 20),

                        // Título de sesiones.
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Sesiones de clase',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              '${sesiones.length} sesiones',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 12),

                        if (sesiones.isEmpty)
                          _mensaje(
                            Icons.event_busy,
                            'Esta asignatura no tiene sesiones registradas.',
                          )
                        else ...[
                          // Selector de sesiones.
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: List.generate(sesiones.length, (index) {
                                final sesion = sesiones[index];
                                final fecha = sesion.data()['inicio'];

                                final fechaTexto = _formatearFecha(fecha);

                                final seleccionada =
                                    sesion.id == sesionActual?.id;

                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () {
                                      setState(() {
                                        _sesionSeleccionada = sesion.id;
                                        _busqueda = '';
                                        _buscador.clear();
                                      });
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: seleccionada
                                            ? verde
                                            : theme.cardColor,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: seleccionada
                                              ? verde
                                              : theme.dividerColor,
                                        ),
                                      ),
                                      child: Text(
                                        'Clase #${sesiones.length - index}'
                                        '\n$fechaTexto',
                                        style: TextStyle(
                                          color: seleccionada
                                              ? Colors.white
                                              : theme.colorScheme.onSurface,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),

                          const SizedBox(height: 16),

                          if (sesionActual != null)
                            _detalleSesion(
                              sesionId: sesionActual.id,
                              datosSesion: sesionActual.data(),
                              estudiantes: estudiantes,
                              dark: dark,
                            ),
                        ],
                      ],
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // INFORMACIÓN GENERAL
  // ------------------------------------------------------------

  Widget _tarjetaGeneral({
    required String nombre,
    required String programa,
    required String periodo,
    required int estudiantes,
    required int sesiones,
    required bool dark,
  }) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Periodo académico $periodo',
            style: TextStyle(
              color: verde,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            nombre,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '$programa • $estudiantes estudiantes',
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _estadistica(
                  Icons.people_outline,
                  '$estudiantes',
                  'Estudiantes',
                  dark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _estadistica(
                  Icons.event_available,
                  '$sesiones',
                  'Sesiones dictadas',
                  dark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _estadistica(IconData icon, String valor, String titulo, bool dark) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF29332C) : const Color(0xFFF6F8F6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, color: verde, size: 21),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  valor,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 10,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // DETALLE DE SESIÓN Y ASISTENCIAS
  // ------------------------------------------------------------

  Widget _detalleSesion({
    required String sesionId,
    required Map<String, dynamic> datosSesion,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> estudiantes,
    required bool dark,
  }) {
    final theme = Theme.of(context);

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _service.asistenciasStream(_asignaturaId!, sesionId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _mensaje(
            Icons.error_outline,
            'Error al consultar las asistencias.',
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(30),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final asistencias = snapshot.data?.docs ?? [];

        // Relacionar asistencias con estudiantes matriculados.
        final registros = <Map<String, dynamic>>[];

        for (final estudiante in estudiantes) {
          final alumno = estudiante.data();

          final uid = alumno['uid']?.toString();
          final correo = alumno['correo']?.toString().toLowerCase();

          final asistencia = asistencias
              .cast<QueryDocumentSnapshot<Map<String, dynamic>>?>()
              .firstWhere((a) {
                if (a == null) return false;

                final info = a.data();

                return a.id == estudiante.id ||
                    (uid != null &&
                        (a.id == uid || info['uid']?.toString() == uid)) ||
                    (correo != null &&
                        info['correo']?.toString().toLowerCase() == correo);
              }, orElse: () => null);

          registros.add({
            'nombre': alumno['nombre']?.toString() ?? 'Sin nombre',
            'correo': correo ?? '',
            'asistencia': asistencia?.data(),
            'registrado': asistencia != null,
          });
        }

        // Buscar estudiantes.
        final filtrados = registros.where((registro) {
          final nombre = registro['nombre'].toString().toLowerCase();
          final correo = registro['correo'].toString().toLowerCase();

          return nombre.contains(_busqueda.toLowerCase()) ||
              correo.contains(_busqueda.toLowerCase());
        }).toList();

        int asistieron = 0;
        int tarde = 0;
        int ausentes = 0;

        for (final registro in registros) {
          final estado = _estadoAsistencia(registro);

          if (estado == 'asistio') {
            asistieron++;
          } else if (estado == 'tarde') {
            tarde++;
          } else {
            ausentes++;
          }
        }

        final fecha = datosSesion['inicio'];
        final fin = datosSesion['fin'];

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.dividerColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Detalle de sesión',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '${_formatearFecha(fecha)}'
                ' • ${_formatearHora(fecha)}'
                ' - ${_formatearHora(fin)}',
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),

              const SizedBox(height: 16),

              // Contadores.
              Row(
                children: [
                  _contador(asistieron, 'Asistió', Colors.green),
                  const SizedBox(width: 8),
                  _contador(tarde, 'Tarde', Colors.orange),
                  const SizedBox(width: 8),
                  _contador(ausentes, 'No asistió', Colors.red),
                ],
              ),

              const SizedBox(height: 16),

              // Buscador.
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xFF29332C)
                      : const Color(0xFFF6F8F6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search,
                      color: theme.colorScheme.onSurfaceVariant,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _buscador,
                        onChanged: (valor) {
                          setState(() {
                            _busqueda = valor.trim();
                          });
                        },
                        style: TextStyle(
                          color: theme.colorScheme.onSurface,
                          fontSize: 12,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Buscar estudiante...',
                          hintStyle: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    if (_busqueda.isNotEmpty)
                      IconButton(
                        onPressed: () {
                          _buscador.clear();
                          setState(() => _busqueda = '');
                        },
                        icon: const Icon(Icons.close, size: 17),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              Text(
                'Listado de estudiantes (${filtrados.length})',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: theme.colorScheme.onSurface,
                ),
              ),

              const SizedBox(height: 10),

              if (filtrados.isEmpty)
                _mensaje(Icons.people_outline, 'No se encontraron estudiantes.')
              else
                ...filtrados.map((registro) {
                  final estado = _estadoAsistencia(registro);

                  final color = estado == 'asistio'
                      ? Colors.green
                      : estado == 'tarde'
                      ? Colors.orange
                      : Colors.red;

                  final etiqueta = estado == 'asistio'
                      ? 'Asistió'
                      : estado == 'tarde'
                      ? 'Llegó tarde'
                      : 'No asistió';

                  final nombre = registro['nombre'].toString();

                  return _tarjetaEstudiante(
                    nombre: nombre,
                    correo: registro['correo'].toString(),
                    estado: etiqueta,
                    color: color,
                  );
                }),
            ],
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------
  // COMPONENTES
  // ------------------------------------------------------------

  Widget _contador(int cantidad, String titulo, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.10),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            Text(
              '$cantidad',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: color,
              ),
            ),
            Text(
              titulo,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjetaEstudiante({
    required String nombre,
    required String correo,
    required String estado,
    required Color color,
  }) {
    final theme = Theme.of(context);

    final iniciales = nombre.trim().isEmpty
        ? '?'
        : nombre
              .trim()
              .split(RegExp(r'\s+'))
              .take(2)
              .map((p) => p[0].toUpperCase())
              .join();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? const Color(0xFF29332C)
            : const Color(0xFFF6F8F6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color.withOpacity(0.15),
            child: Text(
              iniciales,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nombre,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                if (correo.isNotEmpty)
                  Text(
                    correo,
                    style: TextStyle(
                      fontSize: 10,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              estado,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 9,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _estadoBadge(String estado, bool dark) {
    final finalizada = estado.toLowerCase() == 'finalizada';

    final color = finalizada ? Colors.green : Colors.orange;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        estado.toUpperCase(),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 9,
        ),
      ),
    );
  }

  Widget _mensaje(IconData icono, String texto) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30),
      child: Column(
        children: [
          Icon(icono, size: 40, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 10),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // UTILIDADES
  // ------------------------------------------------------------

  String _estadoAsistencia(Map<String, dynamic> registro) {
    if (registro['registrado'] != true) {
      return 'ausente';
    }

    final data = registro['asistencia'] as Map<String, dynamic>?;

    if (data == null) return 'ausente';

    final estado =
        (data['estado'] ?? data['estadoAsistencia'] ?? data['tipo'] ?? '')
            .toString()
            .toLowerCase()
            .trim();

    if (estado.contains('tarde') || estado.contains('retardo')) {
      return 'tarde';
    }

    if (estado.contains('asist') || estado.contains('presente')) {
      return 'asistio';
    }

    return 'ausente';
  }

  String _formatearFecha(dynamic valor) {
    if (valor is! Timestamp) return 'Fecha no disponible';

    final fecha = valor.toDate();

    const meses = [
      'Ene',
      'Feb',
      'Mar',
      'Abr',
      'May',
      'Jun',
      'Jul',
      'Ago',
      'Sep',
      'Oct',
      'Nov',
      'Dic',
    ];

    return '${fecha.day} ${meses[fecha.month - 1]} ${fecha.year}';
  }

  String _formatearHora(dynamic valor) {
    if (valor is! Timestamp) return '--:--';

    final fecha = valor.toDate();

    final hora = fecha.hour.toString().padLeft(2, '0');
    final minuto = fecha.minute.toString().padLeft(2, '0');

    return '$hora:$minuto';
  }
}
