import 'package:flutter/material.dart';

import '../screens/asignaturas.dart';
import '../screens/crear_asignatura.dart';
import '../screens/historial_estudiante.dart';
import '../screens/home.dart';
import '../screens/recuperar_contrasenia.dart';
import '../screens/registro.dart';
import '../screens/perfil.dart';
import '../screens/configuracion.dart';
import '../screens/ver_asignaturas_prof.dart';
import '../screens/detalle_asignaturaes.dart';
import '../screens/detalle_asignatura.dart';
import '../screens/detalle_estudiante.dart';
import '../screens/historial_asignaturas.dart';
import '../screens/asignaturas_inscritas.dart';
import '../services/auth_gate.dart'; // agrégalo con los demás imports

Map<String, WidgetBuilder> getAplicationRouter() {
  return <String, WidgetBuilder>{
    "/": (BuildContext context) => const AuthGate(),
    "registro": (BuildContext context) => RegistroScreen(),
    "recuperar_contrasenia": (BuildContext context) =>
        RecuperarContraseniaScreen(),
    "home": (BuildContext context) => HomeScreen(),
    "perfil": (BuildContext context) => PerfilScreen(),
    "configuracion": (BuildContext context) => ConfiguracionScreen(),
    "crear_asignatura": (BuildContext context) => CrearAsignaturaScreen(),
    "ver_asignaturas_prof": (BuildContext context) =>
        VerAsignaturasProfScreen(),
    "estudianteDetalle": (BuildContext context) =>
        EstudianteDetalleAsignaturaScreen(),
    "docenteDetalle": (BuildContext context) =>
        DocenteDetalleAsignaturaScreen(),
    "estudianteDetalleHistorico": (BuildContext context) =>
        EstudianteDetalleHistoricoScreen(),
    "docenteHistorial": (BuildContext context) => DocenteHistorialScreen(),
    "asignaturasEstudiante": (BuildContext context) =>
        EstudianteMisAsignaturasScreen(),
    "historialEstudiante": (BuildContext context) =>
        EstudianteHistorialScreen(),
    "docenteAsignatura": (BuildContext context) => DocenteAsignaturaScreen(),
  };
}
