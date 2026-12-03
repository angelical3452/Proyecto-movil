import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:convert';
import '../models/Perfil.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const String _dominio = 'udla.edu.co';

  CollectionReference<Map<String, dynamic>> get _usuarios =>
      _db.collection('Usuarios');
  CollectionReference<Map<String, dynamic>> get _nombres =>
      _db.collection('nombresUsuario');

  User? get usuarioActual => _auth.currentUser;
  Stream<User?> get estadoAuth => _auth.authStateChanges();

  /// true si la cuenta tiene contraseña (no es solo Microsoft)
  bool get tienePassword =>
      _auth.currentUser?.providerData.any((p) => p.providerId == 'password') ??
      false;

  // ───────────────────────── REGISTRO ─────────────────────────

  Future<Map<String, dynamic>?> registrar({
    required String correo,
    required String password,
    required String usuario,
    bool rol = false,
  }) async {
    correo = correo.trim().toLowerCase();

    final cred = await _auth.createUserWithEmailAndPassword(
      email: correo,
      password: password,
    );
    final uid = cred.user!.uid;

    try {
      await _guardarPerfil(
        uid: uid,
        correo: correo,
        usuario: usuario,
        rol: rol,
      );
    } catch (e) {
      // Rollback: si falla Firestore (ej. usuario repetido) se borra de Auth
      await cred.user!.delete();
      rethrow;
    }

    // Si un docente ya lo había matriculado desde un Excel, se vincula ahora
    await _vincularPreregistro(uid, correo);

    return obtenerPerfil();
  }

  /// Si existe Preregistros/{correo}, completa el uid en cada
  /// Asignaturas/{id}/Estudiantes/{correo} y borra el preregistro.
  /// Es "best effort": si falla no debe impedir el registro.
  Future<void> _vincularPreregistro(String uid, String correo) async {
    try {
      final ref = _db.collection('Preregistros').doc(correo.toLowerCase());
      final snap = await ref.get();
      if (!snap.exists) return;

      final ids = List<String>.from(snap.data()?['asignaturas'] ?? const []);
      final batch = _db.batch();
      for (final id in ids) {
        batch.update(
          _db
              .collection('Asignaturas')
              .doc(id)
              .collection('Estudiantes')
              .doc(correo.toLowerCase()),
          {'uid': uid, 'vinculado': true},
        );
      }
      batch.delete(ref);
      await batch.commit();
    } catch (_) {}
  }

  /// Crea Usuarios/{uid} y reserva nombresUsuario/{usuario} en una
  /// transacción: o se crean los dos o no se crea ninguno.
  Future<void> _guardarPerfil({
    required String uid,
    required String correo,
    required String usuario,
    required bool rol,
  }) {
    return _db.runTransaction((tx) async {
      final refNombre = _nombres.doc(usuario);
      final existente = await tx.get(refNombre);

      if (existente.exists) {
        throw FirebaseAuthException(
          code: 'username-already-in-use',
          message: 'Ese nombre de usuario ya está en uso',
        );
      }

      tx.set(refNombre, {'uid': uid, 'correo': correo});
      tx.set(_usuarios.doc(uid), {
        'correo': correo,
        'rol': rol,
        'usuario': usuario,
        'tema': 'claro',
        'recordatorios': true,
      });
    });
  }

  // ───────────────────────── LOGIN ─────────────────────────

  Future<Map<String, dynamic>?> iniciarSesion({
    required String identificador,
    required String password,
  }) async {
    String correo;

    if (identificador.contains('@')) {
      correo = identificador;
    } else {
      // Un solo get al documento (sin listar usuarios)
      final doc = await _nombres.doc(identificador).get();
      final correoGuardado = doc.data()?['correo'] as String?;

      if (correoGuardado == null) {
        throw FirebaseAuthException(code: 'invalid-credential');
      }
      correo = correoGuardado;
    }

    await _auth.signInWithEmailAndPassword(email: correo, password: password);
    return obtenerPerfil();
  }

  // ───────────────────────── MICROSOFT ─────────────────────────

  Future<Map<String, dynamic>?> iniciarConMicrosoft() async {
    final provider = OAuthProvider('microsoft.com');
    provider.setCustomParameters({
      'tenant': 'TU_TENANT_ID', // reemplázalo por el real
      'prompt': 'select_account',
    });
    provider.addScope('email');
    provider.addScope('profile');

    final UserCredential cred;
    try {
      cred = await _auth.signInWithProvider(provider);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'account-exists-with-different-credential') {
        throw FirebaseAuthException(
          code: e.code,
          message: 'Ya existe una cuenta con ese correo. Entra con tu contraseña y vincula Microsoft desde tu perfil.',
        );
      }
      rethrow;
    }

    final user = cred.user!;
    final correo =
        user.email ??
        (user.providerData.isNotEmpty ? user.providerData.first.email : null);

    // Aquí no hay formulario, por eso el dominio se revisa en el servicio
    if (correo == null || !correo.endsWith('@$_dominio')) {
      if (cred.additionalUserInfo?.isNewUser == true) {
        await user.delete();
      } else {
        await _auth.signOut();
      }
      throw FirebaseAuthException(
        code: 'invalid-domain',
        message: 'Debes usar tu correo institucional',
      );
    }

    final ref = _usuarios.doc(user.uid);
    if (!(await ref.get()).exists) {
      final base = (user.displayName?.trim().isNotEmpty == true)
          ? user.displayName!.trim()
          : correo.split('@').first;

      // Si el nombre ya existe, se le agrega un sufijo del uid
      var nombre = base;
      if ((await _nombres.doc(nombre).get()).exists) {
        nombre = '$base${user.uid.substring(0, 4)}';
      }

      await _guardarPerfil(
        uid: user.uid,
        correo: correo.toLowerCase(),
        usuario: nombre,
        rol: false,
      );
      await _vincularPreregistro(user.uid, correo);
    }

    return obtenerPerfil();
  }

  // ───────────────────────── CONFIGURACIÓN ─────────────────────────

  /// Cambia el nombre de usuario de forma atómica:
  /// reserva el nuevo, libera el anterior y actualiza el perfil.
  Future<void> actualizarUsuario(String nuevo) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw FirebaseAuthException(code: 'user-not-found');
    }
    final uid = user.uid;

    await _db.runTransaction((tx) async {
      final refUsuario = _usuarios.doc(uid);
      final refNuevo = _nombres.doc(nuevo);

      // En transacciones, todas las lecturas van antes de las escrituras
      final snapUsuario = await tx.get(refUsuario);
      final snapNuevo = await tx.get(refNuevo);
      final actual = snapUsuario.data()?['usuario'] as String?;

      if (actual == nuevo) return;
      if (snapNuevo.exists) {
        throw FirebaseAuthException(
          code: 'username-already-in-use',
          message: 'Ese nombre de usuario ya está en uso',
        );
      }

      tx.set(refNuevo, {'uid': uid, 'correo': user.email});
      if (actual != null) tx.delete(_nombres.doc(actual));
      tx.update(refUsuario, {'usuario': nuevo});
    });
  }

  /// Reautentica con la contraseña actual y luego la cambia.
  Future<void> cambiarPassword({
    required String actual,
    required String nueva,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw FirebaseAuthException(code: 'user-not-found');
    }
    final cred = EmailAuthProvider.credential(
      email: user.email!,
      password: actual,
    );
    await user.reauthenticateWithCredential(cred);
    await user.updatePassword(nueva);
  }

  /// Sube la foto a Storage (fotos/{uid}) y guarda la URL en el perfil.

  /// Guarda la fotografía directamente en Usuarios/{uid}.
  Future<String> subirFoto(File archivo) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(code: 'user-not-found');
    }

    // Convertir la imagen a Base64.
    final bytes = await archivo.readAsBytes();
    final imagenBase64 = base64Encode(bytes);

    // Firestore permite documentos de máximo 1 MiB.
    // Dejamos margen para los demás campos del perfil.
    if (imagenBase64.length > 900 * 1024) {
      throw Exception(
        'La imagen es demasiado grande para guardarla en Firestore.',
      );
    }

    // Guardar sin sobrescribir los demás datos del usuario.
    await _usuarios.doc(user.uid).update({'fotoBase64': imagenBase64});

    return imagenBase64;
  }

  /// Elimina únicamente la fotografía del perfil.
  Future<void> eliminarFoto() async {
    final user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(code: 'user-not-found');
    }

    await _usuarios.doc(user.uid).update({'fotoBase64': FieldValue.delete()});
  }

  Future<void> guardarTema(bool oscuro) {
    final uid = _auth.currentUser!.uid;
    return _usuarios.doc(uid).update({'tema': oscuro ? 'oscuro' : 'claro'});
  }

  Future<void> guardarPreferencias({
    required bool oscuro,
    required bool recordatorios,
  }) {
    final uid = _auth.currentUser!.uid;
    return _usuarios.doc(uid).update({
      'tema': oscuro ? 'oscuro' : 'claro',
      'recordatorios': recordatorios,
    });
  }

  // ───────────────────────── OTROS ─────────────────────────

  Future<void> cerrarSesion() => _auth.signOut();

  Future<Map<String, dynamic>?> obtenerPerfil() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;
    final doc = await _usuarios.doc(uid).get();
    return doc.data();
  }

  Stream<Perfil?> perfilActual() {
    return _auth.authStateChanges().asyncExpand((user) {
      if (user == null) return Stream.value(null);

      return _usuarios.doc(user.uid).snapshots().map((doc) {
        final data = doc.data();
        if (data == null) return null;
        return Perfil.fromMap(user.uid, data);
      });
    });
  }

  /// Convierte el código de error en un mensaje para mostrar al usuario
  static String mensajeError(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'Ese correo ya está registrado';
      case 'username-already-in-use':
        return 'Ese nombre de usuario ya está en uso';
      case 'weak-password':
        return 'La contraseña es muy débil';
      case 'invalid-domain':
        return 'Debes usar tu correo institucional';
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Usuario o contraseña incorrectos';
      case 'requires-recent-login':
        return 'Por seguridad, cierra sesión y vuelve a entrar';
      case 'too-many-requests':
        return 'Demasiados intentos. Intenta más tarde';
      case 'network-request-failed':
        return 'Sin conexión a internet';
      case 'account-exists-with-different-credential':
        return e.message ?? 'Ya existe una cuenta con ese correo';
      case 'popup-closed-by-user':
      case 'canceled':
        return 'Inicio de sesión cancelado';
      default:
        return 'Ocurrió un error. Intenta de nuevo';
    }
  }
}
