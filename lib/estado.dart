import 'package:flutter/material.dart';

import 'base_datos.dart';
import 'modelos.dart';
import 'repositorio.dart';
import 'seguridad.dart';
import 'servicios_app.dart';

// Manejo de estado: una clase ChangeNotifier que reúne el repositorio y los
// servicios de aplicación. Cuando algo cambia se llama notifyListeners() y las
// pantallas que dependen de AppScope se redibujan solas. Como el objeto vive
// arriba de todas las pantallas, la sesión y los datos no se pierden al navegar.
class AppState extends ChangeNotifier {
  AppState({
    Reloj? reloj,
    Seguridad? seguridad,
    bool conEjemplo = true,
    this.bd,
  })  : reloj = reloj ?? DateTime.now,
        seguridad = seguridad ?? Seguridad(),
        repo = Repositorio() {
    cuentas = ServicioCuentas(repo, this.seguridad, this.reloj);
    fiestas = ServicioFiestas(repo, this.reloj);
    boletos = ServicioBoletos(repo, this.seguridad, this.reloj);
    catalogo = ServicioCatalogo(repo);
    solicitudes = ServicioSolicitudes(repo, this.reloj);
    presupuesto = ServicioPresupuesto(repo, boletos, this.reloj);
    if (conEjemplo) repo.cargarEjemplo(this.seguridad, this.reloj());
  }

  /// Crea el estado con la base de datos SQLite: si ya hay datos guardados
  /// los carga; si es la primera vez, guarda los datos de ejemplo.
  static Future<AppState> conBaseDatos(BaseDatos bd, {Reloj? reloj}) async {
    final app = AppState(reloj: reloj, conEjemplo: false, bd: bd);
    if (await bd.tieneDatos()) {
      await bd.cargar(app.repo);
    } else {
      app.repo.cargarEjemplo(app.seguridad, app.reloj());
      await bd.guardar(app.repo);
    }
    return app;
  }

  final Reloj reloj;
  final Seguridad seguridad;
  final Repositorio repo;

  /// Base de datos local. Es null en las pruebas y en web (solo memoria).
  final BaseDatos? bd;
  Future<void> _guardando = Future.value();

  /// Guarda el repositorio en la base, uno tras otro para no encimarse.
  Future<void> guardar() {
    final bd = this.bd;
    if (bd == null) return _guardando;
    _guardando = _guardando
        .then((_) => bd.guardar(repo))
        .catchError((Object e) => debugPrint('No se pudo guardar: $e'));
    return _guardando;
  }
  late final ServicioCuentas cuentas;
  late final ServicioFiestas fiestas;
  late final ServicioBoletos boletos;
  late final ServicioCatalogo catalogo;
  late final ServicioSolicitudes solicitudes;
  late final ServicioPresupuesto presupuesto;

  // Sesión activa (el splash la revisa para saber a dónde mandar).
  Usuario? _actual;
  Usuario? _ultimo;
  Usuario? get actual => _actual;
  set actual(Usuario? u) {
    _actual = u;
    if (u != null) _ultimo = u;
  }

  /// Ejecuta una operación de los servicios. Si una regla no se cumple
  /// regresa el mensaje de error; si todo sale bien redibuja y regresa null.
  String? hacer(void Function() operacion) {
    try {
      operacion();
    } on ErrorRegla catch (e) {
      return e.mensaje;
    }
    guardar();
    notifyListeners();
    return null;
  }

  // ---------- Sesión ----------

  String? iniciarSesion(String correo, String clave) =>
      hacer(() => actual = cuentas.iniciarSesion(correo, clave));

  String? registrar(String nombre, String correo, String clave, Rol rol) =>
      hacer(() => actual = cuentas.registrar(
          nombre: nombre, correo: correo, clave: clave, rol: rol));

  // No avisa a los listeners a propósito: la pantalla se cierra justo después.
  void cerrarSesion() {
    actual = null;
  }

  // ---------- Consultas que usan varias pantallas ----------

  // Al cerrar sesión la pantalla anterior sigue un momento en la animación;
  // por eso se conserva el último usuario.
  Usuario get yo => _actual ?? _ultimo!;

  Party? party(int id) {
    fiestas.finalizarVencidas();
    return repo.party(id);
  }

  Servicio? servicio(int id) => repo.servicio(id);
  Usuario? usuario(int id) => repo.usuario(id);

  List<Boleto> get misBoletos =>
      repo.boletos.where((b) => b.compradorId == yo.idUsuario).toList();
}

// Reparte el AppState a todas las pantallas.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({
    super.key,
    required AppState estado,
    required super.child,
  }) : super(notifier: estado);

  // Con este se redibuja la pantalla cuando el estado cambia.
  static AppState of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  }

  // Con este solo se lee el estado (para botones y eventos).
  static AppState leer(BuildContext context) {
    return context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
  }
}
