import 'package:file_picker/file_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/asignatura_service.dart';
import '../services/lista_estudiantes_parser.dart';
import '../widgets/avatar.dart';

// ───────────────────────── Paleta claro/oscuro ─────────────────────────

class _Pal {
  final bool dark;
  const _Pal(this.dark);

  Color get card => dark ? const Color(0xFF1E2420) : Colors.white;
  Color get text => dark ? const Color(0xFFECEFEA) : const Color(0xFF1C1C1C);
  Color get muted => dark ? const Color(0xFFA9B0A8) : const Color(0xFF555B55);
  Color get border => dark ? const Color(0xFF39413B) : const Color(0xFFE6E8E2);
  Color get soft => dark ? const Color(0xFF262D28) : const Color(0xFFEBEEE8);
  Color get chip => dark ? const Color(0xFF2A312C) : const Color(0xFFF1F2EC);
  Color get green => dark ? const Color(0xFF6FD98A) : const Color(0xFF005A2B);
  Color get greenIcon =>
      dark ? const Color(0xFF8FD9A3) : const Color(0xFF3D7A52);
  Color get iconBox => dark ? const Color(0xFF2F3A32) : const Color(0xFFD5E5D8);
}

// ───────────────────────── Modelo de franja horaria ─────────────────────────

const _dias = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb'];
const _diasLargo = {
  'Lun': 'Lunes',
  'Mar': 'Martes',
  'Mié': 'Miércoles',
  'Jue': 'Jueves',
  'Vie': 'Viernes',
  'Sáb': 'Sábado',
};

class _Franja {
  String dia;
  TimeOfDay inicio;
  TimeOfDay fin;
  String lugar;
  _Franja(this.dia, this.inicio, this.fin, this.lugar);
}

String _fmt(TimeOfDay t) {
  final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
  final m = t.minute.toString().padLeft(2, '0');
  return '${h.toString().padLeft(2, '0')}:$m ${t.period == DayPeriod.am ? 'AM' : 'PM'}';
}

