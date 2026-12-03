import 'package:flutter/material.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../widgets/avatar.dart';

class VerAsignaturasProfScreen extends StatefulWidget {
  const VerAsignaturasProfScreen({super.key});

  @override
  State<VerAsignaturasProfScreen> createState() =>
      _VerAsignaturasProfScreenState();
}

class _VerAsignaturasProfScreenState extends State<VerAsignaturasProfScreen> {
  final _searchController = TextEditingController();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  int _selectedFilter = 0;

  late Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _asignaturasFuture;

  @override
  void initState() {
    super.initState();
    _cargarAsignaturas();

    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // --------------------------------------------------
  // CARGAR ASIGNATURAS DEL DOCENTE AUTENTICADO
  // --------------------------------------------------

  void _cargarAsignaturas() {
    _asignaturasFuture = _obtenerAsignaturas();
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _obtenerAsignaturas() async {
    final usuario = _auth.currentUser;

    if (usuario == null) {
      throw Exception('No hay un docente autenticado.');
    }

    final consulta = await _db
        .collection('Asignaturas')
        .where('docenteUid', isEqualTo: usuario.uid)
        .get();

    final asignaturas = consulta.docs.toList();

    // Ordenar por nombre.
    asignaturas.sort((a, b) {
      final nombreA = a.data()['nombre']?.toString() ?? '';
      final nombreB = b.data()['nombre']?.toString() ?? '';

      return nombreA.toLowerCase().compareTo(nombreB.toLowerCase());
    });

    return asignaturas;
  }

  Future<void> _actualizar() async {
    setState(() {
      _cargarAsignaturas();
    });

    await _asignaturasFuture;
  }

  // --------------------------------------------------
  // FORMATEAR HORARIOS
  // --------------------------------------------------

  String _formatearHorarios(dynamic horarios) {
    if (horarios is! List || horarios.isEmpty) {
      return 'Sin horarios registrados';
    }

    final resultado = <String>[];

    for (final horario in horarios) {
      if (horario is! Map) continue;

      final dia = horario['dia']?.toString() ?? '';
      final inicio = horario['inicio']?.toString() ?? '';
      final fin = horario['fin']?.toString() ?? '';
      final lugar = horario['lugar']?.toString() ?? '';

      if (dia.isEmpty || inicio.isEmpty || fin.isEmpty) {
        continue;
      }

      final texto =
          '$dia $inicio-$fin'
          '${lugar.isNotEmpty ? ' • $lugar' : ''}';

      resultado.add(texto);
    }

    if (resultado.isEmpty) {
      return 'Sin horarios registrados';
    }

    return resultado.join('\n');
  }

  // --------------------------------------------------
  // OBTENER ETIQUETA DEL HORARIO MÁS PRÓXIMO
  // --------------------------------------------------

  Map<String, dynamic>? _obtenerProximoHorario(dynamic horarios) {
    if (horarios is! List || horarios.isEmpty) {
      return null;
    }

    const dias = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];

    final ahora = DateTime.now();
    final diaActual = ahora.weekday;
    final minutosActuales = ahora.hour * 60 + ahora.minute;

    Map<String, dynamic>? proximo;
    int? menorDiferencia;

    for (final horario in horarios) {
      if (horario is! Map) continue;

      final dia = horario['dia']?.toString();
      final inicio = horario['inicio']?.toString();

      if (dia == null || inicio == null) continue;

      final indiceDia = dias.indexWhere(
        (d) => d.toLowerCase() == dia.toLowerCase(),
      );

      if (indiceDia == -1) continue;

      final partes = inicio.split(':');

      if (partes.length != 2) continue;

      final hora = int.tryParse(partes[0]);
      final minuto = int.tryParse(partes[1]);

      if (hora == null ||
          minuto == null ||
          hora < 0 ||
          hora > 23 ||
          minuto < 0 ||
          minuto > 59) {
        continue;
      }

      final minutosInicio = hora * 60 + minuto;

      int diferenciaDias = (indiceDia + 1 - diaActual) % 7;

      if (diferenciaDias == 0 && minutosInicio < minutosActuales) {
        diferenciaDias = 7;
      }

      final diferencia =
          diferenciaDias * 1440 + minutosInicio - minutosActuales;

      if (menorDiferencia == null || diferencia < menorDiferencia) {
        menorDiferencia = diferencia;

        proximo = Map<String, dynamic>.from(horario);
      }
    }

    return proximo;
  }

  String _etiquetaHorario(dynamic horarios) {
    final horario = _obtenerProximoHorario(horarios);

    if (horario == null) return 'Sin horario';

    final dia = horario['dia']?.toString() ?? '';
    final inicio = horario['inicio']?.toString() ?? '';

    final hoy = DateTime.now().weekday;

    const dias = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];

    final indice = dias.indexWhere((d) => d.toLowerCase() == dia.toLowerCase());

    if (indice == hoy - 1) {
      return 'Hoy $inicio';
    }

    if (indice == (hoy % 7)) {
      return 'Mañana $inicio';
    }

    return '$dia $inicio';
  }

