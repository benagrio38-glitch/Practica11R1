import 'estado.dart';
import 'modelos.dart';

// Funcionalidad nueva de la recuperación: escanear el QR del boleto en la
// entrada. Aquí está la lógica sin la cámara, así se puede probar sola: saca el
// código del texto que leyó la cámara, valida la entrada con las mismas reglas
// de siempre y lleva la bitácora de lo que se escaneó en la puerta.

/// Saca el código de un boleto (por ejemplo "RP-7K3Q-9XWD") del texto de un
/// QR. Regresa null si el QR no es de un boleto de RecuParty.
String? extraerCodigoBoleto(String texto) {
  final m = RegExp(r'RP-[A-Z0-9]{4}-[A-Z0-9]{4}')
      .firstMatch(texto.trim().toUpperCase());
  return m?.group(0);
}

/// Una lectura en la puerta: si entró o no, a qué hora y por qué.
class LecturaAcceso {
  const LecturaAcceso({
    required this.hora,
    required this.aceptada,
    required this.mensaje,
    this.codigo,
    this.asistente,
  });

  final DateTime hora;
  final bool aceptada;
  final String mensaje;
  final String? codigo;
  final String? asistente;
}

/// Procesa lo que lee la cámara para una fiesta. La cámara manda el mismo QR
/// muchas veces por segundo; por eso, si es el mismo texto dentro de
/// [rebote], se ignora y no cuenta como un segundo intento.
class LectorAcceso {
  LectorAcceso(
    this.app,
    this.party, {
    this.rebote = const Duration(seconds: 3),
    DateTime Function()? reloj,
  }) : _reloj = reloj ?? DateTime.now;

  final AppState app;
  final Party party;
  final Duration rebote;
  final DateTime Function() _reloj;

  /// Lo que se ha escaneado en esta sesión, lo más nuevo primero.
  final List<LecturaAcceso> bitacora = [];

  String? _ultimoTexto;
  DateTime? _ultimaHora;

  int get aceptadas => bitacora.where((l) => l.aceptada).length;
  int get rechazadas => bitacora.where((l) => !l.aceptada).length;

  /// Regresa la lectura, o null si fue la misma lectura repetida.
  LecturaAcceso? procesar(String texto) {
    final ahora = _reloj();
    if (texto == _ultimoTexto &&
        _ultimaHora != null &&
        ahora.difference(_ultimaHora!) < rebote) {
      return null;
    }
    _ultimoTexto = texto;
    _ultimaHora = ahora;

    final codigo = extraerCodigoBoleto(texto);
    final LecturaAcceso lectura;
    if (codigo == null) {
      lectura = LecturaAcceso(
          hora: ahora,
          aceptada: false,
          mensaje: 'Ese QR no es un boleto de RecuParty');
    } else {
      Boleto? b;
      final error =
          app.hacer(() => b = app.boletos.validarEntrada(app.yo, party, codigo));
      lectura = LecturaAcceso(
        hora: ahora,
        aceptada: error == null,
        mensaje: error ?? 'Acceso correcto',
        codigo: codigo,
        asistente: b?.asistente ?? _asistenteDe(codigo),
      );
    }
    bitacora.insert(0, lectura);
    return lectura;
  }

  // Si el boleto ya se usó, igual se muestra de quién es.
  String? _asistenteDe(String codigo) {
    for (final b in app.repo.boletos) {
      if (b.partyId == party.idParty && b.codigoAcceso == codigo) {
        return b.asistente;
      }
    }
    return null;
  }
}
