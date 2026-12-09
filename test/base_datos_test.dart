import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recuparty/base_datos.dart';
import 'package:recuparty/estado.dart';
import 'package:recuparty/modelos.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Pruebas de la base de datos SQLite. En la computadora se usa sqflite_ffi
// con un archivo temporal; en el celular la app usa sqflite normal.
void main() {
  sqfliteFfiInit();
  final hoy = DateTime(2026, 12, 7, 12);
  late Directory dir;
  late String ruta;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('recuparty_bd');
    ruta = '${dir.path}${Platform.pathSeparator}recuparty.db';
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<BaseDatos> abrir() =>
      BaseDatos.abrir(fabrica: databaseFactoryFfi, ruta: ruta);

  test('la primera vez guarda los datos de ejemplo en las tablas', () async {
    final bd = await abrir();
    final app = await AppState.conBaseDatos(bd, reloj: () => hoy);
    Future<int> n(String t) async =>
        (await bd.db.rawQuery('SELECT COUNT(*) AS n FROM $t')).first['n']
            as int;

    expect(await n('usuarios'), app.repo.usuarios.length);
    expect(await n('parties'), 3);
    expect(await n('servicios'), 4);
    expect(await n('boletos'), 20);
    expect(await n('solicitudes'), 3);
    expect(await n('cotizaciones'), 2);
    expect(await n('gastos'), 2);
    await bd.cerrar();
  });

  test('lo que se hace en la app sigue ahí al volver a abrirla', () async {
    var bd = await abrir();
    var app = await AppState.conBaseDatos(bd, reloj: () => hoy);

    // Registro de una cuenta nueva y compra de 2 boletos.
    expect(
        app.registrar('Oscar Prueba', 'oscar@recuparty.com', 'clave123',
            Rol.invitado),
        isNull);
    final fiesta = app.repo.party(1)!;
    expect(
        app.hacer(() => app.boletos.comprar(
            app.yo, fiesta, ['Oscar Prueba', 'Amigo'],
            terminacionTarjeta: '4242')),
        isNull);
    final boletosAntes = app.repo.boletos.length;
    await app.guardar();
    await bd.cerrar();

    // Se "cierra la app" y se vuelve a abrir con la misma base.
    bd = await abrir();
    app = await AppState.conBaseDatos(bd, reloj: () => hoy);
    expect(app.repo.boletos.length, boletosAntes);
    expect(app.iniciarSesion('oscar@recuparty.com', 'clave123'), isNull);
    expect(app.misBoletos.map((b) => b.asistente),
        containsAll(['Oscar Prueba', 'Amigo']));

    // Las cotizaciones y el dinero se leen igual que como se guardaron.
    final s = app.repo.solicitud(50)!;
    expect(s.estado, EstadoSolicitud.aceptada);
    expect(s.cotizaciones.single.precio, const Dinero(350000));
    expect(app.repo.party(1)!.lugar.latitud, 21.157);

    // Los ids nuevos no chocan con los que ya estaban guardados.
    final idsViejos = app.repo.boletos.map((b) => b.idBoleto).toSet();
    expect(idsViejos.contains(app.repo.nuevoId()), isFalse);
    await bd.cerrar();
  });
}
