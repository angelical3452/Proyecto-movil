import 'dart:convert';
import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';

class EstudianteExcel {
  final String correo;
  final String nombre;
  const EstudianteExcel(this.correo, this.nombre);
}

class ResultadoLectura {
  final List<EstudianteExcel> validos;
  final int sinCorreoValido;
  final int duplicados;
  const ResultadoLectura(this.validos, this.sinCorreoValido, this.duplicados);
}

class ListaEstudiantesException implements Exception {
  final String mensaje;
  const ListaEstudiantesException(this.mensaje);
  @override
  String toString() => mensaje;
}

/// Lee un .xlsx o .csv con la lista de estudiantes.
/// Detecta solo las columnas por su encabezado: busca "MAIL"/"CORREO"
/// (prefiere la que diga "INST") y "NOMBRECOMPLETO"/"NOMBRE".
/// Si no hay encabezado, usa la columna que más correos contenga.
class ListaEstudiantesParser {
  static const dominio = '@udla.edu.co';
  static final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  static ResultadoLectura leer(String nombreArchivo, Uint8List bytes) {
    final filas = _filas(nombreArchivo, bytes);
    if (filas.isEmpty) {
      throw const ListaEstudiantesException('El archivo está vacío');
    }

    int filaEncabezado = -1;
    int colMail = -1;
    int colNombre = -1;

    // 1. Buscar encabezado en las primeras 10 filas
    for (var i = 0; i < filas.length && i < 10; i++) {
      final n = filas[i].map(_norm).toList();
      final mailCols = <int>[
        for (var c = 0; c < n.length; c++)
          if (n[c].contains('mail') || n[c].contains('correo')) c,
      ];
      if (mailCols.isEmpty) continue;

      filaEncabezado = i;
      colMail = mailCols.firstWhere(
        (c) => n[c].contains('inst'),
        orElse: () => mailCols.first,
      );
      colNombre = n.indexWhere((c) => c.contains('nombrecompleto'));
      if (colNombre == -1)
        colNombre = n.indexWhere((c) => c.contains('nombre'));
      break;
    }

    // 2. Sin encabezado: la columna con más "@"
    if (colMail == -1) {
      final conteo = <int, int>{};
      for (final f in filas) {
        for (var c = 0; c < f.length; c++) {
          if (f[c].contains('@')) conteo[c] = (conteo[c] ?? 0) + 1;
        }
      }
      if (conteo.isEmpty) {
        throw const ListaEstudiantesException(
          'No se encontró ninguna columna con correos',
        );
      }
      colMail = conteo.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    }

    final vistos = <String>{};
    final validos = <EstudianteExcel>[];
    var sinCorreo = 0;
    var duplicados = 0;

    for (var i = filaEncabezado + 1; i < filas.length; i++) {
      final f = filas[i];
      if (f.every((c) => c.isEmpty)) continue;

      final correo = (colMail < f.length ? f[colMail] : '')
          .trim()
          .toLowerCase();
      if (!_emailRe.hasMatch(correo) || !correo.endsWith(dominio)) {
        sinCorreo++;
        continue;
      }
      if (!vistos.add(correo)) {
        duplicados++;
        continue;
      }

      var nombre = (colNombre != -1 && colNombre < f.length)
          ? f[colNombre]
          : '';
      nombre = nombre.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (nombre.isEmpty) nombre = correo.split('@').first;

      validos.add(EstudianteExcel(correo, nombre));
    }

    if (validos.isEmpty) {
      throw const ListaEstudiantesException(
        'No se encontró ningún correo $dominio válido en el archivo',
      );
    }
    return ResultadoLectura(validos, sinCorreo, duplicados);
  }

  // ───────────────────────── internos ─────────────────────────

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static List<List<String>> _filas(String nombreArchivo, Uint8List bytes) {
    final ext = nombreArchivo.toLowerCase().split('.').last;

    // 1. Procesar archivos CSV
    if (ext == 'csv') {
      final texto = utf8.decode(bytes, allowMalformed: true);

      final lineas = texto
          .replaceAll('\r\n', '\n')
          .replaceAll('\r', '\n')
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .toList();

      if (lineas.isEmpty) return [];

      final sep = lineas.first.contains(';') ? ';' : ',';

      return lineas
          .map(
            (l) =>
                l.split(sep).map((c) => c.trim().replaceAll('"', '')).toList(),
          )
          .toList();
    }

    // 2. Procesar archivos XLS y XLSX
    if (ext == 'xls' || ext == 'xlsx') {
      try {
        final excel = Excel.decodeBytes(bytes);

        if (excel.tables.isEmpty) return [];

        final hoja = excel.tables.values.first;

        return hoja.rows
            .map(
              (r) => r.map((c) => c?.value?.toString().trim() ?? '').toList(),
            )
            .toList();
      } catch (_) {
        throw const ListaEstudiantesException(
          'No se pudo leer el archivo. Verifica que sea un .xls o .xlsx válido.',
        );
      }
    }

    throw const ListaEstudiantesException(
      'Formato no compatible. Selecciona un archivo .xls, .xlsx o .csv.',
    );
  }
}
