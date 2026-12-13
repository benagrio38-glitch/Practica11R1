import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../estado.dart';
import '../lector_acceso.dart';
import '../widgets_comunes.dart';

/// Arma la vista de la cámara. Recibe la función que se llama con el texto de
/// cada QR que se lee. En las pruebas se cambia por una cámara de mentira.
typedef ConstructorCamara = Widget Function(
    BuildContext context, void Function(String texto) alLeer);

// Escáner de la entrada (funcionalidad nueva de la recuperación): el
// organizador apunta la cámara al QR del boleto y la app le dice al instante si
// la persona puede entrar. Lleva la cuenta de quién entró y de los intentos
// rechazados de esta sesión.
class EscanerAccesoPage extends StatefulWidget {
  const EscanerAccesoPage({super.key, required this.partyId, this.camara});

  final int partyId;
  final ConstructorCamara? camara;

  @override
  State<EscanerAccesoPage> createState() => _EscanerAccesoPageState();
}

class _EscanerAccesoPageState extends State<EscanerAccesoPage> {
  LectorAcceso? _lector;
  LecturaAcceso? _ultima;
  MobileScannerController? _control;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_lector == null) {
      final app = AppScope.leer(context);
      _lector = LectorAcceso(app, app.party(widget.partyId)!);
    }
  }

  @override
  void dispose() {
    _control?.dispose();
    super.dispose();
  }

  void _alLeer(String texto) {
    final lectura = _lector!.procesar(texto);
    if (lectura == null || !mounted) return;
    if (lectura.aceptada) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.heavyImpact();
    }
    setState(() => _ultima = lectura);
  }

  Widget _camaraReal(BuildContext context, void Function(String) alLeer) {
    _control ??= MobileScannerController(formats: const [BarcodeFormat.qrCode]);
    return Stack(fit: StackFit.expand, children: [
      MobileScanner(
        controller: _control,
        onDetect: (captura) {
          for (final c in captura.barcodes) {
            final texto = c.rawValue;
            if (texto != null) alLeer(texto);
          }
        },
        errorBuilder: (context, error) => _SinCamara(error: error),
      ),
      const _Marco(),
      Positioned(
        right: 8,
        top: 8,
        child: Column(children: [
          IconButton.filledTonal(
            tooltip: 'Linterna',
            icon: const Icon(Icons.flashlight_on),
            onPressed: () => _control?.toggleTorch(),
          ),
          const SizedBox(height: 8),
          IconButton.filledTonal(
            tooltip: 'Cambiar cámara',
            icon: const Icon(Icons.cameraswitch),
            onPressed: () => _control?.switchCamera(),
          ),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.party(widget.partyId)!;
    final lector = _lector!;
    final boletos = app.repo.boletos.where((b) => b.partyId == p.idParty);
    final adentro = boletos.where((b) => b.usadoEn != null).length;
    final emitidos = boletos.length;
    final camara = widget.camara ?? _camaraReal;

    return Scaffold(
      appBar: AppBar(title: const Text('Escanear boletos')),
      body: SafeArea(
        top: false,
        child: Column(children: [
          AspectRatio(
            aspectRatio: 1.2,
            child: ClipRect(child: camara(context, _alLeer)),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(p.nombre,
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                _TarjetaResultado(lectura: _ultima),
                ParEstadisticas(
                  Estadistica(
                      icono: Icons.how_to_reg,
                      valor: '$adentro / $emitidos',
                      etiqueta: 'Ya entraron'),
                  Estadistica(
                      icono: Icons.block,
                      valor: '${lector.rechazadas}',
                      etiqueta: 'Rechazados en esta sesión'),
                ),
                TituloSeccion('Bitácora (${lector.bitacora.length})'),
                if (lector.bitacora.isEmpty)
                  const Text('Apunta la cámara al QR del boleto.')
                else
                  for (final l in lector.bitacora)
                    ListTile(
                      dense: true,
                      leading: Icon(
                          l.aceptada ? Icons.check_circle : Icons.cancel,
                          color: l.aceptada ? Colors.green : Colors.red),
                      title: Text(l.asistente ?? l.codigo ?? 'QR desconocido'),
                      subtitle: Text('${hora(l.hora)} · ${l.mensaje}'),
                    ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

// Resultado grande de la última lectura: verde si entra, rojo si no.
class _TarjetaResultado extends StatelessWidget {
  const _TarjetaResultado({required this.lectura});

  final LecturaAcceso? lectura;

  @override
  Widget build(BuildContext context) {
    final l = lectura;
    if (l == null) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.qr_code_scanner, size: 36),
          title: Text('Esperando un boleto'),
          subtitle: Text('El resultado sale aquí en cuanto se lee el QR.'),
        ),
      );
    }
    final color = l.aceptada ? Colors.green.shade700 : Colors.red.shade700;
    return Card(
      key: const Key('resultado-escaneo'),
      color: color,
      child: ListTile(
        leading: Icon(l.aceptada ? Icons.check_circle : Icons.cancel,
            color: Colors.white, size: 40),
        title: Text(l.aceptada ? 'PUEDE ENTRAR' : 'NO PUEDE ENTRAR',
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold)),
        subtitle: Text(
            [l.asistente, l.mensaje, l.codigo].whereType<String>().join('\n'),
            style: const TextStyle(color: Colors.white)),
        isThreeLine: true,
      ),
    );
  }
}

// Recuadro para que se sepa dónde poner el QR.
class _Marco extends StatelessWidget {
  const _Marco();

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Center(
          child: FractionallySizedBox(
            widthFactor: 0.55,
            child: AspectRatio(
              aspectRatio: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ),
      );
}

// Si no hay permiso de cámara o el equipo no tiene, se explica qué hacer.
class _SinCamara extends StatelessWidget {
  const _SinCamara({required this.error});

  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final sinPermiso =
        error.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: Colors.black87,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.no_photography, color: Colors.white, size: 48),
            const SizedBox(height: 12),
            Text(
              sinPermiso
                  ? 'La app no tiene permiso de usar la cámara. Actívalo en '
                      'Ajustes > Apps > RecuParty > Permisos, o regresa y '
                      'escribe el código a mano.'
                  : 'No se pudo abrir la cámara. Regresa y escribe el código '
                      'del boleto a mano.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }
}
