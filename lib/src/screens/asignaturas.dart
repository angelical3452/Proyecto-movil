import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:file_saver/file_saver.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/asignatura_service.dart';
import '../services/lista_estudiantes_parser.dart';
import '../widgets/avatar.dart';

// ───────────────────────── Paleta claro/oscuro ─────────────────────────

class _Pal {
  final bool dark;
  const _Pal(this.dark);

  Color get card => dark ? const Color(0xFF1E2420) : Colors.white;
  Color get text => dark ? const Color(0xFFECEFEA) : Colors.black87;
  Color get muted => dark ? const Color(0xFFA9B0A8) : Colors.grey.shade600;
  Color get soft => dark ? const Color(0xFF262D28) : const Color(0xFFF6F8F6);
  Color get border => dark ? const Color(0xFF39413B) : const Color(0xFFE0E4E0);
  Color get green => dark ? const Color(0xFF6FD98A) : const Color(0xFF14532D);
  Color get greenBg => dark ? const Color(0xFF294331) : const Color(0xFFDCFCE7);
  Color get redBg => dark ? const Color(0xFF4A2626) : const Color(0xFFFEE2E2);
  Color get amber => const Color(0xFFD08A00);
  Color get amberBg => dark ? const Color(0xFF45381A) : const Color(0xFFFFF1CC);
}

const _diasSemana = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

int? _toMin(dynamic hhmm) {
  final p = hhmm?.toString().split(':');
  if (p == null || p.length != 2) return null;
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null) return null;
  return h * 60 + m;
}

String _h12(dynamic hhmm) {
  final min = _toMin(hhmm);
  if (min == null) return hhmm?.toString() ?? '';
  final h = min ~/ 60;
  final m = (min % 60).toString().padLeft(2, '0');
  final hh = h % 12 == 0 ? 12 : h % 12;
  return '${hh.toString().padLeft(2, '0')}:$m ${h < 12 ? 'AM' : 'PM'}';
}

String _dms(double v, String pos, String neg) {
  final hemi = v >= 0 ? pos : neg;
  v = v.abs();
  final d = v.floor();
  final m = ((v - d) * 60).floor();
  final s = ((v - d) * 60 - m) * 60;
  return '$d°$m\'${s.toStringAsFixed(1)}"$hemi';
}

String _iniciales(String nombre) {
  final p = nombre.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  return p.take(2).map((w) => w[0].toUpperCase()).join();
}

// ───────────────────────── Pantalla ─────────────────────────

class DocenteAsignaturaScreen extends StatefulWidget {
  const DocenteAsignaturaScreen({super.key});

  @override
  State<DocenteAsignaturaScreen> createState() =>
      _DocenteAsignaturaScreenState();
}

class _DocenteAsignaturaScreenState extends State<DocenteAsignaturaScreen> {
  final _service = AsignaturaService();
  final _searchCtrl = TextEditingController();

  String? _id;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _asigStream;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _estStream;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _sesionStream;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _asistStream;

  // Caché de la sesión activa (lo usa el temporizador del QR)
  String? _sesionId;
  DateTime? _expira;
  bool _rotando = false;

  Timer? _timer;
  bool _verTodos = false;
  bool _ocupado = false;
  bool _ubicando = false;

