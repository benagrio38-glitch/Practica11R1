import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'modelos.dart';
import 'repositorio.dart';

// Base de datos local de RecuParty con SQLite (paquete sqflite).
// Cada entidad del modelo tiene su tabla con sus llaves foráneas. Al abrir la
// app se cargan las tablas al repositorio y, cada vez que una operación sale
// bien, el repositorio se vuelve a guardar en una sola transacción. Así los
// datos ya no se pierden al cerrar la app.
class BaseDatos {
  BaseDatos._(this.db);

  final Database db;
  static const version = 1;
  static const nombreArchivo = 'recuparty.db';

  /// Abre (o crea) la base. Con [fabrica] y [ruta] se puede usar otra
  /// implementación, por ejemplo una base en memoria para las pruebas.
  static Future<BaseDatos> abrir({DatabaseFactory? fabrica, String? ruta}) async {
    final f = fabrica ?? databaseFactory;
    final archivo =
        ruta ?? p.join(await f.getDatabasesPath(), nombreArchivo);
    final db = await f.openDatabase(
      archivo,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          for (final sql in tablas) {
            await db.execute(sql);
          }
        },
      ),
    );
    return BaseDatos._(db);
  }

  Future<void> cerrar() => db.close();

  // ---------------------------------------------------------------------
  // Estructura de las tablas.
  // ---------------------------------------------------------------------
  static const tablas = [
    '''CREATE TABLE usuarios (
      id_usuario INTEGER PRIMARY KEY,
      nombre TEXT NOT NULL,
      correo TEXT NOT NULL UNIQUE,
      password_hash TEXT NOT NULL,
      salt TEXT NOT NULL,
      rol TEXT NOT NULL,
      estado TEXT NOT NULL,
      fecha_creacion TEXT NOT NULL,
      actualizado_en TEXT,
      nombre_negocio TEXT,
      telefono_negocio TEXT
    )''',
    '''CREATE TABLE parties (
      id_party INTEGER PRIMARY KEY,
      organizador_id INTEGER NOT NULL REFERENCES usuarios(id_usuario),
      nombre TEXT NOT NULL,
      descripcion TEXT NOT NULL,
      fecha_hora_inicio TEXT NOT NULL,
      fecha_hora_fin TEXT NOT NULL,
      zona_horaria TEXT NOT NULL,
      lugar_nombre TEXT NOT NULL,
      lugar_direccion TEXT NOT NULL,
      lugar_ciudad TEXT NOT NULL,
      lugar_latitud REAL,
      lugar_longitud REAL,
      invitados_esperados INTEGER NOT NULL,
      aforo_maximo INTEGER NOT NULL,
      presupuesto_centavos INTEGER NOT NULL,
      precio_boleto_centavos INTEGER NOT NULL,
      edad_minima INTEGER NOT NULL,
      estado TEXT NOT NULL
    )''',
    '''CREATE TABLE servicios (
      id_servicio INTEGER PRIMARY KEY,
      proveedor_id INTEGER NOT NULL REFERENCES usuarios(id_usuario),
      nombre TEXT NOT NULL,
      tipo TEXT NOT NULL,
      precio_centavos INTEGER NOT NULL,
      unidad_precio TEXT NOT NULL,
      descripcion TEXT NOT NULL,
      imagen TEXT NOT NULL,
      zona TEXT NOT NULL,
      disponible INTEGER NOT NULL,
      activo INTEGER NOT NULL,
      aprobado INTEGER NOT NULL
    )''',
    '''CREATE TABLE compras (
      id_compra INTEGER PRIMARY KEY,
      party_id INTEGER NOT NULL REFERENCES parties(id_party),
      comprador_id INTEGER NOT NULL REFERENCES usuarios(id_usuario),
      fecha_compra TEXT NOT NULL,
      total_centavos INTEGER NOT NULL,
      estado TEXT NOT NULL
    )''',
    '''CREATE TABLE pagos (
      id_pago INTEGER PRIMARY KEY,
      compra_id INTEGER NOT NULL REFERENCES compras(id_compra),
      monto_centavos INTEGER NOT NULL,
      metodo TEXT NOT NULL,
      referencia TEXT NOT NULL,
      fecha TEXT NOT NULL,
      estado TEXT NOT NULL,
      reembolsado_centavos INTEGER NOT NULL
    )''',
    '''CREATE TABLE boletos (
      id_boleto INTEGER PRIMARY KEY,
      party_id INTEGER NOT NULL REFERENCES parties(id_party),
      compra_id INTEGER NOT NULL REFERENCES compras(id_compra),
      comprador_id INTEGER NOT NULL REFERENCES usuarios(id_usuario),
      asistente TEXT NOT NULL,
      precio_unitario_centavos INTEGER NOT NULL,
      fecha_compra TEXT NOT NULL,
      codigo_acceso TEXT NOT NULL UNIQUE,
      estado TEXT NOT NULL,
      usado_en TEXT
    )''',
    '''CREATE TABLE solicitudes (
      id_solicitud INTEGER PRIMARY KEY,
      party_id INTEGER NOT NULL REFERENCES parties(id_party),
      servicio_id INTEGER NOT NULL REFERENCES servicios(id_servicio),
      organizador_id INTEGER NOT NULL REFERENCES usuarios(id_usuario),
      proveedor_id INTEGER NOT NULL REFERENCES usuarios(id_usuario),
      mensaje TEXT NOT NULL,
      fecha_requerida TEXT NOT NULL,
      fecha_creacion TEXT NOT NULL,
      estado TEXT NOT NULL,
      motivo_rechazo TEXT
    )''',
    '''CREATE TABLE cotizaciones (
      solicitud_id INTEGER NOT NULL REFERENCES solicitudes(id_solicitud),
      version INTEGER NOT NULL,
      precio_centavos INTEGER NOT NULL,
      comentarios TEXT NOT NULL,
      fecha TEXT NOT NULL,
      vigencia_hasta TEXT NOT NULL,
      respuesta TEXT NOT NULL,
      PRIMARY KEY (solicitud_id, version)
    )''',
    '''CREATE TABLE gastos (
      id_gasto INTEGER PRIMARY KEY,
      party_id INTEGER NOT NULL REFERENCES parties(id_party),
      concepto TEXT NOT NULL,
      monto_centavos INTEGER NOT NULL,
      fecha TEXT NOT NULL,
      solicitud_id INTEGER REFERENCES solicitudes(id_solicitud)
    )''',
  ];

  // Orden para borrar: primero las tablas que dependen de otras.
  static const _ordenBorrado = [
    'cotizaciones',
    'gastos',
    'solicitudes',
    'boletos',
    'pagos',
    'compras',
    'servicios',
    'parties',
    'usuarios',
  ];

  /// ¿Ya hay datos guardados?
  Future<bool> tieneDatos() async {
    final r = await db.rawQuery('SELECT COUNT(*) AS n FROM usuarios');
    return (r.first['n'] as int) > 0;
  }

  // ---------------------------------------------------------------------
  // Guardar: reemplaza el contenido de las tablas con lo del repositorio.
  // ---------------------------------------------------------------------
  Future<void> guardar(Repositorio repo) async {
    await db.transaction((txn) async {
      final b = txn.batch();
      for (final t in _ordenBorrado) {
        b.delete(t);
      }
      for (final u in repo.usuarios) {
        b.insert('usuarios', _usuario(u));
      }
      for (final x in repo.parties) {
        b.insert('parties', _party(x));
      }
      for (final s in repo.servicios) {
        b.insert('servicios', _servicio(s));
      }
      for (final c in repo.compras) {
        b.insert('compras', _compra(c));
      }
      for (final x in repo.pagos) {
        b.insert('pagos', _pago(x));
      }
      for (final x in repo.boletos) {
        b.insert('boletos', _boleto(x));
      }
      for (final s in repo.solicitudes) {
        b.insert('solicitudes', _solicitud(s));
        for (final c in s.cotizaciones) {
          b.insert('cotizaciones', _cotizacion(s.idSolicitud, c));
        }
      }
      for (final g in repo.gastos) {
        b.insert('gastos', _gasto(g));
      }
      await b.commit(noResult: true);
    });
  }

  // ---------------------------------------------------------------------
  // Cargar: llena el repositorio con lo que hay en las tablas.
  // ---------------------------------------------------------------------
  Future<void> cargar(Repositorio repo) async {
    repo.usuarios
      ..clear()
      ..addAll((await db.query('usuarios', orderBy: 'id_usuario'))
          .map(_aUsuario));
    repo.parties
      ..clear()
      ..addAll((await db.query('parties', orderBy: 'id_party')).map(_aParty));
    repo.servicios
      ..clear()
      ..addAll((await db.query('servicios', orderBy: 'id_servicio'))
          .map(_aServicio));
    repo.compras
      ..clear()
      ..addAll((await db.query('compras', orderBy: 'id_compra')).map(_aCompra));
    repo.pagos
      ..clear()
      ..addAll((await db.query('pagos', orderBy: 'id_pago')).map(_aPago));
    repo.boletos
      ..clear()
      ..addAll((await db.query('boletos', orderBy: 'id_boleto')).map(_aBoleto));
    repo.solicitudes
      ..clear()
      ..addAll((await db.query('solicitudes', orderBy: 'id_solicitud'))
          .map(_aSolicitud));
    for (final f in await db.query('cotizaciones',
        orderBy: 'solicitud_id, version')) {
      repo.solicitud(f['solicitud_id'] as int)?.cotizaciones.add(_aCotizacion(f));
    }
    repo.gastos
      ..clear()
      ..addAll((await db.query('gastos', orderBy: 'id_gasto')).map(_aGasto));
    repo.despuesDeCargar();
  }

  // ---------------------------------------------------------------------
  // Conversión entre objetos del modelo y filas de las tablas.
  // ---------------------------------------------------------------------
  static String _f(DateTime d) => d.toIso8601String();
  static String? _fn(DateTime? d) => d?.toIso8601String();
  static DateTime _d(Object? v) => DateTime.parse(v as String);
  static DateTime? _dn(Object? v) => v == null ? null : DateTime.parse(v as String);
  static T _e<T extends Enum>(List<T> valores, Object? v) =>
      valores.byName(v as String);
  static Dinero _din(Object? v) => Dinero(v as int);
  static bool _b(Object? v) => (v as int) == 1;

  static Map<String, Object?> _usuario(Usuario u) => {
        'id_usuario': u.idUsuario,
        'nombre': u.nombre,
        'correo': u.correo,
        'password_hash': u.passwordHash,
        'salt': u.salt,
        'rol': u.rol.name,
        'estado': u.estado.name,
        'fecha_creacion': _f(u.fechaCreacion),
        'actualizado_en': _fn(u.actualizadoEn),
        'nombre_negocio': u.nombreNegocio,
        'telefono_negocio': u.telefonoNegocio,
      };

  static Usuario _aUsuario(Map<String, Object?> f) => Usuario(
        idUsuario: f['id_usuario'] as int,
        nombre: f['nombre'] as String,
        correo: f['correo'] as String,
        passwordHash: f['password_hash'] as String,
        salt: f['salt'] as String,
        rol: _e(Rol.values, f['rol']),
        estado: _e(EstadoCuenta.values, f['estado']),
        fechaCreacion: _d(f['fecha_creacion']),
        nombreNegocio: f['nombre_negocio'] as String?,
        telefonoNegocio: f['telefono_negocio'] as String?,
      )..actualizadoEn = _dn(f['actualizado_en']);

  static Map<String, Object?> _party(Party x) => {
        'id_party': x.idParty,
        'organizador_id': x.organizadorId,
        'nombre': x.nombre,
        'descripcion': x.descripcion,
        'fecha_hora_inicio': _f(x.fechaHoraInicio),
        'fecha_hora_fin': _f(x.fechaHoraFin),
        'zona_horaria': x.zonaHoraria,
        'lugar_nombre': x.lugar.nombre,
        'lugar_direccion': x.lugar.direccion,
        'lugar_ciudad': x.lugar.ciudad,
        'lugar_latitud': x.lugar.latitud,
        'lugar_longitud': x.lugar.longitud,
        'invitados_esperados': x.invitadosEsperados,
        'aforo_maximo': x.aforoMaximo,
        'presupuesto_centavos': x.presupuesto.centavos,
        'precio_boleto_centavos': x.precioBoleto.centavos,
        'edad_minima': x.edadMinima,
        'estado': x.estado.name,
      };

  static Party _aParty(Map<String, Object?> f) => Party(
        idParty: f['id_party'] as int,
        organizadorId: f['organizador_id'] as int,
        nombre: f['nombre'] as String,
        descripcion: f['descripcion'] as String,
        fechaHoraInicio: _d(f['fecha_hora_inicio']),
        fechaHoraFin: _d(f['fecha_hora_fin']),
        zonaHoraria: f['zona_horaria'] as String,
        lugar: Lugar(
          nombre: f['lugar_nombre'] as String,
          direccion: f['lugar_direccion'] as String,
          ciudad: f['lugar_ciudad'] as String,
          latitud: (f['lugar_latitud'] as num?)?.toDouble(),
          longitud: (f['lugar_longitud'] as num?)?.toDouble(),
        ),
        invitadosEsperados: f['invitados_esperados'] as int,
        aforoMaximo: f['aforo_maximo'] as int,
        presupuesto: _din(f['presupuesto_centavos']),
        precioBoleto: _din(f['precio_boleto_centavos']),
        edadMinima: f['edad_minima'] as int,
        estado: _e(EstadoParty.values, f['estado']),
      );

  static Map<String, Object?> _servicio(Servicio s) => {
        'id_servicio': s.idServicio,
        'proveedor_id': s.proveedorId,
        'nombre': s.nombre,
        'tipo': s.tipo.name,
        'precio_centavos': s.precio.centavos,
        'unidad_precio': s.unidadPrecio.name,
        'descripcion': s.descripcion,
        'imagen': s.imagen,
        'zona': s.zona,
        'disponible': s.disponible ? 1 : 0,
        'activo': s.activo ? 1 : 0,
        'aprobado': s.aprobado ? 1 : 0,
      };

  static Servicio _aServicio(Map<String, Object?> f) => Servicio(
        idServicio: f['id_servicio'] as int,
        proveedorId: f['proveedor_id'] as int,
        nombre: f['nombre'] as String,
        tipo: _e(TipoServicio.values, f['tipo']),
        precio: _din(f['precio_centavos']),
        unidadPrecio: _e(UnidadPrecio.values, f['unidad_precio']),
        descripcion: f['descripcion'] as String,
        imagen: f['imagen'] as String,
        zona: f['zona'] as String,
        disponible: _b(f['disponible']),
        activo: _b(f['activo']),
        aprobado: _b(f['aprobado']),
      );

  static Map<String, Object?> _compra(Compra c) => {
        'id_compra': c.idCompra,
        'party_id': c.partyId,
        'comprador_id': c.compradorId,
        'fecha_compra': _f(c.fechaCompra),
        'total_centavos': c.total.centavos,
        'estado': c.estado.name,
      };

  static Compra _aCompra(Map<String, Object?> f) => Compra(
        idCompra: f['id_compra'] as int,
        partyId: f['party_id'] as int,
        compradorId: f['comprador_id'] as int,
        fechaCompra: _d(f['fecha_compra']),
        total: _din(f['total_centavos']),
        estado: _e(EstadoCompra.values, f['estado']),
      );

  static Map<String, Object?> _pago(Pago x) => {
        'id_pago': x.idPago,
        'compra_id': x.compraId,
        'monto_centavos': x.monto.centavos,
        'metodo': x.metodo,
        'referencia': x.referencia,
        'fecha': _f(x.fecha),
        'estado': x.estado.name,
        'reembolsado_centavos': x.reembolsado.centavos,
      };

  static Pago _aPago(Map<String, Object?> f) => Pago(
        idPago: f['id_pago'] as int,
        compraId: f['compra_id'] as int,
        monto: _din(f['monto_centavos']),
        metodo: f['metodo'] as String,
        referencia: f['referencia'] as String,
        fecha: _d(f['fecha']),
        estado: _e(EstadoPago.values, f['estado']),
      )..reembolsado = _din(f['reembolsado_centavos']);

  static Map<String, Object?> _boleto(Boleto x) => {
        'id_boleto': x.idBoleto,
        'party_id': x.partyId,
        'compra_id': x.compraId,
        'comprador_id': x.compradorId,
        'asistente': x.asistente,
        'precio_unitario_centavos': x.precioUnitario.centavos,
        'fecha_compra': _f(x.fechaCompra),
        'codigo_acceso': x.codigoAcceso,
        'estado': x.estado.name,
        'usado_en': _fn(x.usadoEn),
      };

  static Boleto _aBoleto(Map<String, Object?> f) => Boleto(
        idBoleto: f['id_boleto'] as int,
        partyId: f['party_id'] as int,
        compraId: f['compra_id'] as int,
        compradorId: f['comprador_id'] as int,
        asistente: f['asistente'] as String,
        precioUnitario: _din(f['precio_unitario_centavos']),
        fechaCompra: _d(f['fecha_compra']),
        codigoAcceso: f['codigo_acceso'] as String,
        estado: _e(EstadoBoleto.values, f['estado']),
      )..usadoEn = _dn(f['usado_en']);

  static Map<String, Object?> _solicitud(Solicitud s) => {
        'id_solicitud': s.idSolicitud,
        'party_id': s.partyId,
        'servicio_id': s.servicioId,
        'organizador_id': s.organizadorId,
        'proveedor_id': s.proveedorId,
        'mensaje': s.mensaje,
        'fecha_requerida': _f(s.fechaRequerida),
        'fecha_creacion': _f(s.fechaCreacion),
        'estado': s.estado.name,
        'motivo_rechazo': s.motivoRechazo,
      };

  static Solicitud _aSolicitud(Map<String, Object?> f) => Solicitud(
        idSolicitud: f['id_solicitud'] as int,
        partyId: f['party_id'] as int,
        servicioId: f['servicio_id'] as int,
        organizadorId: f['organizador_id'] as int,
        proveedorId: f['proveedor_id'] as int,
        mensaje: f['mensaje'] as String,
        fechaRequerida: _d(f['fecha_requerida']),
        fechaCreacion: _d(f['fecha_creacion']),
        estado: _e(EstadoSolicitud.values, f['estado']),
      )..motivoRechazo = f['motivo_rechazo'] as String?;

  static Map<String, Object?> _cotizacion(int solicitudId, Cotizacion c) => {
        'solicitud_id': solicitudId,
        'version': c.version,
        'precio_centavos': c.precio.centavos,
        'comentarios': c.comentarios,
        'fecha': _f(c.fecha),
        'vigencia_hasta': _f(c.vigenciaHasta),
        'respuesta': c.respuesta.name,
      };

  static Cotizacion _aCotizacion(Map<String, Object?> f) => Cotizacion(
        version: f['version'] as int,
        precio: _din(f['precio_centavos']),
        comentarios: f['comentarios'] as String,
        fecha: _d(f['fecha']),
        vigenciaHasta: _d(f['vigencia_hasta']),
        respuesta: _e(RespuestaCotizacion.values, f['respuesta']),
      );

  static Map<String, Object?> _gasto(Gasto g) => {
        'id_gasto': g.idGasto,
        'party_id': g.partyId,
        'concepto': g.concepto,
        'monto_centavos': g.monto.centavos,
        'fecha': _f(g.fecha),
        'solicitud_id': g.solicitudId,
      };

  static Gasto _aGasto(Map<String, Object?> f) => Gasto(
        idGasto: f['id_gasto'] as int,
        partyId: f['party_id'] as int,
        concepto: f['concepto'] as String,
        monto: _din(f['monto_centavos']),
        fecha: _d(f['fecha']),
        solicitudId: f['solicitud_id'] as int?,
      );
}
