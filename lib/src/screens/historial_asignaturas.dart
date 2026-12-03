import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../widgets/avatar.dart';
import '../services/asignatura_service.dart';

class DocenteHistorialScreen extends StatefulWidget {
  const DocenteHistorialScreen({super.key});

  @override
  State<DocenteHistorialScreen> createState() => _DocenteHistorialScreenState();
}

class _DocenteHistorialScreenState extends State<DocenteHistorialScreen> {
  final AsignaturaService _service = AsignaturaService();
  final TextEditingController _buscador = TextEditingController();

  String _periodoSeleccionado = 'Todos';
  String _busqueda = '';

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  Color get verde => const Color(0xFF007A33);
  Color get verdeClaro => const Color(0xFFDCFCE7);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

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
                'Historial de asignaturas',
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
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _service.historialDocenteStream(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _mensaje(
                icon: Icons.error_outline,
                texto: 'Error al cargar el historial.',
                detalle: snapshot.error.toString(),
              );
            }

            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final documentos = snapshot.data?.docs ?? [];

            // Solo asignaturas finalizadas.
            final historial = documentos.where((doc) {
              return doc.data()['estado'] == 'finalizada';
            }).toList();

            // Ordenar de más reciente a más antiguo.
            historial.sort((a, b) {
              final fechaA = a.data()['creadoEn'];
              final fechaB = b.data()['creadoEn'];

              if (fechaA is Timestamp && fechaB is Timestamp) {
                return fechaB.compareTo(fechaA);
              }

              return 0;
            });

            // Obtener periodos disponibles.
            final periodos =
                historial
                    .map((doc) => doc.data()['periodo']?.toString() ?? '')
                    .where((p) => p.isNotEmpty)
                    .toSet()
                    .toList()
                  ..sort((a, b) => b.compareTo(a));

            // Aplicar búsqueda y filtro.
            final filtradas = historial.where((doc) {
              final data = doc.data();

              final nombre = (data['nombre'] ?? '').toString().toLowerCase();

              final programa = (data['programa'] ?? '')
                  .toString()
                  .toLowerCase();

              final periodo = (data['periodo'] ?? '').toString();

              final coincideBusqueda =
                  nombre.contains(_busqueda.toLowerCase()) ||
                  programa.contains(_busqueda.toLowerCase());

              final coincidePeriodo =
                  _periodoSeleccionado == 'Todos' ||
                  periodo == _periodoSeleccionado;

              return coincideBusqueda && coincidePeriodo;
            }).toList();

            final totalEstudiantes = historial.fold<int>(0, (total, doc) {
              final cantidad = doc.data()['totalEstudiantes'];
              return total + (cantidad is num ? cantidad.toInt() : 0);
            });

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Ruta superior.
                Row(
                  children: [
                    Text(
                      'Gestión Docente',
                      style: TextStyle(
                        color: verde,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      '  >  Historial Académico',
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 6),

                Text(
                  'Registro de asignaturas concluidas y periodos cursados',
                  style: TextStyle(
                    color: theme.colorScheme.onSurface,
                    fontSize: 13,
                  ),
                ),

                const SizedBox(height: 16),

                // Resumen histórico.
                _resumen(
                  total: historial.length,
                  estudiantes: totalEstudiantes,
                  dark: dark,
                ),

                const SizedBox(height: 16),

                // Buscador.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.dividerColor),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search,
                        color: theme.colorScheme.onSurfaceVariant,
                        size: 20,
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
                            fontSize: 13,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Buscar asignatura o programa...',
                            hintStyle: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 13,
                            ),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      if (_busqueda.isNotEmpty)
                        IconButton(
                          onPressed: () {
                            _buscador.clear();
                            setState(() {
                              _busqueda = '';
                            });
                          },
                          icon: const Icon(Icons.close, size: 18),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Filtros dinámicos.
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filtro('Todos', dark),
                      ...periodos.map(
                        (periodo) => Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: _filtro(periodo, dark),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Cantidad de resultados.
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Asignaturas finalizadas',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      '${filtradas.length} resultados',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Lista de asignaturas.
                if (filtradas.isEmpty)
                  _mensaje(
                    icon: Icons.menu_book_outlined,
                    texto: historial.isEmpty
                        ? 'Aún no tienes asignaturas finalizadas.'
                        : 'No se encontraron asignaturas.',
                    detalle: historial.isEmpty
                        ? 'Cuando finalices una asignatura, aparecerá aquí.'
                        : 'Intenta cambiar los filtros o la búsqueda.',
                  )
                else
                  ...filtradas.map((doc) {
                    final data = doc.data();

                    return _tarjeta(
                      id: doc.id,
                      nombre: data['nombre']?.toString() ?? 'Sin nombre',
                      programa: data['programa']?.toString() ?? 'Sin programa',
                      periodo: data['periodo']?.toString() ?? 'Sin periodo',
                      estudiantes:
                          (data['totalEstudiantes'] as num?)?.toInt() ?? 0,
                      dark: dark,
                    );
                  }),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _resumen({
    required int total,
    required int estudiantes,
    required bool dark,
  }) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: verdeClaro,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.menu_book, color: verde, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'HISTÓRICO',
                  style: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$total ${total == 1 ? 'asignatura' : 'asignaturas'}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  '$estudiantes estudiantes matriculados en el histórico',
                  style: TextStyle(
                    fontSize: 11,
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

  Widget _filtro(String periodo, bool dark) {
    final seleccionado = _periodoSeleccionado == periodo;

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        setState(() {
          _periodoSeleccionado = periodo;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: seleccionado ? verde : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: seleccionado ? verde : Theme.of(context).dividerColor,
          ),
        ),
        child: Text(
          periodo,
          style: TextStyle(
            color: seleccionado
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _tarjeta({
    required String id,
    required String nombre,
    required String programa,
    required String periodo,
    required int estudiantes,
    required bool dark,
  }) {
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.dividerColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            Navigator.pushNamed(context, 'docenteDetalle', arguments: id);
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: dark
                                  ? const Color(0xFF244A32)
                                  : verdeClaro,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              periodo,
                              style: TextStyle(
                                color: dark
                                    ? const Color(0xFF9BE7AD)
                                    : const Color(0xFF14532D),
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Row(
                              children: [
                                Icon(
                                  Icons.people_outline,
                                  size: 14,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    '$estudiantes estudiantes',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        nombre,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        programa,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.check_circle,
                            color: Color(0xFF16A34A),
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            'Finalizada',
                            style: TextStyle(
                              color: Color(0xFF16A34A),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF29332C)
                        : const Color(0xFFF6F8F6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.chevron_right,
                    color: dark
                        ? const Color(0xFF9BE7AD)
                        : const Color(0xFF14532D),
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mensaje({
    required IconData icon,
    required String texto,
    required String detalle,
  }) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      child: Column(
        children: [
          Icon(icon, size: 45, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            detalle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
