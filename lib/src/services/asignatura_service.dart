import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Un estudiante de la lista, ya cruzado con los usuarios registrados.
class EstudianteVinculo {
  final String correo;
  final String nombre;

  /// uid de su cuenta si ya está registrado; null si aún no.
  final String? uid;

  const EstudianteVinculo({
    required this.correo,
    required this.nombre,
    this.uid,
  });

  bool get vinculado => uid != null;
}

/// Estructura en Firestore:
///
/// Asignaturas/{id}                      datos de la asignatura + horarios
/// Asignaturas/{id}/Estudiantes/{correo} correo, nombre, rol, uid?, vinculado
/// Preregistros/{correo}                 correo, nombre, rol, asignaturas[]
///                                       (solo para quien aún NO tiene cuenta)
///
/// Cuando ese estudiante se registre, AuthService lee su Preregistro,
/// completa el uid en cada Estudiantes/{correo} y borra el Preregistro.
class AsignaturaService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Busca cuáles correos ya tienen cuenta. Devuelve correo -> {uid, usuario}.
  Future<Map<String, Map<String, dynamic>>> buscarRegistrados(
    List<String> correos,
  ) async {
    final res = <String, Map<String, dynamic>>{};

    // whereIn admite máximo 30 valores por consulta
    for (var i = 0; i < correos.length; i += 30) {
      final lote = correos.sublist(i, min(i + 30, correos.length));
      final snap = await _db
          .collection('Usuarios')
          .where('correo', whereIn: lote)
          .get();

      for (final d in snap.docs) {
        final data = d.data();
        final correo = (data['correo'] as String).toLowerCase();
        res[correo] = {'uid': d.id, 'usuario': data['usuario']};
      }
    }
    return res;
  }

  /// Crea la asignatura, matricula a todos y pre-registra a los que no
  /// tienen cuenta. Devuelve el id de la asignatura.
  Future<String> crear({
    required String nombre,
    required String programa,
    required String periodo,
    required List<Map<String, dynamic>> horarios,
    required List<EstudianteVinculo> estudiantes,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw FirebaseAuthException(code: 'user-not-found');

    final perfil = await _db.collection('Usuarios').doc(user.uid).get();
    final ref = _db.collection('Asignaturas').doc();
    final vinculados = estudiantes.where((e) => e.vinculado).length;

    final ops = <void Function(WriteBatch)>[];

    ops.add(
      (b) => b.set(ref, {
        'nombre': nombre,
        'programa': programa,
        'periodo': periodo,
        'horarios': horarios,
        'docenteUid': user.uid,
        'docenteNombre': perfil.data()?['usuario'],
        'totalEstudiantes': estudiantes.length,
        'vinculados': vinculados,
        'creadoEn': FieldValue.serverTimestamp(),
      }),
    );

    for (final e in estudiantes) {
      ops.add(
        (b) => b.set(ref.collection('Estudiantes').doc(e.correo), {
          'correo': e.correo,
          'nombre': e.nombre,
          'rol': false,
          'uid': e.uid,
          'vinculado': e.vinculado,
        }),
      );

      if (!e.vinculado) {
        ops.add(
          (b) => b.set(_db.collection('Preregistros').doc(e.correo), {
            'correo': e.correo,
            'nombre': e.nombre,
            'rol': false,
            'asignaturas': FieldValue.arrayUnion([ref.id]),
          }, SetOptions(merge: true)),
        );
      }
    }

    // Un batch admite 500 operaciones; se usan lotes de 400
    for (var i = 0; i < ops.length; i += 400) {
      final batch = _db.batch();
      for (final op in ops.skip(i).take(400)) {
        op(batch);
      }
      await batch.commit();
    }

    return ref.id;
  }

  // ───────────────────────── Detalle de asignatura ─────────────────────────

  /// El QR se renueva cada tantos segundos mientras la pantalla está abierta.
  static const int qrSegundos = 60;

  DocumentReference<Map<String, dynamic>> _asig(String id) =>
      _db.collection('Asignaturas').doc(id);

  Stream<DocumentSnapshot<Map<String, dynamic>>> asignaturaStream(String id) =>
      _asig(id).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> estudiantesStream(String id) =>
      _asig(id).collection('Estudiantes').snapshots();

  Stream<DocumentSnapshot<Map<String, dynamic>>> sesionStream(
    String id,
    String sesionId,
  ) => _asig(id).collection('Sesiones').doc(sesionId).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> asistenciasStream(
    String id,
    String sesionId,
  ) =>
      _asig(id)
          .collection('Sesiones')
          .doc(sesionId)
          .collection('Asistencias')
          .snapshots();

  Future<void> actualizarDatos(
    String id, {
    required String nombre,
    required String programa,
    required String periodo,
  }) =>
      _asig(id)
          .update({'nombre': nombre, 'programa': programa, 'periodo': periodo});

  Future<void> cambiarEstado(
    String id, {
    required bool finalizada,
    String? sesionActivaId,
  }) async {
    if (finalizada && sesionActivaId != null) {
      await terminarSesion(id, sesionActivaId);
    }
    await _asig(id).update({'estado': finalizada ? 'finalizada' : 'activa'});
  }

  // ── Estudiantes ──

  /// Matricula a un estudiante: lo vincula si tiene cuenta; si no, lo
  /// pre-registra (nombre, correo y rol).
  Future<void> agregarEstudiante(
    String asigId, {
    required String correo,
    required String nombre,
  }) async {
    correo = correo.trim().toLowerCase();
    final ref = _asig(asigId).collection('Estudiantes').doc(correo);

    if ((await ref.get()).exists) {
      throw const AsignaturaException('Ese estudiante ya está matriculado');
    }

    final registrados = await buscarRegistrados([correo]);
    final uid = registrados[correo]?['uid'] as String?;

    final batch = _db.batch();
    batch.set(ref, {
      'correo': correo,
      'nombre': nombre,
      'rol': false,
      'uid': uid,
      'vinculado': uid != null,
    });
    if (uid == null) {
      batch.set(_db.collection('Preregistros').doc(correo), {
        'correo': correo,
        'nombre': nombre,
        'rol': false,
        'asignaturas': FieldValue.arrayUnion([asigId]),
      }, SetOptions(merge: true));
    }
    batch.update(_asig(asigId), {
      'totalEstudiantes': FieldValue.increment(1),
      if (uid != null) 'vinculados': FieldValue.increment(1),
    });
    await batch.commit();
  }

  Future<void> quitarEstudiante(
    String asigId, {
    required String correo,
    required bool vinculado,
  }) async {
    final batch = _db.batch();
    batch.delete(_asig(asigId).collection('Estudiantes').doc(correo));
    batch.update(_asig(asigId), {
      'totalEstudiantes': FieldValue.increment(-1),
      if (vinculado) 'vinculados': FieldValue.increment(-1),
    });
    await batch.commit();

    if (!vinculado) {
      try {
        await _db.collection('Preregistros').doc(correo).update({
          'asignaturas': FieldValue.arrayRemove([asigId]),
        });
      } catch (_) {}
    }
  }

  // ── Eliminar asignatura completa ──

  Future<void> eliminar(String id) async {
    final ref = _asig(id);

    final est = await ref.collection('Estudiantes').get();
    final pendientes = est.docs
        .where((d) => d.data()['vinculado'] != true)
        .map((d) => d.id)
        .toList();

    final sesiones = await ref.collection('Sesiones').get();
    for (final s in sesiones.docs) {
      await _borrarDocs(s.reference.collection('Asistencias'));
    }
    await _borrarDocs(ref.collection('Sesiones'));
    await _borrarDocs(ref.collection('Estudiantes'));
    await ref.delete();

    for (final correo in pendientes) {
      try {
        await _db.collection('Preregistros').doc(correo).update({
          'asignaturas': FieldValue.arrayRemove([id]),
        });
      } catch (_) {}
    }
  }

  Future<void> _borrarDocs(
    CollectionReference<Map<String, dynamic>> col,
  ) async {
    final snap = await col.get();
    for (var i = 0; i < snap.docs.length; i += 400) {
      final b = _db.batch();
      for (final d in snap.docs.skip(i).take(400)) {
        b.delete(d.reference);
      }
      await b.commit();
    }
  }

  // ── Geocerca ──

  /// Guarda campos de la geocerca (lat, lng, precision, radio, validarGps).
  /// Si hay una sesión activa, la actualiza también.
  Future<void> actualizarGeocerca(
    String id,
    Map<String, dynamic> campos, {
    String? sesionId,
  }) async {
    await _asig(id).set({'geocerca': campos}, SetOptions(merge: true));
    if (sesionId != null) {
      final paraSesion = Map<String, dynamic>.from(campos)..remove('precision');
      if (paraSesion.isNotEmpty) {
        await _asig(id).collection('Sesiones').doc(sesionId).update(paraSesion);
      }
    }
  }

  // ── Sesión de asistencia (QR dinámico) ──

  String _nuevoToken() {
    const c = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(16, (_) => c[r.nextInt(c.length)]).join();
  }

  Timestamp _expiraEn() => Timestamp.fromDate(
    DateTime.now().add(const Duration(seconds: qrSegundos)),
  );

  Future<String> iniciarSesion(
    String asigId, {
    double? lat,
    double? lng,
    required int radio,
    required bool validarGps,
  }) async {
    final ses = _asig(asigId).collection('Sesiones').doc();
    final batch = _db.batch();
    batch.set(ses, {
      'inicio': FieldValue.serverTimestamp(),
      'activa': true,
      'permitirEscaneo': true,
      'qrToken': _nuevoToken(),
      'qrExpira': _expiraEn(),
      'lat': lat,
      'lng': lng,
      'radio': radio,
      'validarGps': validarGps,
    });
    batch.update(_asig(asigId), {'sesionActivaId': ses.id});
    await batch.commit();
    return ses.id;
  }

  Future<void> rotarToken(String asigId, String sesionId) =>
      _asig(asigId)
          .collection('Sesiones')
          .doc(sesionId)
          .update({'qrToken': _nuevoToken(), 'qrExpira': _expiraEn()});

  Future<void> permitirEscaneo(String asigId, String sesionId, bool valor) =>
      _asig(asigId)
          .collection('Sesiones')
          .doc(sesionId)
          .update({'permitirEscaneo': valor});

  Future<void> terminarSesion(String asigId, String sesionId) async {
    final batch = _db.batch();
    batch.update(_asig(asigId).collection('Sesiones').doc(sesionId), {
      'activa': false,
      'permitirEscaneo': false,
      'fin': FieldValue.serverTimestamp(),
    });
    batch.update(_asig(asigId), {'sesionActivaId': FieldValue.delete()});
    await batch.commit();
  }

  // ───────────────────────── Estadísticas del docente ─────────────────────────

  /// Obtiene las estadísticas del docente autenticado.
  Future<Map<String, num>> obtenerEstadisticasDocente() async {
    final user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(code: 'user-not-found');
    }

    final asignaturas = await _db
        .collection('Asignaturas')
        .where('docenteUid', isEqualTo: user.uid)
        .get();

    int totalEstudiantes = 0;
    int totalMinutos = 0;

    for (final asignatura in asignaturas.docs) {
      final data = asignatura.data();

      // ───────── HORAS SEMANALES ─────────

      final horarios = data['horarios'];

      if (horarios is List) {
        for (final horario in horarios) {
          if (horario is! Map) continue;

          final inicio = horario['inicio']?.toString();
          final fin = horario['fin']?.toString();

          if (inicio == null || fin == null) continue;

          final partesInicio = inicio.split(':');
          final partesFin = fin.split(':');

          if (partesInicio.length != 2 || partesFin.length != 2) {
            continue;
          }

          final horaInicio = int.tryParse(partesInicio[0]);
          final minutoInicio = int.tryParse(partesInicio[1]);

          final horaFin = int.tryParse(partesFin[0]);
          final minutoFin = int.tryParse(partesFin[1]);

          if (horaInicio == null ||
              minutoInicio == null ||
              horaFin == null ||
              minutoFin == null) {
            continue;
          }

          if (horaInicio < 0 ||
              horaInicio > 23 ||
              minutoInicio < 0 ||
              minutoInicio > 59 ||
              horaFin < 0 ||
              horaFin > 23 ||
              minutoFin < 0 ||
              minutoFin > 59) {
            continue;
          }

          final minutosInicio = horaInicio * 60 + minutoInicio;
          final minutosFin = horaFin * 60 + minutoFin;

          if (minutosFin > minutosInicio) {
            totalMinutos += minutosFin - minutosInicio;
          }
        }
      }

      // ───────── ESTUDIANTES VINCULADOS ─────────

      final estudiantes = await asignatura.reference
          .collection('Estudiantes')
          .where('vinculado', isEqualTo: true)
          .count()
          .get();

      totalEstudiantes += estudiantes.count ?? 0;
    }

    return {
      'materias': asignaturas.docs.length,
      'estudiantes': totalEstudiantes,
      'horas': totalMinutos / 60,
    };
  }

  Future<Map<String, dynamic>> obtenerResumenDocente() async {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('No hay un docente autenticado');
    }

    final resultado = await _db
        .collection('Asignaturas')
        .where('docenteUid', isEqualTo: user.uid)
        .get();

    int totalEstudiantes = 0;

    final ahora = DateTime.now();

    const dias = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];

    final diaActual = ahora.weekday;
    final minutosActuales = ahora.hour * 60 + ahora.minute;

    Map<String, dynamic>? proximaClase;
    int? mejorDiferencia;

    for (final asignatura in resultado.docs) {
      final datos = asignatura.data();

      // Obtener el total de estudiantes del documento principal.
      totalEstudiantes += (datos['totalEstudiantes'] as num?)?.toInt() ?? 0;

      // Revisar los horarios.
      final horarios = datos['horarios'];

      if (horarios is! List) continue;

      for (final horario in horarios) {
        if (horario is! Map) continue;

        final dia = horario['dia']?.toString();
        final inicio = horario['inicio']?.toString();
        final fin = horario['fin']?.toString();
        final lugar = horario['lugar']?.toString() ?? 'Sin lugar';

        if (dia == null || inicio == null || fin == null) {
          continue;
        }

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

        int diferencia = (indiceDia + 1 - diaActual) % 7;

        if (diferencia == 0 && minutosInicio < minutosActuales) {
          diferencia = 7;
        }

        final diferenciaTotal =
            diferencia * 24 * 60 + minutosInicio - minutosActuales;

        if (mejorDiferencia == null || diferenciaTotal < mejorDiferencia) {
          mejorDiferencia = diferenciaTotal;

          proximaClase = {
            'nombre': datos['nombre']?.toString() ?? 'Sin nombre',
            'dia': dia,
            'inicio': inicio,
            'fin': fin,
            'lugar': lugar,
          };
        }
      }
    }

    return {
      'materias': resultado.docs.length,
      'estudiantes': totalEstudiantes,
      'proximaClase': proximaClase,
    };
  }

  /// Escucha en tiempo real las asignaturas del docente autenticado.
  Stream<QuerySnapshot<Map<String, dynamic>>> historialDocenteStream() {
    final user = _auth.currentUser;

    if (user == null) {
      return Stream.error(FirebaseAuthException(code: 'user-not-found'));
    }

    return _db
        .collection('Asignaturas')
        .where('docenteUid', isEqualTo: user.uid)
        .snapshots();
  }
}

class AsignaturaException implements Exception {
  final String mensaje;
  const AsignaturaException(this.mensaje);
  @override
  String toString() => mensaje;
}