  _Pal get _p => _Pal(Theme.of(context).brightness == Brightness.dark);

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_id != null) return;
    final arg = ModalRoute.of(context)?.settings.arguments;
    if (arg is String && arg.isNotEmpty) {
      _id = arg;
      _asigStream = _service.asignaturaStream(arg);
      _estStream = _service.estudiantesStream(arg);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Cada segundo: refresca la cuenta regresiva y rota el token si venció.
  void _tick() {
    if (!mounted) return;
    final sid = _sesionId;
    final id = _id;
    if (sid == null || id == null) return;

    final exp = _expira;
    if (exp != null && DateTime.now().isAfter(exp) && !_rotando) {
      _rotando = true;
      _service
          .rotarToken(id, sid)
          .catchError((_) {})
          .whenComplete(() => _rotando = false);
    }
    setState(() {});
  }

  void _syncSesion(String? sid) {
    if (sid == _sesionId) return;
    _sesionId = sid;
    _expira = null;
    if (sid == null) {
      _sesionStream = null;
      _asistStream = null;
    } else {
      _sesionStream = _service.sesionStream(_id!, sid);
      _asistStream = _service.asistenciasStream(_id!, sid);
    }
  }

  // ───────────────────────── Utilidades ─────────────────────────

  void _msg(String texto, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(texto),
          backgroundColor: error
              ? const Color(0xFFC4001D)
              : const Color(0xFF14532D),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// Ejecuta una acción con manejo de errores y bloqueo de botones.
  Future<bool> _run(Future<void> Function() accion, {String? ok}) async {
    if (_ocupado) return false;
    setState(() => _ocupado = true);
    try {
      await accion();
      if (ok != null) _msg(ok);
      return true;
    } on AsignaturaException catch (e) {
      _msg(e.mensaje, error: true);
    } on FirebaseException catch (e) {
      _msg(
        e.code == 'permission-denied'
            ? 'Sin permiso (revisa las reglas de Firestore)'
            : 'Error: ${e.code}',
        error: true,
      );
    } catch (_) {
      _msg('Ocurrió un error. Intenta de nuevo', error: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
    return false;
  }

  Future<bool> _confirmar(
    String titulo,
    String texto, {
    String ok = 'Confirmar',
    bool peligro = false,
  }) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              ok,
              style: TextStyle(color: peligro ? const Color(0xFFC4001D) : null),
            ),
          ),
        ],
      ),
    );
    return r == true;
  }

  Map? _horarioActual(dynamic horarios) {
    if (horarios is! List) return null;
    final now = DateTime.now();
    final dia = _diasSemana[now.weekday - 1].toLowerCase();
    final min = now.hour * 60 + now.minute;
    for (final h in horarios) {
      if (h is! Map) continue;
      if (h['dia']?.toString().toLowerCase() != dia) continue;
      final i = _toMin(h['inicio']);
      final f = _toMin(h['fin']);
      if (i != null && f != null && min >= i && min <= f) return h;
    }
    return null;
  }

  // ───────────────────────── Acciones ─────────────────────────

  Future<void> _iniciarClase(Map<String, dynamic> d) async {
    final geo = (d['geocerca'] as Map?) ?? {};
    final validar = geo['validarGps'] != false;
    final lat = (geo['lat'] as num?)?.toDouble();
    final lng = (geo['lng'] as num?)?.toDouble();
    final radio = (geo['radio'] as num?)?.toInt() ?? 50;

    if (validar && (lat == null || lng == null)) {
      _msg(
        'Fija la ubicación del aula antes de iniciar, o desactiva "Validar GPS obligatorio".',
        error: true,
      );
      return;
    }

    if (_horarioActual(d['horarios']) == null) {
      final ok = await _confirmar(
        'Fuera de horario',
        'Ahora no coincide con ningún horario registrado. ¿Iniciar la clase de todos modos?',
        ok: 'Iniciar',
      );
      if (!ok) return;
    }

    await _run(
      () => _service.iniciarSesion(
        _id!,
        lat: lat,
        lng: lng,
        radio: radio,
        validarGps: validar,
      ),
      ok: 'Clase iniciada. El QR se renueva cada ${AsignaturaService.qrSegundos} s.',
    );
  }

  Future<void> _terminarClase() async {
    final sid = _sesionId;
    if (sid == null) return;
    final ok = await _confirmar(
      'Finalizar clase',
      'Se cerrará el registro de asistencia y el QR dejará de funcionar.',
      ok: 'Finalizar',
    );
    if (ok) {
      await _run(
        () => _service.terminarSesion(_id!, sid),
        ok: 'Clase finalizada',
      );
    }
  }

  Future<void> _cambiarEstado(Map<String, dynamic> d) async {
    final finalizada = d['estado'] == 'finalizada';
    final ok = await _confirmar(
      finalizada ? 'Reabrir curso' : 'Finalizar curso',
      finalizada ? 'El curso volverá a estar activo.' : 'El curso se marcará como finalizado y se cerrará la clase en curso, si la hay.',
      ok: finalizada ? 'Reabrir' : 'Finalizar',
    );
    if (!ok) return;
    await _run(
      () => _service.cambiarEstado(
        _id!,
        finalizada: !finalizada,
        sesionActivaId: d['sesionActivaId'] as String?,
      ),
      ok: finalizada ? 'Curso reabierto' : 'Curso finalizado',
    );
  }

  Future<void> _eliminar(Map<String, dynamic> d) async {
    final ok = await _confirmar(
      'Eliminar asignatura',
      'Se borrará "${d['nombre']}" junto con sus estudiantes matriculados y todo el historial de asistencia. Esta acción no se puede deshacer.',
      ok: 'Eliminar',
      peligro: true,
    );
    if (!ok) return;
    final hecho = await _run(() => _service.eliminar(_id!));
    if (hecho && mounted) {
      _msg('Asignatura eliminada');
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _modificar(Map<String, dynamic> d) async {
    final nombre = TextEditingController(text: d['nombre']?.toString() ?? '');
    final programa = TextEditingController(
      text: d['programa']?.toString() ?? '',
    );
    final periodo = TextEditingController(text: d['periodo']?.toString() ?? '');
    String? error;

    final guardar = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Modificar asignatura'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nombre,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                ),
                TextField(
                  controller: programa,
                  decoration: const InputDecoration(
                    labelText: 'Programa / código',
                  ),
                ),
                TextField(
                  controller: periodo,
                  decoration: const InputDecoration(
                    labelText: 'Periodo (Ej. 2026-2)',
                  ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error!,
                      style: const TextStyle(color: Color(0xFFC4001D)),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () {
                if (nombre.text.trim().isEmpty ||
                    programa.text.trim().isEmpty) {
                  setD(() => error = 'Nombre y programa son obligatorios');
                  return;
                }
                if (!RegExp(r'^\d{4}-[12]$').hasMatch(periodo.text.trim())) {
                  setD(() => error = 'El periodo debe verse como 2026-2');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    final n = nombre.text.trim();
    final pr = programa.text.trim();
    final pe = periodo.text.trim();
    nombre.dispose();
    programa.dispose();
    periodo.dispose();

    if (guardar == true) {
      await _run(
        () => _service.actualizarDatos(
          _id!,
          nombre: n,
          programa: pr,
          periodo: pe,
        ),
        ok: 'Asignatura actualizada',
      );
    }
  }

  // ── Geocerca ──

  Future<Position?> _ubicacion() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      _msg('Activa el GPS del dispositivo', error: true);
      return null;
    }
    var permiso = await Geolocator.checkPermission();
    if (permiso == LocationPermission.denied) {
      permiso = await Geolocator.requestPermission();
    }
    if (permiso == LocationPermission.denied ||
        permiso == LocationPermission.deniedForever) {
      _msg('Permiso de ubicación denegado', error: true);
      return null;
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  Future<void> _fijarUbicacion() async {
    setState(() => _ubicando = true);
    try {
      final pos = await _ubicacion();
      if (pos == null) return;
      await _service.actualizarGeocerca(_id!, {
        'lat': pos.latitude,
        'lng': pos.longitude,
        'precision': pos.accuracy,
      }, sesionId: _sesionId);
      _msg('Ubicación del aula guardada');
    } on FirebaseException catch (e) {
      _msg('No se pudo guardar: ${e.code}', error: true);
    } catch (_) {
      _msg('No se pudo obtener la ubicación', error: true);
    } finally {
      if (mounted) setState(() => _ubicando = false);
    }
  }

  Future<void> _setGeo(Map<String, dynamic> campos) => _run(
    () => _service.actualizarGeocerca(_id!, campos, sesionId: _sesionId),
  );

  // ── Estudiantes ──

  Future<void> _agregarEstudiante() async {
    final correo = TextEditingController();
    final nombre = TextEditingController();
    String? error;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Agregar estudiante'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: correo,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Correo institucional',
                  hintText: 'usuario${ListaEstudiantesParser.dominio}',
                ),
              ),
              TextField(
                controller: nombre,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre completo (opcional si ya tiene cuenta)',
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Color(0xFFC4001D)),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () {
                final c = correo.text.trim().toLowerCase();
                if (!c.endsWith(ListaEstudiantesParser.dominio) ||
                    c.length <= ListaEstudiantesParser.dominio.length) {
                  setD(
                    () => error =
                        'Usa un correo ${ListaEstudiantesParser.dominio}',
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Agregar'),
            ),
          ],
        ),
      ),
    );

    final c = correo.text.trim().toLowerCase();
    var n = nombre.text.trim();
    correo.dispose();
    nombre.dispose();

    if (ok == true) {
      if (n.isEmpty) n = c.split('@').first;
      await _run(
        () => _service.agregarEstudiante(_id!, correo: c, nombre: n),
        ok: 'Estudiante matriculado',
      );
    }
  }

  Future<void> _quitarEstudiante(Map<String, dynamic> e) async {
    final ok = await _confirmar(
      'Quitar estudiante',
      '¿Quitar a ${e['nombre']} de esta asignatura?',
      ok: 'Quitar',
      peligro: true,
    );
    if (!ok) return;
    await _run(
      () => _service.quitarEstudiante(
        _id!,
        correo: e['correo'] as String,
        vinculado: e['vinculado'] == true,
      ),
      ok: 'Estudiante retirado',
    );
  }

  Future<void> _exportarPdf(
    Map<String, dynamic> d,
    List<Map<String, dynamic>> est,
  ) async {
    if (est.isEmpty) {
      _msg('No hay estudiantes para exportar', error: true);
      return;
    }

    await _run(() async {
      final doc = pw.Document();

      doc.addPage(
        pw.MultiPage(
          build: (_) => [
            pw.Text(
              d['nombre']?.toString() ?? '',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            pw.Text('${d['programa'] ?? ''} • Periodo ${d['periodo'] ?? ''}'),
            pw.SizedBox(height: 14),
            pw.TableHelper.fromTextArray(
              headers: ['#', 'Nombre', 'Correo institucional', 'Cuenta'],
              data: [
                for (var i = 0; i < est.length; i++)
                  [
                    '${i + 1}',
                    est[i]['nombre']?.toString() ?? '',
                    est[i]['correo']?.toString() ?? '',
                    est[i]['vinculado'] == true ? 'Vinculado' : 'Pre-registro',
                  ],
              ],
            ),
          ],
        ),
      );

      final bytes = await doc.save();

      final nombreArchivo =
          'lista_${(d['nombre'] ?? 'asignatura').toString().replaceAll(' ', '_')}';

      await FileSaver.instance.saveFile(
        name: nombreArchivo,
        bytes: bytes,
        fileExtension: 'pdf',
        mimeType: MimeType.pdf,
      );
    }, ok: 'PDF generado correctamente');
  }

  // ───────────────────────── Build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final p = _p;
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
                color: p.text,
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
        child: _id == null
            ? _centro('No se indicó qué asignatura abrir', Icons.error_outline)
            : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _asigStream,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return _centro(
                      'No se pudo cargar la asignatura',
                      Icons.error_outline,
                    );
                  }
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (!snap.data!.exists) {
                    return _centro(
                      'Esta asignatura ya no existe',
                      Icons.menu_book_outlined,
                    );
                  }

                  final data = snap.data!.data()!;
                  _syncSesion(data['sesionActivaId'] as String?);

                  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _estStream,
                    builder: (context, es) {
                      final est =
                          (es.data?.docs ?? []).map((d) => d.data()).toList()
                            ..sort(
                              (a, b) => (a['nombre'] ?? '')
                                  .toString()
                                  .toLowerCase()
                                  .compareTo(
                                    (b['nombre'] ?? '')
                                        .toString()
                                        .toLowerCase(),
                                  ),
                            );

                      return StreamBuilder<
                        DocumentSnapshot<Map<String, dynamic>>
                      >(
                        stream: _sesionStream,
                        builder: (context, ss) {
                          final sesion = ss.data?.data();
                          _expira = (sesion?['qrExpira'] as Timestamp?)
                              ?.toDate();

                          return StreamBuilder<
                            QuerySnapshot<Map<String, dynamic>>
                          >(
                            stream: _asistStream,
                            builder: (context, asist) {
                              final presentes = <String, dynamic>{
                                for (final d in asist.data?.docs ?? [])
                                  d.id: d.data()['hora'],
                              };
                              return _contenido(data, est, sesion, presentes);
                            },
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

  Widget _centro(String texto, IconData icono) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 45, color: _p.muted),
          const SizedBox(height: 12),
          Text(texto, textAlign: TextAlign.center),
        ],
      ),
    ),
  );

  Widget _contenido(
    Map<String, dynamic> d,
    List<Map<String, dynamic>> est,
    Map<String, dynamic>? sesion,
    Map<String, dynamic> presentes,
  ) {
    final sesionActiva = sesion != null && sesion['activa'] == true;
    final p = _p;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Breadcrumb
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Icon(Icons.school_outlined, size: 16, color: p.green),
                  const SizedBox(width: 6),
                  Text(
                    'Gestión Docente',
                    style: TextStyle(
                      color: p.green,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: p.greenBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                d['periodo']?.toString() ?? '—',
                style: TextStyle(
                  color: p.green,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _tarjetaInfo(d, sesionActiva),
        const SizedBox(height: 16),
        _tarjetaAsistencia(d, sesion, sesionActiva),
        const SizedBox(height: 20),
        _seccionEstudiantes(d, est, presentes, sesionActiva),
        const SizedBox(height: 20),
      ],
    );
  }

  // ───────────────────────── Tarjeta 1: información ─────────────────────────

  Widget _tarjetaInfo(Map<String, dynamic> d, bool sesionActiva) {
    final p = _p;
    final finalizada = d['estado'] == 'finalizada';
    final horarios = d['horarios'] is List
        ? (d['horarios'] as List).whereType<Map>().toList()
        : <Map>[];
    final actual = _horarioActual(d['horarios']);
    final aula =
        (actual ?? (horarios.isNotEmpty ? horarios.first : null))?['lugar']
            ?.toString() ??
        '';

    late String badgeTxt;
    late Color badgeBg;
    late Color badgeFg;
    if (finalizada) {
      badgeTxt = 'Curso finalizado';
      badgeBg = p.soft;
      badgeFg = p.muted;
    } else if (sesionActiva) {
      badgeTxt = '● Clase en curso';
      badgeBg = p.greenBg;
      badgeFg = p.green;
    } else if (actual != null) {
      badgeTxt = '● En Horario Válido';
      badgeBg = p.greenBg;
      badgeFg = p.green;
    } else {
      badgeTxt = 'Fuera de horario';
      badgeBg = p.amberBg;
      badgeFg = p.amber;
    }

    Widget boton(String texto, IconData icono, Color color, VoidCallback f) =>
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 10),
              side: BorderSide(color: p.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: _ocupado ? null : f,
            icon: Icon(icono, size: 15, color: color),
            label: Text(
              texto,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border(top: BorderSide(color: p.green, width: 4)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badgeTxt,
                  style: TextStyle(
                    color: badgeFg,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  aula,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            d['nombre']?.toString() ?? 'Sin nombre',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              height: 1.2,
              color: p.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            d['programa']?.toString() ?? '',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.soft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: horarios.isEmpty
                ? Text(
                    'Sin horarios registrados',
                    style: TextStyle(color: p.muted, fontSize: 12),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < horarios.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 15,
                              color: p.green,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  text: '${horarios[i]['dia'] ?? ''}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: p.text,
                                  ),
                                  children: [
                                    TextSpan(
                                      text:
                                          ' • ${_h12(horarios[i]['inicio'])} - ${_h12(horarios[i]['fin'])}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.normal,
                                        color: p.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        if ((horarios[i]['lugar'] ?? '').toString().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 16,
                                  color: p.green,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    horarios[i]['lugar'].toString(),
                                    style: TextStyle(
                                      color: p.text,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              boton(
                finalizada ? 'Reabrir\nCurso' : 'Finalizar\nCurso',
                Icons.check_circle_outline,
                p.text,
                () => _cambiarEstado(d),
              ),
              const SizedBox(width: 8),
              boton(
                'Modificar',
                Icons.edit_outlined,
                p.green,
                () => _modificar(d),
              ),
              const SizedBox(width: 8),
              boton(
                'Eliminar',
                Icons.delete_outline,
                const Color(0xFFE53935),
                () => _eliminar(d),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Tarjeta 2: asistencia + geocerca ─────────────────────────

  Widget _tarjetaAsistencia(
    Map<String, dynamic> d,
    Map<String, dynamic>? sesion,
    bool sesionActiva,
  ) {
    final p = _p;
    final finalizada = d['estado'] == 'finalizada';
    final geo = (d['geocerca'] as Map?) ?? {};
    final lat = (geo['lat'] as num?)?.toDouble();
    final lng = (geo['lng'] as num?)?.toDouble();
    final precision = (geo['precision'] as num?)?.toDouble();
    final radio = (geo['radio'] as num?)?.toInt() ?? 50;
    final validar = geo['validarGps'] != false;

    final horarios = d['horarios'] is List ? d['horarios'] as List : const [];
    final actual = _horarioActual(horarios);
    final aula =
        (actual ??
                (horarios.isNotEmpty && horarios.first is Map
                    ? horarios.first as Map
                    : null))?['lugar']
            ?.toString() ??
        'Aula';

    final restante = _expira == null
        ? 0
        : max(0, _expira!.difference(DateTime.now()).inSeconds);
    final permitir = sesion?['permitirEscaneo'] == true;
    final qrData = sesionActiva
        ? jsonEncode({'a': _id, 's': _sesionId, 't': sesion?['qrToken']})
        : null;

    String precisionTxt = 'Sin ubicación';
    if (precision != null) {
      precisionTxt =
          'Precisión\nGPS ${precision <= 20
              ? 'Alta'
              : precision <= 50
              ? 'Media'
              : 'Baja'}';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: p.greenBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(Icons.how_to_reg, size: 15, color: p.green),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Control de Asistencia',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: p.text,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: sesionActiva ? p.greenBg : p.soft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  sesionActiva ? 'ACTIVA' : 'INACTIVA',
                  style: TextStyle(
                    color: sesionActiva ? p.green : p.muted,
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Botón iniciar / finalizar clase
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: sesionActiva
                    ? const Color(0xFFC62828)
                    : const Color(0xFF14532D),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: (_ocupado || finalizada)
                  ? null
                  : () => sesionActiva ? _terminarClase() : _iniciarClase(d),
              icon: Icon(
                sesionActiva
                    ? Icons.stop_circle_outlined
                    : Icons.play_circle_outline,
                size: 20,
              ),
              label: Text(
                finalizada
                    ? 'Curso finalizado'
                    : sesionActiva
                    ? 'Finalizar Clase'
                    : 'Iniciar Clase y Asistencia QR',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // QR dinámico
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: p.soft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.qr_code_scanner, size: 16, color: p.green),
                        const SizedBox(width: 6),
                        Text(
                          'QR DINÁMICO',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: p.green,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    if (sesionActiva)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.refresh, size: 12, color: p.muted),
                            const SizedBox(width: 4),
                            Text(
                              'Renueva en ',
                              style: TextStyle(color: p.muted, fontSize: 11),
                            ),
                            Text(
                              '${restante}s',
                              style: TextStyle(
                                color: p.green,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: qrData == null
                      ? const SizedBox(
                          width: 180,
                          height: 180,
                          child: Icon(
                            Icons.qr_code_2,
                            size: 120,
                            color: Color(0x33000000),
                          ),
                        )
                      : Opacity(
                          opacity: permitir ? 1 : 0.15,
                          child: QrImageView(
                            data: qrData,
                            size: 180,
                            backgroundColor: Colors.white,
                          ),
                        ),
                ),
                const SizedBox(height: 14),
                Text(
                  qrData == null
                      ? 'Inicia la clase para generar el código QR de asistencia.'
                      : permitir
                      ? 'Los estudiantes deben escanear este código desde la app estando dentro del aula.'
                      : 'El escaneo está pausado. Actívalo para que los estudiantes puedan registrarse.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: p.muted, height: 1.3),
                ),
                const SizedBox(height: 14),
                Divider(height: 1, color: p.border),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.power_settings_new,
                          size: 18,
                          color: p.green,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Permitir escaneo ahora',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: p.text,
                          ),
                        ),
                      ],
                    ),
                    Switch(
                      value: sesionActiva && permitir,
                      activeColor: Colors.white,
                      activeTrackColor: const Color(0xFF14532D),
                      onChanged: (!sesionActiva || _ocupado)
                          ? null
                          : (v) => _run(
                              () =>
                                  _service.permitirEscaneo(_id!, _sesionId!, v),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Geocerca
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.my_location, size: 18, color: p.green),
                  const SizedBox(width: 8),
                  Text(
                    'Delimitación de Área\n(Geocerca)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      height: 1.2,
                      color: p.text,
                    ),
                  ),
                ],
              ),
              Text(
                precisionTxt,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: precision == null ? p.muted : p.green,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 140,
            width: double.infinity,
            decoration: BoxDecoration(
              color: p.dark ? const Color(0xFF2B332D) : const Color(0xFFE5EAE5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Stack(
              children: [
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: p.green.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: p.green,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.circle,
                          color: p.dark ? Colors.black : Colors.white,
                          size: 10,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      lat == null || lng == null
                          ? 'Ubicación no fijada'
                          : 'GPS: ${_dms(lat, 'N', 'S')} ${_dms(lng, 'E', 'W')}',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF14532D),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      aula.length > 18 ? '${aula.substring(0, 18)}…' : aula,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(12),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Centro de la geocerca',
                          style: TextStyle(fontSize: 10, color: Colors.black87),
                        ),
                        Text(
                          'Radio activo: ${radio}m',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF14532D),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _ubicando ? null : _fijarUbicacion,
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: p.border),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: _ubicando
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: p.green,
                      ),
                    )
                  : Icon(Icons.gps_fixed, size: 16, color: p.green),
              label: Text(
                lat == null
                    ? 'Fijar ubicación actual como aula'
                    : 'Actualizar ubicación del aula',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: p.green,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Radio de cobertura permitido',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final r in const [30, 50, 100]) ...[
                if (r != 30) const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: _ocupado ? null : () => _setGeo({'radio': r}),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: radio == r ? const Color(0xFF14532D) : p.soft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        r == 50 ? '50m (Aula)' : '$r metros',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: radio == r
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: radio == r ? Colors.white : p.text,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: p.soft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(Icons.gps_fixed, size: 18, color: p.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Validar GPS obligatorio',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: p.text,
                        ),
                      ),
                      Text(
                        'Rechaza registros fuera del perímetro',
                        style: TextStyle(fontSize: 10, color: p.muted),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: validar,
                  activeColor: Colors.white,
                  activeTrackColor: const Color(0xFF14532D),
                  onChanged: _ocupado
                      ? null
                      : (v) => _setGeo({'validarGps': v}),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Estudiantes ─────────────────────────

  Widget _seccionEstudiantes(
    Map<String, dynamic> d,
    List<Map<String, dynamic>> est,
    Map<String, dynamic> presentes,
    bool sesionActiva,
  ) {
    final p = _p;
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtrados = est.where((e) {
      if (q.isEmpty) return true;
      return (e['nombre'] ?? '').toString().toLowerCase().contains(q) ||
          (e['correo'] ?? '').toString().toLowerCase().contains(q);
    }).toList();
    final visibles = (q.isNotEmpty || _verTodos)
        ? filtrados
        : filtrados.take(5).toList();
    final ocultos = filtrados.length - visibles.length;

    final registradas = est
        .where((e) => presentes.containsKey(e['correo']))
        .length;
    final pendientes = est.length - registradas;

    Widget contador(IconData ic, Color icColor, Color bg, String v, String t) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(ic, color: icColor, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        v,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: p.text,
                        ),
                      ),
                      Text(
                        t,
                        style: TextStyle(
                          fontSize: 10,
                          color: p.muted,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Estudiantes\nMatriculados',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                height: 1.2,
                color: p.text,
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.soft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${est.length}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: p.text,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                ElevatedButton.icon(
                  onPressed: _ocupado ? null : _agregarEstudiante,
                  icon: const Icon(Icons.person_add_alt_1, size: 16),
                  label: const Text(
                    'Agregar\nEstudiante',
                    style: TextStyle(fontSize: 10, height: 1.1),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: _ocupado ? null : () => _exportarPdf(d, est),
                  child: Column(
                    children: [
                      Icon(Icons.download, size: 16, color: p.green),
                      Text(
                        'Lista\nPDF',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10,
                          color: p.green,
                          fontWeight: FontWeight.bold,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            contador(
              Icons.how_to_reg_outlined,
              p.green,
              p.greenBg,
              '$registradas / ${est.length}',
              'Asistencias\nregistradas',
            ),
            const SizedBox(width: 10),
            contador(
              Icons.assignment_outlined,
              p.muted,
              p.soft,
              '$pendientes',
              sesionActiva
                  ? 'Sin registrar\nasistencia'
                  : 'Pendientes de\ninicio',
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _searchCtrl,
          style: TextStyle(fontSize: 13, color: p.text),
          decoration: InputDecoration(
            filled: true,
            fillColor: p.card,
            hintText: 'Buscar por nombre o correo institucional...',
            hintStyle: TextStyle(color: p.muted, fontSize: 12),
            prefixIcon: Icon(Icons.search, color: p.muted, size: 20),
            suffixIcon: q.isEmpty
                ? null
                : IconButton(
                    onPressed: _searchCtrl.clear,
                    icon: Icon(Icons.close, color: p.muted, size: 18),
                  ),
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (est.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Aún no hay estudiantes matriculados.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 13),
            ),
          )
        else if (filtrados.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Sin resultados para "$q".',
              style: TextStyle(color: p.muted, fontSize: 13),
            ),
          )
        else
          ...visibles.map(
            (e) => _tile(
              e,
              presentes[e['correo']],
              presentes.containsKey(e['correo']),
            ),
          ),
        if (q.isEmpty && (ocultos > 0 || (_verTodos && est.length > 5)))
          GestureDetector(
            onTap: () => setState(() => _verTodos = !_verTodos),
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: p.greenBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.group_add_outlined, size: 18, color: p.green),
                  const SizedBox(width: 8),
                  Text(
                    _verTodos
                        ? 'Ver menos'
                        : '+ $ocultos estudiantes adicionales matriculados',
                    style: TextStyle(
                      color: p.green,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _tile(Map<String, dynamic> e, dynamic hora, bool presente) {
    final p = _p;
    final nombre = (e['nombre'] ?? '').toString();
    final vinculado = e['vinculado'] == true;

    String? horaTxt;
    if (hora is Timestamp) {
      final t = hora.toDate();
      horaTxt =
          '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: vinculado
                ? const Color(0xFF8DF0A0)
                : const Color(0xFFFFE9B8),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            _iniciales(nombre),
            style: TextStyle(
              color: vinculado
                  ? const Color(0xFF14532D)
                  : const Color(0xFF8A5A00),
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
        title: Text(
          nombre,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: p.text,
          ),
        ),
        subtitle: Text(
          vinculado ? '${e['correo']}' : '${e['correo']} • Pre-registro',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, color: p.muted),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (presente)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle, color: p.green, size: 18),
                    if (horaTxt != null)
                      Text(
                        horaTxt,
                        style: TextStyle(fontSize: 10, color: p.green),
                      ),
                  ],
                ),
              ),
            IconButton(
              onPressed: _ocupado ? null : () => _quitarEstudiante(e),
              icon: Icon(Icons.delete_outline, color: p.muted, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}
