import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un trabajador recolector de café (pertenece a una semana).
class Trabajador {
  final String id;
  String nombre;
  String cedula;

  Trabajador({required this.id, required this.nombre, required this.cedula});

  Map<String, dynamic> toJson() => {'id': id, 'nombre': nombre, 'cedula': cedula};

  factory Trabajador.fromJson(Map<String, dynamic> j) =>
      Trabajador(id: j['id'], nombre: j['nombre'], cedula: j['cedula']);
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
/// Cada semana tiene su propia lista de trabajadores: una semana nueva empieza
/// vacía y las semanas anteriores quedan guardadas con sus pesos.
class Datos extends ChangeNotifier {
  static const _clave = 'cosecha_cafe_v1';

  /// Trabajadores de cada semana. Clave: lunes "yyyy-MM-dd".
  final Map<String, List<Trabajador>> _semanas = {};

  /// Kilos por trabajador y día. Clave: "idTrabajador|yyyy-MM-dd".
  final Map<String, double> _pesos = {};

  /// Precio por kilo (COP) de cada semana. Clave: lunes "yyyy-MM-dd".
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
      ..addAll((j['precios'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble())));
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
  /// Cada trabajador se pasa a las semanas donde tiene pesos (o a esta semana).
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

  // ---------- Trabajadores por semana ----------

  List<Trabajador> trabajadoresDe(DateTime lunes) => List.unmodifiable(_semanas[claveDia(lunes)] ?? const []);

  bool cedulaExiste(DateTime lunes, String cedula, {String? exceptoId}) =>
      trabajadoresDe(lunes).any((t) => t.cedula == cedula && t.id != exceptoId);

  void agregarTrabajador(DateTime lunes, String nombre, String cedula) {
    _semanas
        .putIfAbsent(claveDia(lunes), () => [])
        .add(Trabajador(id: _nuevoId(), nombre: nombre, cedula: cedula));
    _guardar();
  }

  void editarTrabajador(Trabajador t, String nombre, String cedula) {
    t.nombre = nombre;
    t.cedula = cedula;
    _guardar();
  }

  void eliminarTrabajador(DateTime lunes, Trabajador t) {
    final lista = _semanas[claveDia(lunes)];
    lista?.removeWhere((x) => x.id == t.id);
    if (lista != null && lista.isEmpty) _semanas.remove(claveDia(lunes));
    // Solo borra los pesos de este trabajador si ya no está en ninguna semana.
    if (!_semanas.values.any((l) => l.any((x) => x.id == t.id))) {
      _pesos.removeWhere((k, _) => k.startsWith('${t.id}|'));
    }
    _guardar();
  }

  /// Semana anterior más cercana (antes de [lunes]) que tenga trabajadores.
  DateTime? semanaAnteriorConTrabajadores(DateTime lunes) {
    final clave = claveDia(lunes);
    final anteriores = _semanas.keys.where((k) => k.compareTo(clave) < 0 && _semanas[k]!.isNotEmpty).toList()
      ..sort();
    return anteriores.isEmpty ? null : DateTime.parse(anteriores.last);
  }

  /// Copia nombre y cédula de los trabajadores de [origen] a [destino] (sin pesos).
  int copiarTrabajadores(DateTime origen, DateTime destino) {
    final lista = _semanas.putIfAbsent(claveDia(destino), () => []);
    var n = 0;
    for (final t in trabajadoresDe(origen)) {
      if (lista.any((x) => x.cedula == t.cedula)) continue;
      lista.add(Trabajador(id: _nuevoId(), nombre: t.nombre, cedula: t.cedula));
      n++;
    }
    _guardar();
    return n;
  }

  // ---------- Pesos ----------

  double? peso(Trabajador t, DateTime dia) => _pesos['${t.id}|${claveDia(dia)}'];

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
      diasDeSemana(lunes).fold(0.0, (s, d) => s + (peso(t, d) ?? 0));

  double kilosDia(DateTime dia) =>
      trabajadoresDe(lunesDe(dia)).fold(0.0, (s, t) => s + (peso(t, dia) ?? 0));

  double kilosTotalesSemana(DateTime lunes) =>
      trabajadoresDe(lunes).fold(0.0, (s, t) => s + kilosSemana(t, lunes));

  // ---------- Precio por kilo ----------

  /// Precio de la semana. Si esa semana no tiene precio propio,
  /// usa el último precio definido en una semana anterior.
  double precioSemana(DateTime lunes) {
    final clave = claveDia(lunes);
    if (_precios.containsKey(clave)) return _precios[clave]!;
    final anteriores = _precios.keys.where((k) => k.compareTo(clave) < 0).toList()..sort();
    return anteriores.isEmpty ? 0 : _precios[anteriores.last]!;
  }

  void ponerPrecio(DateTime lunes, double precio) {
    _precios[claveDia(lunes)] = precio;
    _guardar();
  }
}
