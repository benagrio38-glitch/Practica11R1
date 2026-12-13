import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recuparty/estado.dart';
import 'package:recuparty/lector_acceso.dart';
import 'package:recuparty/modelos.dart';
import 'package:recuparty/pantallas/boletos_vendidos_page.dart';
import 'package:recuparty/pantallas/escaner_acceso_page.dart';

// Pruebas de la funcionalidad nueva: escanear el QR del boleto en la entrada.
// Los nombres E1..E6 son los escenarios del documento de pruebas.
void main() {
  final hoy = DateTime(2026, 11, 24, 12);
  late AppState app;
  late Usuario org, inv;
  late Party fiesta;
  late DateTime ahora;
  late LectorAcceso lector;

  setUp(() {
    app = AppState(reloj: () => hoy);
    org = app.repo.usuarios.firstWhere((u) => u.correo == 'organizador@recuparty.com');
    inv = app.repo.usuarios.firstWhere((u) => u.correo == 'invitado@recuparty.com');
    app.actual = org;
    fiesta = app.party(1)!;
    ahora = hoy;
    lector = LectorAcceso(app, fiesta, reloj: () => ahora);
  });

  Boleto boletoValido() => app.repo.boletos.firstWhere(
      (b) => b.partyId == fiesta.idParty && b.estado == EstadoBoleto.valido);

  group('Sacar el código del QR', () {
    test('acepta el código solo o dentro de otro texto', () {
      expect(extraerCodigoBoleto('RP-7K3Q-9XWD'), 'RP-7K3Q-9XWD');
      expect(extraerCodigoBoleto('  rp-7k3q-9xwd \n'), 'RP-7K3Q-9XWD');
      expect(extraerCodigoBoleto('Boleto RecuParty: RP-AB23-CD45'), 'RP-AB23-CD45');
    });

    test('regresa null si el QR no es de un boleto', () {
      expect(extraerCodigoBoleto('https://www.google.com'), isNull);
      expect(extraerCodigoBoleto('RP-123'), isNull);
      expect(extraerCodigoBoleto(''), isNull);
    });
  });

  group('Escenarios de prueba del escáner', () {
    test('E1: un boleto válido entra y queda marcado con la hora', () {
      final b = boletoValido();
      final l = lector.procesar(b.codigoAcceso)!;
      expect(l.aceptada, isTrue);
      expect(l.asistente, b.asistente);
      expect(b.estado, EstadoBoleto.usado);
      expect(b.usadoEn, hoy);
      expect(lector.aceptadas, 1);
    });

    test('E2: el mismo boleto escaneado otra vez ya no entra', () {
      final b = boletoValido();
      lector.procesar(b.codigoAcceso);
      ahora = hoy.add(const Duration(minutes: 5));
      final l = lector.procesar(b.codigoAcceso)!;
      expect(l.aceptada, isFalse);
      expect(l.mensaje, 'Ese boleto ya se usó');
      expect(l.asistente, b.asistente);
      expect(lector.rechazadas, 1);
    });

    test('E3: un QR que no es boleto se rechaza sin tocar los boletos', () {
      final antes = app.repo.boletos.map((b) => b.estado).toList();
      final l = lector.procesar('https://www.google.com')!;
      expect(l.aceptada, isFalse);
      expect(l.mensaje, 'Ese QR no es un boleto de RecuParty');
      expect(app.repo.boletos.map((b) => b.estado).toList(), antes);
    });

    test('E4: un boleto de otra fiesta no entra', () {
      final otro = app.repo.boletos.firstWhere((b) => b.partyId != fiesta.idParty);
      final l = lector.procesar(otro.codigoAcceso)!;
      expect(l.aceptada, isFalse);
      expect(l.mensaje, 'El código no pertenece a esta fiesta');
      expect(otro.estado, isNot(EstadoBoleto.usado));
    });

    test('E5: un boleto cancelado no entra', () {
      final b = boletoValido();
      final comprador = app.repo.usuarios.firstWhere((u) => u.idUsuario == b.compradorId);
      app.boletos.cancelarBoleto(comprador, b);
      final l = lector.procesar(b.codigoAcceso)!;
      expect(l.aceptada, isFalse);
      expect(l.mensaje, 'Ese boleto está cancelado');
    });

    test('E6: la cámara lee el mismo QR muchas veces y solo cuenta una', () {
      final b = boletoValido();
      expect(lector.procesar(b.codigoAcceso), isNotNull);
      ahora = hoy.add(const Duration(seconds: 1));
      expect(lector.procesar(b.codigoAcceso), isNull);
      expect(lector.bitacora.length, 1);
      expect(lector.rechazadas, 0);
    });

    test('solo el organizador de la fiesta puede escanear', () {
      app.actual = inv;
      final l = lector.procesar(boletoValido().codigoAcceso)!;
      expect(l.aceptada, isFalse);
      expect(l.mensaje, 'Solo el organizador valida la entrada');
    });

    test('la entrada que se escaneó se guarda en el estado de la app', () {
      final b = boletoValido();
      lector.procesar(b.codigoAcceso);
      // Otro lector (por ejemplo, otra vez que se abre la pantalla) ya lo ve usado.
      final otroLector = LectorAcceso(app, fiesta, reloj: () => ahora);
      expect(otroLector.procesar(b.codigoAcceso)!.aceptada, isFalse);
    });
  });

  group('Pantallas', () {
    Future<void> abrir(WidgetTester tester, Widget pantalla) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AppScope(
        estado: app,
        child: MaterialApp(home: pantalla),
      ));
      await tester.pumpAndSettle();
    }

    // Cámara de mentira: dos botones que "leen" un QR.
    ConstructorCamara camaraFalsa(String codigo) => (context, alLeer) => Column(
          children: [
            TextButton(
                onPressed: () => alLeer(codigo), child: const Text('leer boleto')),
            TextButton(
                onPressed: () => alLeer('hola'), child: const Text('leer otro QR')),
          ],
        );

    testWidgets('el escáner muestra verde al entrar y rojo al repetir',
        (tester) async {
      final b = boletoValido();
      await abrir(tester,
          EscanerAccesoPage(partyId: 1, camara: camaraFalsa(b.codigoAcceso)));
      expect(find.text('Esperando un boleto'), findsOneWidget);

      await tester.tap(find.text('leer boleto'));
      await tester.pump();
      expect(find.text('PUEDE ENTRAR'), findsOneWidget);
      expect(find.textContaining(b.asistente), findsWidgets);

      await tester.tap(find.text('leer otro QR'));
      await tester.pump();
      expect(find.text('NO PUEDE ENTRAR'), findsOneWidget);
      expect(find.textContaining('no es un boleto de RecuParty'), findsWidgets);
      expect(find.text('Bitácora (2)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Boletos vendidos tiene el botón para escanear', (tester) async {
      await abrir(tester, const BoletosVendidosPage(partyId: 1));
      expect(find.byKey(const Key('abrir-escaner')), findsOneWidget);
      expect(find.text('Escanear QR con la cámara'), findsOneWidget);
    });
  });
}
