import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recuparty/estado.dart';
import 'package:recuparty/modelos.dart';
import 'package:recuparty/pantallas/boletos_vendidos_page.dart';
import 'package:recuparty/pantallas/detalle_fiesta_page.dart';
import 'package:recuparty/pantallas/formulario_party.dart';
import 'package:recuparty/pantallas/formulario_servicio.dart';
import 'package:recuparty/pantallas/invitado_page.dart';
import 'package:recuparty/pantallas/login_page.dart';
import 'package:recuparty/pantallas/organizador_page.dart';
import 'package:recuparty/pantallas/perfil_page.dart';
import 'package:recuparty/pantallas/presupuesto_page.dart';
import 'package:recuparty/pantallas/proveedor_page.dart';
import 'package:recuparty/pantallas/recuperar_page.dart';
import 'package:recuparty/pantallas/registro_page.dart';
import 'package:recuparty/pantallas/servicios_pages.dart';
import 'package:recuparty/pantallas/solicitudes_pages.dart';
import 'package:recuparty/pantallas/splash_page.dart';

// Abre todas las pantallas en un celular chico, uno normal y con letra grande,
// y las recorre hasta abajo: cualquier excepción o desborde truena la prueba.
void main() {
  const o = 'organizador@recuparty.com';
  const i = 'invitado@recuparty.com';
  const v = 'proveedor@recuparty.com';
  Boleto boleto(AppState a) => a.repo.boletos.first;

  final pantallas = <String, (String?, Widget Function(AppState))>{
    'splash': (null, (_) => const SplashPage()),
    'login': (null, (_) => const LoginPage()),
    'registro': (null, (_) => const RegistroPage()),
    'recuperar': (null, (_) => const RecuperarPage()),
    'dashboard organizador': (o, (_) => const DashboardOrganizador()),
    'mis fiestas': (o, (_) => const Scaffold(body: MisFiestas())),
    'boletos organizador': (o, (_) => const Scaffold(body: BoletosOrganizador())),
    'servicios organizador':
        (o, (_) => const Scaffold(body: ServiciosOrganizador())),
    'presupuestos': (o, (_) => const Scaffold(body: PresupuestoOrganizador())),
    'nueva fiesta': (o, (_) => const FormularioParty()),
    'editar fiesta': (o, (a) => FormularioParty(party: a.party(1))),
    'detalle fiesta': (o, (_) => const DetalleFiestaPage(partyId: 1)),
    'detalle borrador': (o, (_) => const DetalleFiestaPage(partyId: 3)),
    'boletos vendidos': (o, (_) => const BoletosVendidosPage(partyId: 1)),
    'presupuesto': (o, (_) => const PresupuestoPage(partyId: 1)),
    'detalle servicio': (o, (_) => const DetalleServicioPage(servicioId: 1)),
    'solicitar servicio':
        (o, (_) => const SolicitarServicioPage(servicioId: 3)),
    'mis solicitudes':
        (o, (_) => const Scaffold(body: ListaSolicitudes(comoProveedor: false))),
    'solicitud cotizada (org)':
        (o, (_) => const DetalleSolicitudPage(solicitudId: 51)),
    'perfil organizador': (o, (_) => const PerfilPage()),
    'dashboard invitado': (i, (_) => const DashboardInvitado()),
    'detalle público': (i, (_) => const DetalleFiestaPublica(partyId: 2)),
    'compra': (i, (_) => const CompraBoletosPage(partyId: 2)),
    'mis boletos': (i, (_) => const Scaffold(body: MisBoletos())),
    'detalle boleto': (i, (a) => DetalleBoletoPage(boleto: boleto(a))),
    'perfil invitado': (i, (_) => const PerfilPage()),
    'dashboard proveedor': (v, (_) => const DashboardProveedor()),
    'mis servicios': (v, (_) => const Scaffold(body: MisServicios())),
    'nuevo servicio': (v, (_) => const FormularioServicio()),
    'editar servicio': (v, (a) => FormularioServicio(servicio: a.servicio(4))),
    'solicitudes proveedor':
        (v, (_) => const Scaffold(body: ListaSolicitudes(comoProveedor: true))),
    'solicitud pendiente (prov)':
        (v, (_) => const DetalleSolicitudPage(solicitudId: 52)),
    'cotizar': (v, (_) => const ResponderSolicitudPage(solicitudId: 52)),
    'perfil proveedor': (v, (_) => const PerfilPage()),
  };

  late AppState app;
  Future<void> abrir(WidgetTester t, Size tam, double letra, String? como,
      Widget Function(AppState) crear) async {
    t.view.physicalSize = tam;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    app = AppState(reloj: () => DateTime(2026, 11, 24, 12));
    if (como != null) {
      app.actual = app.repo.usuarios.firstWhere((u) => u.correo == como);
    }
    await t.pumpWidget(AppScope(
      estado: app,
      child: MaterialApp(
        theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFFE91E63),
                brightness: Brightness.dark)),
        builder: (c, h) => MediaQuery(
            data: MediaQuery.of(c)
                .copyWith(textScaler: TextScaler.linear(letra)),
            child: h!),
        home: crear(app),
      ),
    ));
    await t.pump(const Duration(milliseconds: 400));
  }

  for (final (nombre, tam, letra) in [
    ('320x640', const Size(320, 640), 1.0),
    ('412x915', const Size(412, 915), 1.0),
    ('360x740 letra 1.3', const Size(360, 740), 1.3),
    ('1280x800', const Size(1280, 800), 1.0),
  ]) {
    group(nombre, () {
      pantallas.forEach((id, d) {
        testWidgets(id, (t) async {
          await abrir(t, tam, letra, d.$1, d.$2);
          final nav = find.byType(NavigationDestination);
          final pestanas = nav.evaluate().length;
          for (var n = 0; n < (pestanas == 0 ? 1 : pestanas); n++) {
            if (pestanas > 0) await t.tap(nav.at(n));
            await t.pump(const Duration(milliseconds: 400));
            final lista = find.byWidgetPredicate((w) =>
                w is Scrollable && w.axisDirection == AxisDirection.down);
            for (var k = 0; k < 8 && lista.hitTestable().evaluate().isNotEmpty; k++) {
              await t.drag(lista.hitTestable().first, const Offset(0, -400),
                  warnIfMissed: false);
              await t.pump(const Duration(milliseconds: 100));
            }
          }
          expect(t.takeException(), isNull);
          await t.pump(const Duration(seconds: 5)); // temporizador del splash
        });
      });
    });
  }

  const cel = Size(412, 915);

  testWidgets('editar una fiesta pasada abre el calendario sin tronar',
      (t) async {
    await abrir(t, cel, 1, o, (a) {
      a.party(3)!.fechaHoraInicio = DateTime(2026, 10, 1, 20);
      return FormularioParty(party: a.party(3));
    });
    await t.tap(find.widgetWithText(TextFormField, 'Fecha'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byType(DatePickerDialog), findsOneWidget);
  });

  testWidgets('cerrar el calendario conserva el filtro de fecha', (t) async {
    await abrir(t, cel, 1, i, (_) => const Scaffold(body: ExplorarFiestas()));
    Finder chip() => find.byType(InputChip);
    await t.tap(chip());
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(find.text('Desde 24 nov 2026'), findsOneWidget);
    await t.tap(find.text('Desde 24 nov 2026'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('Desde 24 nov 2026'), findsOneWidget);
  });

  testWidgets('el proveedor acepta la solicitud desde su detalle', (t) async {
    await abrir(
        t, cel, 1, v, (_) => const DetalleSolicitudPage(solicitudId: 52));
    final boton = find.text('Aceptar a precio de lista');
    await t.ensureVisible(boton);
    await t.tap(boton);
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Aceptar'));
    await t.pumpAndSettle();
    expect(app.repo.solicitud(52)!.estado, EstadoSolicitud.cotizada);
  });

  testWidgets('el formulario guarda la imagen elegida', (t) async {
    await abrir(
        t, cel, 1, v, (a) => FormularioServicio(servicio: a.servicio(3)));
    final img = find.byKey(const ValueKey('assets/images/salon_luna.jpg'));
    await t.ensureVisible(img);
    await t.tap(img);
    await t.pump();
    await t.ensureVisible(find.text('Guardar cambios'));
    await t.tap(find.text('Guardar cambios'));
    await t.pump();
    expect(app.servicio(3)!.imagen, 'assets/images/salon_luna.jpg');
  });

  testWidgets('el perfil abierto dos veces no regresa datos viejos',
      (t) async {
    await abrir(t, cel, 1, i, (_) => const Scaffold(body: PerfilPage(comoPestana: true)));
    app.hacer(() => app.cuentas.actualizarPerfil(app.yo,
        nombre: 'Nombre Nuevo', correo: app.yo.correo));
    await t.pump();
    expect(find.widgetWithText(TextFormField, 'Nombre Nuevo'), findsOneWidget);
  });

  testWidgets('cerrar sesión y cambiar el tamaño no truena', (t) async {
    await abrir(t, cel, 1, i, (_) => const DashboardInvitado());
    await t.tap(find.byTooltip('Cerrar sesión'));
    await t.pump(const Duration(milliseconds: 60));
    t.view.physicalSize = const Size(500, 800);
    app.hacer(() {});
    await t.pump();
    expect(t.takeException(), isNull);
    await t.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
  });
}