  // --------------------------------------------------
  // FILTRAR ASIGNATURAS
  // --------------------------------------------------

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _filtrarAsignaturas(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> asignaturas,
    List<String> programas,
  ) {
    final busqueda = _searchController.text.trim().toLowerCase();

    return asignaturas.where((asignatura) {
      final datos = asignatura.data();

      final nombre = datos['nombre']?.toString() ?? '';
      final programa = datos['programa']?.toString() ?? '';
      final periodo = datos['periodo']?.toString() ?? '';

      final coincideBusqueda =
          nombre.toLowerCase().contains(busqueda) ||
          programa.toLowerCase().contains(busqueda) ||
          periodo.toLowerCase().contains(busqueda);

      final coincideFiltro =
          _selectedFilter == 0 ||
          programa.toLowerCase() ==
              programas[_selectedFilter - 1].toLowerCase();

      return coincideBusqueda && coincideFiltro;
    }).toList();
  }

  // --------------------------------------------------
  // ABRIR ASIGNATURA
  // --------------------------------------------------

  void _abrirAsignatura(String id) {
    Navigator.pushNamed(context, 'docenteAsignatura', arguments: id);
  }

  // --------------------------------------------------
  // BUILD
  // --------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;

    final fondoTarjeta = theme.cardColor;
    final textoPrincipal = colors.onSurface;

    final textoSecundario = dark
        ? const Color(0xFFA9B0A8)
        : const Color(0xFF555B55);

    final fondoSuave = dark ? const Color(0xFF232B25) : const Color(0xFFF1F2EC);

