import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'dart:convert';

import '../services/auth_service.dart';
import '../services/theme_controller.dart';

class ConfiguracionScreen extends StatefulWidget {
  const ConfiguracionScreen({super.key});

  @override
  State<ConfiguracionScreen> createState() => _ConfiguracionScreenState();
}

class _ConfiguracionScreenState extends State<ConfiguracionScreen> {
  final _auth = AuthService();

  final _nameController = TextEditingController();
  final _currentPassController = TextEditingController();
  final _newPassController = TextEditingController();
  final _confirmPassController = TextEditingController();

  bool _hideCurrent = true;
  bool _hideNew = true;
  bool _hideConfirm = true;

  // Estado editable
  bool _isDark = false;
  bool _reminders = true;

  // Valores guardados (para detectar cambios y poder descartar)
  String _usuarioOriginal = '';

  String? _fotoBase64;
  String _rolLabel = 'Usuario';

  bool _cargando = true;
  bool _guardando = false;
  bool _subiendoFoto = false;
  bool _cambiandoPass = false;

  // ───────────── paleta que respeta claro/oscuro ─────────────
  bool get _dark => Theme.of(context).brightness == Brightness.dark;
  Color get _cardColor => _dark ? const Color(0xFF1E2420) : Colors.white;
  Color get _text => _dark ? const Color(0xFFECEFEA) : const Color(0xFF1C1C1C);
  Color get _muted => _dark ? const Color(0xFFA9B0A8) : const Color(0xFF555B55);
  Color get _fieldColor =>
      _dark ? const Color(0xFF2A312C) : const Color(0xFFF1F2EC);
  Color get _chip => _dark ? const Color(0xFF2A312C) : const Color(0xFFE4E7E1);
  Color get _green => _dark ? const Color(0xFF6FD98A) : const Color(0xFF005A2B);
  static const _okGreen = Color(0xFF00843D);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _currentPassController.dispose();
    _newPassController.dispose();
    _confirmPassController.dispose();
    super.dispose();
  }

  // ───────────────────────── Acciones ─────────────────────────

  Future<void> _cargar() async {
    try {
      final perfil = await _auth.obtenerPerfil();
      if (!mounted) return;
      setState(() {
        _usuarioOriginal = (perfil?['usuario'] as String?) ?? '';
        _nameController.text = _usuarioOriginal;
        _fotoBase64 = perfil?['fotoBase64'] as String?;
        _isDark = perfil?['tema'] == 'oscuro';
        _reminders = (perfil?['recordatorios'] as bool?) ?? true;
        _rolLabel = (perfil?['rol'] == true) ? 'Docente' : 'Usuario';
      });
      ThemeController.setDark(_isDark);
    } catch (_) {
      _msg('No se pudo cargar tu perfil', error: true);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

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

  Future<void> _subirFoto() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 60,
    );

    if (x == null) return;

    final file = File(x.path);

    setState(() => _subiendoFoto = true);

    try {
      final imagen = await _auth.subirFoto(file);

      if (!mounted) return;

      setState(() => _fotoBase64 = imagen);
      _msg('Foto actualizada correctamente');
    } catch (e) {
      if (!mounted) return;

      _msg(
        e.toString().contains('demasiado grande')
            ? 'La imagen es demasiado grande. Selecciona otra.'
            : 'No se pudo guardar la fotografía',
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() => _subiendoFoto = false);
      }
    }
  }

  Future<void> _eliminarFoto() async {
    if (_fotoBase64 == null) return;

    setState(() => _subiendoFoto = true);

    try {
      await _auth.eliminarFoto();

      if (!mounted) return;

      setState(() => _fotoBase64 = null);
      _msg('Foto eliminada correctamente');
    } catch (_) {
      _msg('No se pudo eliminar la foto', error: true);
    } finally {
      if (mounted) {
        setState(() => _subiendoFoto = false);
      }
    }
  }

  Future<void> _cambiarPassword() async {
    final actual = _currentPassController.text;
    final nueva = _newPassController.text;
    final confirmar = _confirmPassController.text;

    if (actual.isEmpty || nueva.isEmpty || confirmar.isEmpty) {
      _msg('Completa los tres campos de contraseña', error: true);
      return;
    }
    if (!_hasMinLength || !_hasAlphanumeric) {
      _msg('La nueva contraseña no cumple los requisitos', error: true);
      return;
    }
    if (nueva != confirmar) {
      _msg('Las contraseñas nuevas no coinciden', error: true);
      return;
    }
    if (nueva == actual) {
      _msg('La nueva contraseña debe ser distinta a la actual', error: true);
      return;
    }

    setState(() => _cambiandoPass = true);
    try {
      await _auth.cambiarPassword(actual: actual, nueva: nueva);
      _currentPassController.clear();
      _newPassController.clear();
      _confirmPassController.clear();
      _msg('Contraseña actualizada');
    } on FirebaseAuthException catch (e) {
      _msg(AuthService.mensajeError(e), error: true);
    } catch (_) {
      _msg('No se pudo actualizar la contraseña', error: true);
    } finally {
      if (mounted) setState(() => _cambiandoPass = false);
    }
  }

  Future<void> _guardar() async {
    final nombre = _nameController.text.trim();
    if (nombre.isEmpty || nombre.contains('/')) {
      _msg('Nombre de usuario inválido', error: true);
      return;
    }

    setState(() => _guardando = true);
    try {
      if (nombre != _usuarioOriginal) {
        await _auth.actualizarUsuario(nombre);
        _usuarioOriginal = nombre;
      }
      await _auth.guardarPreferencias(
        oscuro: _isDark,
        recordatorios: _reminders,
      );
      _msg('Cambios guardados');
    } on FirebaseAuthException catch (e) {
      _msg(AuthService.mensajeError(e), error: true);
    } catch (_) {
      _msg('No se pudieron guardar los cambios', error: true);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _descartar() => Navigator.of(context).maybePop();

  Future<void> _elegirTema(bool oscuro) async {
    if (oscuro == _isDark) return;
    final anterior = _isDark;

    setState(() => _isDark = oscuro);
    ThemeController.setDark(oscuro);

    try {
      await _auth.guardarTema(oscuro);
    } catch (_) {
      // si falla el guardado, se revierte
      if (!mounted) return;
      setState(() => _isDark = anterior);
      ThemeController.setDark(anterior);
      _msg('No se pudo guardar el tema', error: true);
    }
  }

  // ───────────────────────── Validación de contraseña ─────────────────────────

  String get _newPass => _newPassController.text;
  bool get _hasMinLength => _newPass.length >= 8;
  bool get _hasAlphanumeric =>
      RegExp(r'[A-Za-z]').hasMatch(_newPass) &&
      RegExp(r'[0-9]').hasMatch(_newPass);
  int get _strength => _newPass.isEmpty
      ? 0
      : (_hasMinLength ? 1 : 0) +
            (_hasAlphanumeric ? 1 : 0) +
            (_newPass.length >= 12 ? 1 : 0);
  String get _strengthLabel =>
      const ['Sin evaluar', 'Débil', 'Media', 'Fuerte'][_strength];

  // ───────────────────────── Helpers de UI ─────────────────────────

  Widget _card(Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _cardColor,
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

  Widget _label(String t) => Text(
    t,
    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _text),
  );

  Widget _sectionTitle(String titulo, String lado, {bool ladoVerde = false}) =>
      Row(
        children: [
          Icon(Icons.circle, size: 10, color: _green),
          const SizedBox(width: 8),
          Text(
            titulo,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: _text,
            ),
          ),
          const Spacer(),
          Text(
            lado,
            style: TextStyle(
              fontSize: 12,
              letterSpacing: ladoVerde ? 0 : 0.5,
              fontWeight: FontWeight.w600,
              color: ladoVerde ? _green : _muted,
            ),
          ),
        ],
      );

  InputDecoration _deco({String? hint, IconData? icon, Widget? suffix}) =>
      InputDecoration(
        filled: true,
        fillColor: _fieldColor,
        hintText: hint,
        hintStyle: TextStyle(fontSize: 16, color: _muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 16,
        ),
        prefixIcon: icon == null ? null : Icon(icon, color: _muted),
        suffixIcon: suffix,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
      );

  Widget _passField({
    required TextEditingController controller,
    required bool hide,
    required VoidCallback onToggle,
    required IconData icon,
    String? hint,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: controller,
      obscureText: hide,
      onChanged: onChanged,
      style: TextStyle(fontSize: 16, color: _text),
      decoration: _deco(
        hint: hint,
        icon: icon,
        suffix: IconButton(
          onPressed: onToggle,
          icon: Icon(
            hide ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            color: _muted,
          ),
        ),
      ),
    );
  }

  Widget _secondaryButton({
    required String texto,
    required IconData icono,
    required VoidCallback? onTap,
    bool loading = false,
    double height = 52,
  }) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: _chip,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: _green),
              )
            else
              Icon(icono, size: 22, color: _green),
            const SizedBox(width: 8),
            Text(
              texto,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _green,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _themeTile({
    required bool oscuro,
    required String titulo,
    required String subtitulo,
  }) {
    final selected = _isDark == oscuro;
    return Expanded(
      child: GestureDetector(
        onTap: () => _elegirTema(oscuro),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _fieldColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? _green : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: oscuro ? const Color(0xFF2B2B2B) : Colors.white,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      oscuro ? Icons.dark_mode : Icons.light_mode,
                      size: 20,
                      color: oscuro ? Colors.white : const Color(0xFFE0A100),
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 22,
                    color: selected ? _green : _muted,
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Text(titulo, style: TextStyle(fontSize: 16, color: _text)),
              const SizedBox(height: 2),
              Text(subtitulo, style: TextStyle(fontSize: 12, color: _muted)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _avatar() {
    return Container(
      width: 110,
      height: 110,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFF005A2B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1F8A47), width: 3),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _fotoBase64 != null
                ? Image.memory(
                    base64Decode(_fotoBase64!),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _avatarVacio(),
                  )
                : _avatarVacio(),

            if (_subiendoFoto)
              Container(
                color: Colors.black45,
                child: const Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _avatarVacio() => Container(
    color: const Color(0xFFD5F8D9),
    child: const Icon(Icons.person, size: 64, color: Color(0xFF005A2B)),
  );

  // ───────────────────────── Build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final strength = _strength;
    final correo = _auth.usuarioActual?.email ?? '';

    return Scaffold(
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        shadowColor: Colors.black26,
        toolbarHeight: 64,
        titleSpacing: 20,
        title: Text(
          'Configuración',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: _text,
          ),
        ),
      ),
      body: SafeArea(
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  // ---------- Foto de perfil ----------
                  Center(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        _avatar(),
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: GestureDetector(
                            onTap: _subiendoFoto ? null : _subirFoto,
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: const Color(0xFF005A2B),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.photo_camera_outlined,
                                size: 20,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _chip,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 8, color: _green),
                          const SizedBox(width: 6),
                          Text(
                            _rolLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _green,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'JPG o PNG máx. 5MB. Fotografía\ninstitucional oficial recomendada.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, height: 1.4, color: _muted),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: _subiendoFoto ? null : _subirFoto,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: _chip,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.cloud_upload_outlined,
                                size: 20,
                                color: _green,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Subir nueva foto',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _green,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      TextButton(
                        onPressed: (_fotoBase64 == null || _subiendoFoto)
                            ? null
                            : _eliminarFoto,
                        child: const Text(
                          'Eliminar',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFC4001D),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // ---------- Datos de cuenta ----------
                  _sectionTitle('Datos de Cuenta', 'SIGA ACADÉMICO'),
                  const SizedBox(height: 12),
                  _card(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Nombre de Usuario'),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _nameController,
                          style: TextStyle(fontSize: 16, color: _text),
                          decoration: _deco(
                            icon: Icons.person_outline,
                            suffix: IconButton(
                              onPressed: () =>
                                  setState(() => _nameController.clear()),
                              icon: Icon(Icons.cancel_outlined, color: _muted),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: _label(
                                'Correo Institucional (No modificable)',
                              ),
                            ),
                            Row(
                              children: [
                                Icon(
                                  Icons.verified_outlined,
                                  size: 16,
                                  color: _green,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Verificado',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _green,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          key: ValueKey(correo),
                          initialValue: correo,
                          readOnly: true,
                          style: TextStyle(fontSize: 16, color: _text),
                          decoration: _deco(
                            icon: Icons.mail_outline,
                            suffix: Icon(
                              Icons.lock_outline,
                              size: 20,
                              color: _muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ---------- Seguridad y contraseña ----------
                  _card(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFF8DF0A0),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.shield_outlined,
                                size: 22,
                                color: Color(0xFF005A2B),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Seguridad y Contraseña',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w600,
                                      color: _text,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _auth.tienePassword
                                        ? 'Actualiza periódicamente tu clave de acceso al portal institucional.'
                                        : 'Tu cuenta inicia sesión con Microsoft. La contraseña se administra desde tu cuenta institucional.',
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.35,
                                      color: _muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (_auth.tienePassword) ...[
                          const SizedBox(height: 20),
                          _label('Contraseña actual'),
                          const SizedBox(height: 8),
                          _passField(
                            controller: _currentPassController,
                            hide: _hideCurrent,
                            onToggle: () =>
                                setState(() => _hideCurrent = !_hideCurrent),
                            icon: Icons.lock_outline,
                            hint: 'Ingresa tu contraseña actual',
                          ),
                          const SizedBox(height: 16),
                          _label('Nueva contraseña'),
                          const SizedBox(height: 8),
                          _passField(
                            controller: _newPassController,
                            hide: _hideNew,
                            onToggle: () =>
                                setState(() => _hideNew = !_hideNew),
                            icon: Icons.vpn_key_outlined,
                            hint: 'Ingresa tu nueva contraseña',
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Seguridad:',
                                style: TextStyle(fontSize: 12, color: _muted),
                              ),
                              Text(
                                _strengthLabel,
                                style: TextStyle(fontSize: 12, color: _muted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: List.generate(3, (i) {
                              return Expanded(
                                child: Container(
                                  height: 5,
                                  margin: EdgeInsets.only(left: i == 0 ? 0 : 6),
                                  decoration: BoxDecoration(
                                    color: strength > i ? _okGreen : _chip,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              );
                            }),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              _requisito('Mínimo 8 caracteres', _hasMinLength),
                              const SizedBox(width: 20),
                              _requisito('Alfanumérico', _hasAlphanumeric),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _label('Confirmar nueva contraseña'),
                          const SizedBox(height: 8),
                          _passField(
                            controller: _confirmPassController,
                            hide: _hideConfirm,
                            onToggle: () =>
                                setState(() => _hideConfirm = !_hideConfirm),
                            icon: Icons.password,
                            hint: 'Reescribe tu nueva contraseña',
                          ),
                          const SizedBox(height: 12),
                          _secondaryButton(
                            texto: 'Actualizar Contraseña',
                            icono: Icons.lock_reset,
                            onTap: _cambiarPassword,
                            loading: _cambiandoPass,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ---------- Apariencia ----------
                  _sectionTitle(
                    'Apariencia',
                    'Personalización',
                    ladoVerde: true,
                  ),
                  const SizedBox(height: 12),
                  _card(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Tema de la Aplicación'),
                        const SizedBox(height: 6),
                        Text(
                          'Selecciona el modo visual para tus consultas de aula y notas.',
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.4,
                            color: _muted,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _themeTile(
                              oscuro: false,
                              titulo: 'Modo Claro',
                              subtitulo: 'Predeterminado',
                            ),
                            const SizedBox(width: 12),
                            _themeTile(
                              oscuro: true,
                              titulo: 'Modo Oscuro',
                              subtitulo: 'Alto descanso visual',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ---------- Marcación de asistencia ----------
                  _card(
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: _chip,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(
                            Icons.how_to_reg_outlined,
                            size: 20,
                            color: _green,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Marcación de Asistencia',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: _text,
                                ),
                              ),
                              Text(
                                'Recordatorios para firma de lista en cada sesión.',
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.35,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Switch(
                          value: _reminders,
                          onChanged: (v) => setState(() => _reminders = v),
                          activeColor: Colors.white,
                          activeTrackColor: const Color(0xFF005A2B),
                          inactiveThumbColor: Colors.white,
                          inactiveTrackColor: _dark
                              ? const Color(0xFF3A423C)
                              : const Color(0xFFC9CEC6),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  // ---------- Guardar / descartar ----------
                  GestureDetector(
                    onTap: _guardando ? null : _guardar,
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
                          if (_guardando)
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
                            'Guardar Cambios',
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
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      onPressed: _descartar,
                      child: Text(
                        'Descartar cambios',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: _muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _requisito(String texto, bool ok) => Row(
    children: [
      Icon(
        ok ? Icons.check_circle : Icons.radio_button_unchecked,
        size: 18,
        color: ok ? _okGreen : _muted,
      ),
      const SizedBox(width: 6),
      Text(texto, style: TextStyle(fontSize: 12, color: _muted)),
    ],
  );
}
