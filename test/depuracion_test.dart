import 'package:flutter_test/flutter_test.dart';
import 'package:recuparty/estado.dart';
import 'package:recuparty/modelos.dart';
import 'package:recuparty/servicios_app.dart';
import 'package:recuparty/widgets_comunes.dart';

// Pruebas de los errores que se encontraron en la depuración.
void main() {
  late DateTime ahora;
  late AppState app;
  late Usuario org, inv, prov;

  setUp(() {
    ahora = DateTime(2026, 11, 24, 12);
    app = AppState(reloj: () => ahora);
    Usuario u(String c) => app.repo.usuarios.firstWhere((u) => u.correo == c);
    org = u('organizador@recuparty.com');
    inv = u('invitado@recuparty.com');
    prov = u('proveedor@recuparty.com');
  });

  Matcher falla() => throwsA(isA<ErrorRegla>());

  DatosParty datos(Party p, {DateTime? inicio}) => DatosParty(
        nombre: p.nombre,
        descripcion: p.descripcion,
        inicio: inicio ?? p.fechaHoraInicio,
        fin: (inicio ?? p.fechaHoraInicio).add(const Duration(hours: 4)),
        lugar: p.lugar,
        invitadosEsperados: p.invitadosEsperados,
        aforoMaximo: p.aforoMaximo,
        presupuesto: p.presupuesto,
        precioBoleto: p.precioBoleto,
        edadMinima: 18,
      );

  group('Reembolsos', () {
    test('cancelar un boleto reembolsa y al final cancela la compra', () {
      final p = app.party(2)!;
      final c = app.boletos
          .comprar(inv, p, ['A', 'B'], terminacionTarjeta: '4242');
      final bs = app.boletos.boletosDeCompra(c);
      final pago = app.repo.pagos.firstWhere((x) => x.compraId == c.idCompra);
      app.boletos.cancelarBoleto(inv, bs[0]);
      expect(app.boletos.reembolsadoDe(c), p.precioBoleto);
      expect(pago.estado, EstadoPago.reembolsoParcial);
      expect(c.estado, EstadoCompra.pagada);
      app.boletos.cancelarBoleto(inv, bs[1]);
      expect(pago.estado, EstadoPago.reembolsado);
      expect(c.estado, EstadoCompra.cancelada);
    });

    test('cancelar la fiesta no reembolsa dos veces', () {
      final p = app.party(2)!;
      final c = app.boletos
          .comprar(inv, p, ['A', 'B'], terminacionTarjeta: '4242');
      app.boletos.cancelarBoleto(inv, app.boletos.boletosDeCompra(c).first);
      app.fiestas.cancelar(org, p);
      expect(app.boletos.reembolsadoDe(c), c.total);
    });
  });

  group('Fechas', () {
    test('no se crea ni se mueve una fiesta al pasado', () {
      final p = app.party(1)!;
      final pasado = ahora.subtract(const Duration(hours: 1));
      expect(() => app.fiestas.crear(org, datos(p, inicio: pasado)), falla());
      expect(() => app.fiestas.editar(org, p, datos(p, inicio: pasado), 18),
          falla());
    });

    test('al empezar se cierra la venta y al terminar queda finalizada', () {
      final p = app.party(2)!;
      final cod = app.repo.boletos.firstWhere((b) => b.partyId == 2).codigoAcceso;
      ahora = p.fechaHoraInicio.add(const Duration(minutes: 1));
      expect(
          () => app.boletos.comprar(inv, p, ['A'], terminacionTarjeta: '1111'),
          falla());
      expect(() => app.fiestas.cancelar(org, p), falla());
      expect(
          () => app.solicitudes.solicitar(org, p, app.servicio(3)!,
              mensaje: 'x', fechaRequerida: ahora),
          falla());
      expect(() => app.solicitudes.cotizar(prov, app.repo.solicitud(52)!,
          const Dinero(100), 'x'), falla());
      app.boletos.validarEntrada(org, p, cod); // ya hay acceso
      ahora = p.fechaHoraFin;
      expect(app.party(2)!.estado, EstadoParty.finalizada);
      expect(() => app.boletos.validarEntrada(org, p, cod), falla());
    });
  });

  group('Proveedor', () {
    test('acepta a precio de lista y el organizador confirma', () {
      final s = app.repo.solicitud(52)!;
      expect(() => app.solicitudes.aceptarComoProveedor(org, s), falla());
      app.solicitudes.aceptarComoProveedor(prov, s);
      expect(s.estado, EstadoSolicitud.cotizada);
      expect(s.cotizacionVigente!.precio, app.servicio(2)!.precio);
      app.solicitudes.aceptarCotizacion(org, s);
      expect(s.estado, EstadoSolicitud.aceptada);
    });

    test('si cobra por hora o persona multiplica la cantidad', () {
      final p = app.party(2)!;
      final s = app.solicitudes.solicitar(org, p, app.servicio(4)!,
          mensaje: 'x', fechaRequerida: p.fechaHoraInicio);
      app.solicitudes.aceptarComoProveedor(prov, s, cantidad: 40);
      expect(s.cotizacionVigente!.precio, const Dinero(8500 * 40));
    });

    test('elige y cambia la imagen del servicio', () {
      DatosServicio d(String? img) => DatosServicio(
          nombre: 'DJ X',
          tipo: TipoServicio.dj,
          precio: const Dinero(1000),
          unidad: UnidadPrecio.porHora,
          descripcion: 'x',
          zona: 'DH',
          disponible: true,
          imagen: img);
      final s = app.catalogo.publicar(prov, d(null));
      expect(s.imagen, TipoServicio.dj.imagen);
      app.catalogo.editar(prov, s, d(imagenesServicio.first));
      expect(s.imagen, imagenesServicio.first);
    });
  });

  group('Eliminar cuenta', () {
    test('proveedor: se borran sus datos y sus servicios salen', () {
      app.cuentas.solicitarEliminacion(prov, '123456');
      expect(prov.nombre, 'Cuenta eliminada');
      expect(prov.nombreNegocio, isNull);
      expect(app.catalogo.catalogo(), isEmpty);
      expect(app.repo.solicitud(52)!.estado, EstadoSolicitud.cancelada);
      expect(
          () => app.cuentas.solicitarRecuperacion('proveedor@recuparty.com'),
          falla());
    });

    test('organizador con boletos vendidos primero cancela sus fiestas', () {
      expect(() => app.cuentas.solicitarEliminacion(org, '123456'), falla());
      app.fiestas.cancelar(org, app.party(1)!);
      app.fiestas.cancelar(org, app.party(2)!);
      app.cuentas.solicitarEliminacion(org, '123456');
      expect(app.party(3)!.estado, EstadoParty.cancelada);
    });
  });

  test('el correo debe estar completo', () {
    for (final c in ['@.', 'a@b', 'a b@c.com', '@x.com', 'a@x.']) {
      expect(validarCorreo(c), isNotNull, reason: c);
    }
    expect(validarCorreo(' ana.lopez@utng.edu.mx '), isNull);
  });

  test('no se registran gastos en una fiesta cancelada', () {
    final p = app.party(1)!;
    app.fiestas.cancelar(org, p);
    expect(() => app.presupuesto.agregarGasto(org, p, 'x', const Dinero(100)),
        falla());
  });
}