    return Scaffold(
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        shadowColor: Colors.black26,
        toolbarHeight: 80,
        titleSpacing: 20,
        title: Row(
          children: [
            Text(
              'Asignaturas',
              style: TextStyle(
                color: textoPrincipal,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const Spacer(),
            const MyAvatar(),
          ],
        ),
      ),

      body: SafeArea(
        child: FutureBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
          future: _asignaturasFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return _estadoError();
            }

            final asignaturas = snapshot.data ?? [];

            // Obtener programas únicos.
            final programas =
                asignaturas
                    .map((a) => a.data()['programa']?.toString() ?? '')
                    .where((p) => p.isNotEmpty)
                    .toSet()
                    .toList()
                  ..sort();

            // Evitar que el filtro quede fuera de rango
            // si cambian los programas en Firestore.
            if (_selectedFilter > programas.length) {
              _selectedFilter = 0;
            }

            final filtradas = _filtrarAsignaturas(asignaturas, programas);

            // Resumen general.
            final totalEstudiantes = asignaturas.fold<int>(0, (
              total,
              asignatura,
            ) {
              final valor = asignatura.data()['totalEstudiantes'];

              return total + (valor is num ? valor.toInt() : 0);
            });

            // Mostrar el periodo de las asignaturas.
            final periodos =
                asignaturas
                    .map((a) => a.data()['periodo']?.toString() ?? '')
                    .where((p) => p.isNotEmpty)
                    .toSet()
                    .toList()
                  ..sort((a, b) => b.compareTo(a));

            final periodoActual = periodos.isNotEmpty
                ? periodos.first
                : 'Sin período';

            return RefreshIndicator(
              onRefresh: _actualizar,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                children: [
                  // ---------- Breadcrumb ----------
                  Row(
                    children: const [
                      Icon(
                        Icons.school_outlined,
                        size: 14,
                        color: Color(0xFF005A2B),
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Gestión Docente',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF005A2B),
                        ),
                      ),
                      SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right,
                        size: 14,
                        color: Color(0xFF555B55),
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Clases Activas',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF1C1C1C),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 6),

                  Text(
                    'Mis Clases Activas',
                    style: TextStyle(
                      fontFamily: 'serif',
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: dark
                          ? const Color(0xFF6FD98A)
                          : const Color(0xFF005A2B),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // ---------- Resumen ----------
                  Row(
                    children: [
                      Expanded(
                        child: _tarjetaResumen(
                          icono: Icons.menu_book_outlined,
                          titulo: 'MATERIAS',
                          valor: asignaturas.length.toString(),
                          descripcion: 'Registradas',
                          fondo: fondoTarjeta,
                          texto: textoPrincipal,
                          secundario: textoSecundario,
                          color: const Color(0xFF005A2B),
                        ),
                      ),

                      const SizedBox(width: 10),

                      Expanded(
                        child: _tarjetaResumen(
                          icono: Icons.groups_outlined,
                          titulo: 'TOTAL',
                          valor: totalEstudiantes.toString(),
                          descripcion: 'Estudiantes',
                          fondo: fondoTarjeta,
                          texto: textoPrincipal,
                          secundario: textoSecundario,
                          color: const Color(0xFF005A2B),
                        ),
                      ),

                      const SizedBox(width: 10),

                      Expanded(
                        child: _tarjetaResumen(
                          icono: Icons.event_available_outlined,
                          titulo: 'PERIODO',
                          valor: periodoActual,
                          descripcion: 'Registrado',
                          fondo: fondoTarjeta,
                          texto: textoPrincipal,
                          secundario: textoSecundario,
                          color: const Color(0xFFD50000),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // ---------- Buscador ----------
                  TextField(
                    controller: _searchController,
                    style: TextStyle(fontSize: 15, color: textoPrincipal),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: fondoTarjeta,
                      hintText: 'Buscar por materia o código...',
                      hintStyle: TextStyle(
                        fontSize: 15,
                        color: textoSecundario,
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      prefixIcon: Icon(Icons.search, color: textoSecundario),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                          color: dark
                              ? const Color(0xFF3B443D)
                              : const Color(0xFFE6E8E2),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                          color: Color(0xFF00843D),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ---------- Filtros dinámicos ----------
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _filtro(
                          texto: 'Todos (${asignaturas.length})',
                          seleccionado: _selectedFilter == 0,
                          onTap: () {
                            setState(() => _selectedFilter = 0);
                          },
                        ),

                        ...List.generate(programas.length, (i) {
                          return _filtro(
                            texto: programas[i],
                            seleccionado: _selectedFilter == i + 1,
                            onTap: () {
                              setState(() {
                                _selectedFilter = i + 1;
                              });
                            },
                          );
                        }),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // ---------- Resultados ----------
                  if (filtradas.isEmpty)
                    _estadoVacio(
                      texto: asignaturas.isEmpty
                          ? 'Todavía no tienes asignaturas registradas.'
                          : 'No se encontraron asignaturas con esos criterios.',
                      icono: Icons.menu_book_outlined,
                      fondo: fondoTarjeta,
                      textoColor: textoPrincipal,
                      secundario: textoSecundario,
                    )
                  else
                    ...filtradas.map((asignatura) {
                      final datos = asignatura.data();

                      final nombre =
                          datos['nombre']?.toString() ?? 'Sin nombre';

                      final programa =
                          datos['programa']?.toString() ?? 'Sin programa';

                      final periodo =
                          datos['periodo']?.toString() ?? 'Sin período';

                      final total = datos['totalEstudiantes'] is num
                          ? (datos['totalEstudiantes'] as num).toInt()
                          : 0;

                      final horarios = datos['horarios'];

                      final proximoHorario = _obtenerProximoHorario(horarios);

                      final etiqueta = _etiquetaHorario(horarios);

                      final horarioTexto = _formatearHorarios(horarios);

                      return _tarjetaAsignatura(
                        id: asignatura.id,
                        nombre: nombre,
                        programa: programa,
                        periodo: periodo,
                        estudiantes: total,
                        etiqueta: etiqueta,
                        horario: horarioTexto,
                        tieneHorario: proximoHorario != null,
                        fondo: fondoTarjeta,
                        texto: textoPrincipal,
                        secundario: textoSecundario,
                        fondoSuave: fondoSuave,
                        dark: dark,
                      );
                    }),

                  // ---------- Crear nueva asignatura ----------
                  const SizedBox(height: 6),

                  GestureDetector(
                    onTap: () {
                      Navigator.pushNamed(
                        context,
                        'crear_asignatura',
                      ).then((_) => _actualizar());
                    },
                    child: Container(
                      height: 54,
                      decoration: BoxDecoration(
                        color: const Color(0xFF005A2B),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 8,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_circle_outline,
                            size: 24,
                            color: Colors.white,
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Crear Nueva Asignatura',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  Text(
                    '¿Necesitas vincular un grupo adicional? Consulta con la Vicerrectoría Académica.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: textoSecundario,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  // --------------------------------------------------
  // TARJETA DE RESUMEN
  // --------------------------------------------------

  Widget _tarjetaResumen({
    required IconData icono,
    required String titulo,
    required String valor,
    required String descripcion,
    required Color fondo,
    required Color texto,
    required Color secundario,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icono, size: 16, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  titulo,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 0.4,
                    color: secundario,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 4),

          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valor,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: texto,
              ),
            ),
          ),

          const SizedBox(height: 2),

          Text(
            descripcion,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------
  // FILTRO
  // --------------------------------------------------

  Widget _filtro({
    required String texto,
    required bool seleccionado,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: seleccionado
                ? const Color(0xFF005A2B)
                : Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF303A33)
                : const Color(0xFFE9EBE5),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            texto,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: seleccionado
                  ? Colors.white
                  : Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------
  // TARJETA DE ASIGNATURA
  // --------------------------------------------------

  Widget _tarjetaAsignatura({
    required String id,
    required String nombre,
    required String programa,
    required String periodo,
    required int estudiantes,
    required String etiqueta,
    required String horario,
    required bool tieneHorario,
    required Color fondo,
    required Color texto,
    required Color secundario,
    required Color fondoSuave,
    required bool dark,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 5, color: const Color(0xFF005A2B)),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Etiquetas superiores.
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: dark
                            ? const Color(0xFF294331)
                            : const Color(0xFFD5F8D9),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'EN CURSO · $periodo',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 0.3,
                          color: dark
                              ? const Color(0xFF9BE5AE)
                              : const Color(0xFF1C1C1C),
                        ),
                      ),
                    ),

                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: tieneHorario
                            ? dark
                                  ? const Color(0xFF303A33)
                                  : const Color(0xFFF1F2EC)
                            : const Color(0xFFFFE9E9),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 13,
                            color: tieneHorario
                                ? secundario
                                : const Color(0xFFC4001D),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            etiqueta,
                            style: TextStyle(
                              fontSize: 12,
                              color: tieneHorario
                                  ? secundario
                                  : const Color(0xFFC4001D),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Nombre de la asignatura.
                Text(
                  nombre,
                  style: TextStyle(
                    fontFamily: 'serif',
                    fontSize: 26,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                    color: texto,
                  ),
                ),

                const SizedBox(height: 8),

                // Programa.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.apartment,
                      size: 18,
                      color: Color(0xFF005A2B),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        programa,
                        style: TextStyle(fontSize: 13, color: secundario),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // Estudiantes.
                _cajaInformacion(
                  icono: Icons.groups_outlined,
                  titulo: 'Estudiantes',
                  contenido: '$estudiantes matriculados',
                  fondo: fondoSuave,
                  texto: texto,
                  secundario: secundario,
                  color: const Color(0xFF3D7A52),
                ),

                const SizedBox(height: 8),

                // Horarios.
                _cajaInformacion(
                  icono: Icons.schedule,
                  titulo: 'Horario y Lugar',
                  contenido: horario,
                  fondo: fondoSuave,
                  texto: texto,
                  secundario: secundario,
                  color: const Color(0xFF005A2B),
                ),

                const SizedBox(height: 16),

                // Botones.
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            _abrirAsignatura(id);
                          },
                          icon: const Icon(
                            Icons.checklist,
                            size: 22,
                            color: Colors.white,
                          ),
                          label: const Text(
                            'Tomar Asistencia',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF005A2B),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: 8),

                    SizedBox(
                      width: 50,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: () {
                          _abrirAsignatura(id);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: dark
                              ? const Color(0xFF303A33)
                              : const Color(0xFFE9EBE5),
                          elevation: 0,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: Icon(
                          Icons.arrow_forward,
                          size: 22,
                          color: texto,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------
  // CAJAS DE INFORMACIÓN
  // --------------------------------------------------

  Widget _cajaInformacion({
    required IconData icono,
    required String titulo,
    required String contenido,
    required Color fondo,
    required Color texto,
    required Color secundario,
    required Color color,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 20, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: TextStyle(fontSize: 11, color: secundario)),
                Text(
                  contenido,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    fontWeight: FontWeight.w700,
                    color: texto,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------
  // ESTADO VACÍO
  // --------------------------------------------------

  Widget _estadoVacio({
    required String texto,
    required IconData icono,
    required Color fondo,
    required Color textoColor,
    required Color secundario,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 35, horizontal: 20),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Icon(icono, size: 45, color: secundario),
          const SizedBox(height: 12),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: textoColor),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------
  // ESTADO DE ERROR
  // --------------------------------------------------

  Widget _estadoError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 45, color: Colors.red),
            const SizedBox(height: 12),
            const Text(
              'No se pudieron cargar las asignaturas.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                setState(_cargarAsignaturas);
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
