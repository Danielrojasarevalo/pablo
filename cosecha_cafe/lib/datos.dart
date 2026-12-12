import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un cliente (persona que le lleva vacas / ganado). Pertenece a una semana.
class Trabajador {
  final String id;
  String nombre;

  /// Se mantiene solo por compatibilidad con datos viejos; ya no se pide.
  String cedula;

  Trabajador({required this.id, required this.nombre, this.cedula = ''});

  Map<String, dynamic> toJson() => {'id': id, 'nombre': nombre, 'cedula': cedula};

  factory Trabajador.fromJson(Map<String, dynamic> j) => Trabajador(
      id: j['id'], nombre: j['nombre'], cedula: j['cedula'] ?? '');
}

/// Un viaje: las reses (vacas) que un cliente lleva en un día.
/// Un cliente puede tener varios viajes el mismo día.
class Viaje {
  final String id;
  final String clienteId;
  final String dia; // "yyyy-MM-dd"
  int reses;

  Viaje({required this.id, required this.clienteId, required this.dia, required this.reses});
}

/// Lunes de la semana a la que pertenece [d] (sin hora).
DateTime lunesDe(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// Los 7 días (lunes a domingo) de la semana que empieza en [lunes].
List<DateTime> diasDeSemana(DateTime lunes) =>
    List.generate(7, (i) => DateTime(lunes.year, lunes.month, lunes.day + i));

String claveDia(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

int _contadorIds = 0;
String _nuevoId() => '${DateTime.now().microsecondsSinceEpoch}-${_contadorIds++}';

/// Guarda todos los datos de la app en el teléfono (shared_preferences).
///
/// Cada semana tiene su propia lista de clientes: una semana nueva empieza
/// vacía y las semanas anteriores quedan guardadas con sus viajes.
class Datos extends ChangeNotifier {
  static const _clave = 'cosecha_cafe_v1';

  /// Clientes de cada semana. Clave: lunes "yyyy-MM-dd".
  final Map<String, List<Trabajador>> _semanas = {};

  /// Número de reses por viaje. Clave: "idCliente|yyyy-MM-dd".
  final Map<String, double> _pesos = {};

  /// (Ya no se usa; se mantiene para no romper datos viejos.)
  final Map<String, double> _precios = {};

  Future<void> cargar() async {
    try {
      await _leer();
    } catch (e) {
      // Datos guardados dañados: se empieza vacío en lugar de cerrar la app.
      debugPrint('No se pudieron leer los datos guardados: $e');
      _semanas.clear();
      _pesos.clear();
      _precios.clear();
    }
    notifyListeners();
  }

  Future<void> _leer() async {
    final prefs = await SharedPreferences.getInstance();
    final texto = prefs.getString(_clave);
    if (texto == null) return;
    final j = jsonDecode(texto) as Map<String, dynamic>;
    _pesos
      ..clear()
      ..addAll((j['pesos'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble())));
    _precios
      ..clear()
      ..addAll(((j['precios'] ?? {}) as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble())));
    _semanas.clear();
    if (j['semanas'] != null) {
      (j['semanas'] as Map).forEach((k, v) {
        _semanas[k as String] = (v as List).map((e) => Trabajador.fromJson(e)).toList();
      });
    } else if (j['trabajadores'] != null) {
      _migrarVersionAnterior((j['trabajadores'] as List).map((e) => Trabajador.fromJson(e)).toList());
    }
  }

  /// La versión anterior guardaba una sola lista para todas las semanas.
  /// Cada cliente se pasa a las semanas donde tiene viajes (o a esta semana).
  void _migrarVersionAnterior(List<Trabajador> viejos) {
    for (final t in viejos) {
      final semanas = _pesos.keys
          .where((k) => k.startsWith('${t.id}|'))
          .map((k) => claveDia(lunesDe(DateTime.parse(k.split('|')[1]))))
          .toSet();
      if (semanas.isEmpty) semanas.add(claveDia(lunesDe(DateTime.now())));
      for (final s in semanas) {
        _semanas.putIfAbsent(s, () => []).add(t);
      }
    }
  }

  Future<void> _guardar() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _clave,
      jsonEncode({
        'semanas': _semanas.map((k, v) => MapEntry(k, v.map((t) => t.toJson()).toList())),
        'pesos': _pesos,
        'precios': _precios,
      }),
    );
  }

  // ---------- Clientes por semana ----------

  List<Trabajador> trabajadoresDe(DateTime lunes) => List.unmodifiable(_semanas[claveDia(lunes)] ?? const []);

  void agregarTrabajador(DateTime lunes, String nombre) {
    _semanas.putIfAbsent(claveDia(lunes), () => []).add(Trabajador(id: _nuevoId(), nombre: nombre));
    _guardar();
  }

  void editarTrabajador(Trabajador t, String nombre) {
    t.nombre = nombre;
    _guardar();
  }

  void eliminarTrabajador(DateTime lunes, Trabajador t) {
    final lista = _semanas[claveDia(lunes)];
    lista?.removeWhere((x) => x.id == t.id);
    if (lista != null && lista.isEmpty) _semanas.remove(claveDia(lunes));
    // Solo borra los viajes de este cliente si ya no está en ninguna semana.
    if (!_semanas.values.any((l) => l.any((x) => x.id == t.id))) {
      _pesos.removeWhere((k, _) => k.startsWith('${t.id}|'));
    }
    _guardar();
  }

  /// Semana anterior más cercana (antes de [lunes]) que tenga clientes.
  DateTime? semanaAnteriorConTrabajadores(DateTime lunes) {
    final clave = claveDia(lunes);
    final anteriores = _semanas.keys.where((k) => k.compareTo(clave) < 0 && _semanas[k]!.isNotEmpty).toList()
      ..sort();
    return anteriores.isEmpty ? null : DateTime.parse(anteriores.last);
  }

  /// Copia los nombres de los clientes de [origen] a [destino] (sin viajes).
  int copiarTrabajadores(DateTime origen, DateTime destino) {
    final lista = _semanas.putIfAbsent(claveDia(destino), () => []);
    var n = 0;
    for (final t in trabajadoresDe(origen)) {
      if (lista.any((x) => x.nombre == t.nombre)) continue;
      lista.add(Trabajador(id: _nuevoId(), nombre: t.nombre));
      n++;
    }
    _guardar();
    return n;
  }

  // ---------- Viajes (reses por día) ----------

  /// Número de reses que [t] lleva en un día (suma de todos sus viajes).
  double peso(Trabajador t, DateTime dia) => _pesos['${t.id}|${claveDia(dia)}'] ?? 0;

  /// Cuántos viajes hizo [t] en [dia] (0 si no llevó nada).
  int viajesDe(Trabajador t, DateTime dia) {
    final r = peso(t, dia);
    return r <= 0 ? 0 : r.round();
  }

  /// Agrega un viaje más (una "X") a [t] en [dia].
  void agregarViaje(Trabajador t, DateTime dia) {
    final k = '${t.id}|${claveDia(dia)}';
    _pesos[k] = (_pesos[k] ?? 0) + 1;
    _guardar();
  }

  /// Quita un viaje (una "X") de [t] en [dia].
  void quitarViaje(Trabajador t, DateTime dia) {
    final k = '${t.id}|${claveDia(dia)}';
    final actual = (_pesos[k] ?? 0) - 1;
    if (actual <= 0) {
      _pesos.remove(k);
    } else {
      _pesos[k] = actual;
    }
    _guardar();
  }

  /// Pone directamente cuántas reses llevó [t] en [dia] (null = borrar).
  void ponerPeso(Trabajador t, DateTime dia, double? kg) {
    final k = '${t.id}|${claveDia(dia)}';
    if (kg == null || kg <= 0) {
      _pesos.remove(k);
    } else {
      _pesos[k] = kg;
    }
    _guardar();
  }

  double kilosSemana(Trabajador t, DateTime lunes) =>
      diasDeSemana(lunes).fold(0.0, (s, d) => s + peso(t, d));

  double kilosDia(DateTime dia) =>
      trabajadoresDe(lunesDe(dia)).fold(0.0, (s, t) => s + peso(t, dia));

  double kilosTotalesSemana(DateTime lunes) =>
      trabajadoresDe(lunes).fold(0.0, (s, t) => s + kilosSemana(t, lunes));

  /// Total de viajes de todos los clientes de la semana.
  double viajesTotalesSemana(DateTime lunes) =>
      trabajadoresDe(lunes).fold(0.0, (s, t) => s + kilosSemana(t, lunes));

  /// Total de viajes de un cliente en la semana.
  double viajesSemana(Trabajador t, DateTime lunes) => kilosSemana(t, lunes);
}