String _fmt24(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

int _min(TimeOfDay t) => t.hour * 60 + t.minute;

String _iniciales(String nombre) {
  final p = nombre.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  return p.take(2).map((w) => w[0].toUpperCase()).join();
}

// ───────────────────────── Pantalla ─────────────────────────

class CrearAsignaturaScreen extends StatefulWidget {
  const CrearAsignaturaScreen({super.key});

  @override
  State<CrearAsignaturaScreen> createState() => _CrearAsignaturaScreenState();
}

class _CrearAsignaturaScreenState extends State<CrearAsignaturaScreen> {
  final _service = AsignaturaService();

  final _nameController = TextEditingController();
  final _programController = TextEditingController();

  late final List<String> _periodos;
  String? _period;

  final List<_Franja> _franjas = [];

  // Estudiantes cargados desde el archivo
  List<EstudianteVinculo> _estudiantes = [];
  String? _archivoNombre;
  int _archivoBytes = 0;
  int _sinCorreo = 0;
  int _duplicados = 0;

  bool _leyendo = false;
  bool _creando = false;

  _Pal get _p => _Pal(Theme.of(context).brightness == Brightness.dark);
  static const _okGreen = Color(0xFF00843D);

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final sem = now.month <= 6 ? 1 : 2;
    final actual = '${now.year}-$sem';
    final siguiente = sem == 1 ? '${now.year}-2' : '${now.year + 1}-1';
    final anterior = sem == 1 ? '${now.year - 1}-2' : '${now.year}-1';
    _periodos = [actual, siguiente, anterior];
  }

  @override
  void dispose() {
    _nameController.dispose();
    _programController.dispose();
    super.dispose();
  }

  Set<String> get _diasSeleccionados => _franjas.map((f) => f.dia).toSet();

  void _msg(String texto, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(texto),
          backgroundColor: error ? const Color(0xFFC4001D) : _okGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ───────────────────────── Franjas ─────────────────────────

  Future<void> _editarFranja({_Franja? existente, String? diaInicial}) async {
    final r = await showModalBottomSheet<_Franja>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) =>
          _FranjaSheet(p: _p, inicial: existente, diaInicial: diaInicial),
    );
    if (r == null) return;

    setState(() {
      if (existente != null) {
        final i = _franjas.indexOf(existente);
        _franjas[i] = r;
      } else {
        _franjas.add(r);
      }
      _franjas.sort((a, b) {
        final c = _dias.indexOf(a.dia).compareTo(_dias.indexOf(b.dia));
        return c != 0 ? c : _min(a.inicio).compareTo(_min(b.inicio));
      });
    });
  }

  Future<void> _tapDia(String d) async {
    if (_diasSeleccionados.contains(d)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Quitar ${_diasLargo[d]}'),
          content: Text('Se eliminarán las franjas del ${_diasLargo[d]}.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Quitar'),
            ),
          ],
        ),
      );
      if (ok == true) setState(() => _franjas.removeWhere((f) => f.dia == d));
    } else {
      await _editarFranja(diaInicial: d);
    }
  }

  // ───────────────────────── Archivo de estudiantes ─────────────────────────

  Future<void> _examinar() async {
    try {
      final List<PlatformFile> archivos = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls', 'csv'],
      );

      if (archivos.isEmpty) return;

      final f = archivos.first;
      final bytes = await f.readAsBytes();

      if (!mounted) return;

      setState(() => _leyendo = true);

      try {
        final lectura = ListaEstudiantesParser.leer(f.name, bytes);

        final registrados = await _service.buscarRegistrados(
          lectura.validos.map((e) => e.correo).toList(),
        );

        final lista = lectura.validos
            .map(
              (e) => EstudianteVinculo(
                correo: e.correo,
                nombre: e.nombre,
                uid: registrados[e.correo]?['uid'] as String?,
              ),
            )
            .toList();

        if (!mounted) return;

        setState(() {
          _estudiantes = lista;
          _archivoNombre = f.name;
          _archivoBytes = bytes.length;
          _sinCorreo = lectura.sinCorreoValido;
          _duplicados = lectura.duplicados;
        });
      } on ListaEstudiantesException catch (e) {
        _msg(e.mensaje, error: true);
      } on FirebaseException catch (e) {
        _msg('Error de Firestore: ${e.code}', error: true);
      } catch (e) {
        _msg('No se pudo procesar el archivo: $e', error: true);
      } finally {
        if (mounted) setState(() => _leyendo = false);
      }
    } catch (e) {
      _msg('Error al seleccionar archivo: $e', error: true);
    }
  }

  void _quitarArchivo() {
    setState(() {
      _estudiantes = [];
      _archivoNombre = null;
      _archivoBytes = 0;
      _sinCorreo = 0;
      _duplicados = 0;
    });
  }

  void _verListaCompleta() {
    final p = _p;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Estudiantes (${_estudiantes.length})',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: Icon(Icons.close, color: p.muted),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: _estudiantes.length,
                itemBuilder: (_, i) => _tile(_estudiantes[i]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── Crear ─────────────────────────

  Future<void> _crear() async {
    final nombre = _nameController.text.trim();
    final programa = _programController.text.trim();

    // Validar nombre
    if (nombre.isEmpty) {
      _msg('Debes ingresar el nombre de la asignatura', error: true);
      return;
    }

    // Validar programa académico
    if (programa.isEmpty) {
      _msg('Debes ingresar el programa académico', error: true);
      return;
    }

    // Validar periodo
    if (_period == null) {
      _msg('Debes seleccionar un periodo académico', error: true);
      return;
    }

    // Validar horario
    if (_franjas.isEmpty) {
      _msg('Debes agregar al menos una franja horaria', error: true);
      return;
    }

    // Validar archivo de estudiantes
    if (_archivoNombre == null || _estudiantes.isEmpty) {
      _msg('Debes cargar un archivo con estudiantes válidos', error: true);
      return;
    }

    if (_leyendo) {
      _msg('Espera a que termine la lectura del archivo', error: true);
      return;
    }

    setState(() => _creando = true);

    try {
      await _service.crear(
        nombre: nombre,
        programa: programa,
        periodo: _period!,
        horarios: _franjas
            .map(
              (f) => {
                'dia': _diasLargo[f.dia],
                'inicio': _fmt24(f.inicio),
                'fin': _fmt24(f.fin),
                'lugar': f.lugar,
              },
            )
            .toList(),
        estudiantes: _estudiantes,
      );

      final vinc = _estudiantes.where((e) => e.vinculado).length;
      final nuevos = _estudiantes.length - vinc;

      _msg('Asignatura creada · $vinc vinculados, $nuevos pre-registrados');

      if (mounted) Navigator.of(context).maybePop(true);
    } on FirebaseException catch (e) {
      _msg(
        e.code == 'permission-denied'
            ? 'Sin permiso para crear la asignatura (revisa las reglas de Firestore)'
            : 'No se pudo crear: ${e.code}',
        error: true,
      );
    } catch (_) {
      _msg('No se pudo crear la asignatura', error: true);
    } finally {
      if (mounted) setState(() => _creando = false);
    }
  }

  // ───────────────────────── Helpers de UI ─────────────────────────

  Widget _card(Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _p.card,
      borderRadius: BorderRadius.circular(10),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: child,
  );

  Widget _seccion({
    required IconData icono,
    required String titulo,
    required String subtitulo,
    required List<Widget> children,
  }) {
    final p = _p;
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFF005A2B),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icono, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'serif',
                        fontSize: 21,
                        fontWeight: FontWeight.w600,
                        color: p.text,
                      ),
                    ),
                    Text(
                      subtitulo,
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ...children,
        ],
      ),
    );
  }

  Widget _label(String t, {bool requerido = false}) => Text.rich(
    TextSpan(
      text: '$t ',
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: _p.text,
      ),
      children: [
        if (requerido)
          const TextSpan(
            text: '*',
            style: TextStyle(color: Color(0xFFD50000)),
          ),
      ],
    ),
  );

  InputDecoration _deco({String? hint, required IconData icon, double v = 16}) {
    final p = _p;
    return InputDecoration(
      filled: true,
      fillColor: p.card,
      hintText: hint,
      hintStyle: TextStyle(fontSize: 15, color: p.muted),
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: v),
      prefixIcon: Icon(icon, color: p.muted),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _okGreen, width: 1.5),
      ),
    );
  }

  Widget _franjaCard(_Franja f, int i) {
    final p = _p;
    final alt = i.isOdd;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.soft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: alt ? const Color(0xFF3D7A52) : p.iconBox,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              alt ? Icons.science_outlined : Icons.meeting_room_outlined,
              size: 22,
              color: alt ? Colors.white : p.greenIcon,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_diasLargo[f.dia]}: ${_fmt(f.inicio)} – ${_fmt(f.fin)}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: p.text,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.location_on_outlined, size: 14, color: p.muted),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        f.lugar,
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: () => _editarFranja(existente: f),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(Icons.edit_outlined, size: 20, color: p.muted),
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _franjas.remove(f)),
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Icon(
                Icons.delete_outline,
                size: 20,
                color: Color(0xFFC4001D),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(EstudianteVinculo e) {
    final p = _p;
    final v = e.vinculado;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: v ? const Color(0xFF8DF0A0) : const Color(0xFFFFE9B8),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _iniciales(e.nombre),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: v ? const Color(0xFF005A2B) : const Color(0xFF8A5A00),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.text,
                  ),
                ),
                Text(
                  e.correo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            children: [
              Icon(
                v ? Icons.how_to_reg_outlined : Icons.person_add_alt_outlined,
                size: 20,
                color: v ? p.greenIcon : const Color(0xFFD08A00),
              ),
              Text(
                v ? 'Vinculado' : 'Pre-registro',
                style: TextStyle(
                  fontSize: 10,
                  color: v ? p.greenIcon : const Color(0xFFD08A00),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _botonVerde({
    required String texto,
    required IconData icono,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        decoration: BoxDecoration(
          color: const Color(0xFF005A2B),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 18, color: Colors.white),
            const SizedBox(width: 8),
            Text(
              texto,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── Build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final vinculados = _estudiantes.where((e) => e.vinculado).length;
    final pendientes = _estudiantes.length - vinculados;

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
              'Crear Asignatura',
              style: TextStyle(
                color: p.text,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const Spacer(),
            MyAvatar(),
          ],
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            // ---------- Breadcrumb ----------
            Row(
              children: [
                Icon(Icons.school_outlined, size: 14, color: p.muted),
                const SizedBox(width: 4),
                Text(
                  'Gestión Académica',
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right, size: 14, color: p.muted),
                const SizedBox(width: 4),
                Text(
                  'Nueva Materia',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Crear Asignatura',
              style: TextStyle(
                fontFamily: 'serif',
                fontSize: 30,
                fontWeight: FontWeight.w700,
                color: p.green,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Registra los datos académicos, horario y matrícula estudiantes.',
              style: TextStyle(fontSize: 15, height: 1.4, color: p.muted),
            ),
            const SizedBox(height: 18),

            // ================= 1. DATOS GENERALES =================
            _seccion(
              icono: Icons.menu_book,
              titulo: '1. Datos Generales',
              subtitulo: 'Identificación curricular del curso',
              children: [
                _label('Nombre de la Asignatura / Curso', requerido: true),
                const SizedBox(height: 8),
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(fontSize: 15, color: p.text),
                  decoration: _deco(
                    hint: 'Ej. Biología y Ecosistemas Amazónicos',
                    icon: Icons.auto_stories_outlined,
                  ),
                ),
                const SizedBox(height: 16),
                _label('Programa Académico / Código', requerido: true),
                const SizedBox(height: 8),
                TextField(
                  controller: _programController,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(fontSize: 15, color: p.text),
                  decoration: _deco(
                    hint: 'Ej. Ingeniería de Sistemas (SIS-301)',
                    icon: Icons.account_balance_outlined,
                  ),
                ),
                const SizedBox(height: 16),
                _label('Periodo Académico', requerido: true),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: _period,
                  hint: const Text('Selecciona un periodo académico'),
                  dropdownColor: p.card,
                  icon: Icon(Icons.keyboard_arrow_down, color: p.muted),
                  style: TextStyle(fontSize: 15, color: p.text),
                  decoration: _deco(icon: Icons.calendar_month_outlined, v: 14),
                  items: [
                    for (var i = 0; i < _periodos.length; i++)
                      DropdownMenuItem(
                        value: _periodos[i],
                        child: Text(
                          i == 0
                              ? '${_periodos[i]} (Semestre Vigente)'
                              : _periodos[i],
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    setState(() => _period = v);
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),

            // ================= 2. HORARIO =================
            _seccion(
              icono: Icons.schedule,
              titulo: '2. Asignación de Horario',
              subtitulo: 'Franjas y ubicación de cátedra',
              children: [
                _label('Días de Cátedra'),
                const SizedBox(height: 8),
                Row(
                  children: _dias.map((day) {
                    final sel = _diasSeleccionados.contains(day);
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: GestureDetector(
                          onTap: () => _tapDia(day),
                          child: Container(
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: sel ? const Color(0xFF005A2B) : p.chip,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              day,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: sel ? Colors.white : p.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                if (_franjas.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Toca un día o "Añadir franja horaria" para definir el horario.',
                      style: TextStyle(fontSize: 13, color: p.muted),
                    ),
                  ),
                for (var i = 0; i < _franjas.length; i++)
                  _franjaCard(_franjas[i], i),
                GestureDetector(
                  onTap: () => _editarFranja(),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: p.soft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_circle_outline,
                          size: 20,
                          color: p.green,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _franjas.isEmpty
                              ? 'Añadir franja horaria'
                              : 'Añadir otra franja horaria',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: p.green,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // ================= 3. MATRÍCULA =================
            _seccion(
              icono: Icons.group_add_outlined,
              titulo: '3. Matrícula y Estudiantes',
              subtitulo: 'Sincronización masiva vía Excel institucional',
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: p.soft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: p.iconBox,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: _leyendo
                            ? Padding(
                                padding: const EdgeInsets.all(20),
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  color: p.greenIcon,
                                ),
                              )
                            : Icon(
                                Icons.table_chart_outlined,
                                size: 34,
                                color: p.greenIcon,
                              ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Cargar listado de estudiantes (.xlsx, .csv, .xls)',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'El sistema leerá la columna del correo institucional (@udla.edu.co). Los estudiantes con cuenta se vincularán automáticamente; los demás quedarán pre-registrados (nombre, correo y rol) y se vincularán cuando inicien sesión.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: p.muted,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _botonVerde(
                        texto: _archivoNombre == null
                            ? 'Examinar archivo'
                            : 'Cambiar archivo',
                        icono: Icons.upload,
                        onTap: _leyendo ? null : _examinar,
                      ),
                    ],
                  ),
                ),

                if (_estudiantes.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.soft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0xFF005A2B),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                (_archivoNombre ?? '')
                                    .split('.')
                                    .last
                                    .toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _archivoNombre ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: p.text,
                                    ),
                                  ),
                                  Text(
                                    '${(_archivoBytes / 1024).ceil()} KB • ${_estudiantes.length} estudiantes',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: _quitarArchivo,
                              icon: Icon(Icons.close, color: p.muted),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _badge(
                              '$vinculados vinculados',
                              Icons.how_to_reg_outlined,
                              p.greenIcon,
                            ),
                            _badge(
                              '$pendientes pre-registro',
                              Icons.person_add_alt_outlined,
                              const Color(0xFFD08A00),
                            ),
                          ],
                        ),
                        if (_sinCorreo > 0 || _duplicados > 0) ...[
                          const SizedBox(height: 8),
                          Text(
                            [
                              if (_sinCorreo > 0)
                                '$_sinCorreo fila(s) sin correo @udla.edu.co válido',
                              if (_duplicados > 0)
                                '$_duplicados correo(s) repetido(s)',
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFD08A00),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Text(
                          'Muestra de estudiantes reconocidos:',
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                        const SizedBox(height: 8),
                        ..._estudiantes.take(3).map(_tile),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                _estudiantes.length > 3
                                    ? '+ ${_estudiantes.length - 3} estudiantes adicionales listos'
                                    : '',
                                style: TextStyle(fontSize: 12, color: p.muted),
                              ),
                            ),
                            GestureDetector(
                              onTap: _verListaCompleta,
                              child: Text(
                                'Ver lista\ncompleta',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: p.green,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),

            // ---------- Nota informativa ----------
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.dark
                    ? const Color(0xFF232B25)
                    : const Color(0xFFE6EBE3),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.cloud_sync_outlined, size: 24, color: p.greenIcon),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Al confirmar, se guardará la asignatura con su horario y se matricularán los estudiantes. Quienes aún no tengan cuenta quedarán vinculados automáticamente cuando se registren con su correo institucional.',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: p.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ---------- Botón principal ----------
            GestureDetector(
              onTap: _creando ? null : _crear,
              child: Container(
                height: 54,
                decoration: BoxDecoration(
                  color: _okGreen,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_creando)
                      const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    else
                      const Icon(
                        Icons.save_outlined,
                        size: 22,
                        color: Colors.white,
                      ),
                    const SizedBox(width: 8),
                    const Text(
                      'Crear y Vincular Asignatura',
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
          ],
        ),
      ),
    );
  }

  Widget _badge(String texto, IconData icono, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icono, size: 14, color: color),
        const SizedBox(width: 6),
        Text(
          texto,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    ),
  );
}

// ───────────────────────── Hoja para crear/editar franja ─────────────────────────

class _FranjaSheet extends StatefulWidget {
  final _Pal p;
  final _Franja? inicial;
  final String? diaInicial;
  const _FranjaSheet({required this.p, this.inicial, this.diaInicial});

  @override
  State<_FranjaSheet> createState() => _FranjaSheetState();
}

class _FranjaSheetState extends State<_FranjaSheet> {
  late String _dia;
  late TimeOfDay _inicio;
  late TimeOfDay _fin;
  late final TextEditingController _lugar;
  String? _error;

  @override
  void initState() {
    super.initState();
    final f = widget.inicial;
    _dia = f?.dia ?? widget.diaInicial ?? 'Lun';
    _inicio = f?.inicio ?? const TimeOfDay(hour: 8, minute: 0);
    _fin = f?.fin ?? const TimeOfDay(hour: 10, minute: 0);
    _lugar = TextEditingController(text: f?.lugar ?? '');
  }

  @override
  void dispose() {
    _lugar.dispose();
    super.dispose();
  }

  Future<void> _pick(bool esInicio) async {
    final t = await showTimePicker(
      context: context,
      initialTime: esInicio ? _inicio : _fin,
    );
    if (t != null) setState(() => esInicio ? _inicio = t : _fin = t);
  }

  void _guardar() {
    if (_min(_fin) <= _min(_inicio)) {
      setState(
        () => _error = 'La hora de fin debe ser posterior a la de inicio',
      );
      return;
    }
    if (_lugar.text.trim().isEmpty) {
      setState(() => _error = 'Indica el aula o lugar');
      return;
    }
    Navigator.pop(context, _Franja(_dia, _inicio, _fin, _lugar.text.trim()));
  }

  Widget _timeBtn(String etiqueta, TimeOfDay t, bool inicio) {
    final p = widget.p;
    return Expanded(
      child: GestureDetector(
        onTap: () => _pick(inicio),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: p.chip,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(etiqueta, style: TextStyle(fontSize: 12, color: p.muted)),
              const SizedBox(height: 2),
              Text(
                _fmt(t),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: p.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.inicial == null ? 'Nueva franja horaria' : 'Editar franja',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: p.text,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _dias.map((d) {
              final sel = d == _dia;
              return GestureDetector(
                onTap: () => setState(() => _dia = d),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: sel ? const Color(0xFF005A2B) : p.chip,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    d,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: sel ? Colors.white : p.muted,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _timeBtn('Inicio', _inicio, true),
              const SizedBox(width: 10),
              _timeBtn('Fin', _fin, false),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _lugar,
            style: TextStyle(fontSize: 15, color: p.text),
            decoration: InputDecoration(
              hintText: 'Aula / lugar (Ej. Aula 204 • Campus Porvenir)',
              hintStyle: TextStyle(fontSize: 14, color: p.muted),
              prefixIcon: Icon(Icons.location_on_outlined, color: p.muted),
              filled: true,
              fillColor: p.card,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: p.border),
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
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(fontSize: 13, color: Color(0xFFC4001D)),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _guardar,
              child: const Text(
                'Guardar franja',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
