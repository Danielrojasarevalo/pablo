import 'dart:convert';

import 'package:cosecha_cafe/exportar.dart';
import 'package:cosecha_cafe/datos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final semana1 = DateTime(2026, 11, 23);
  final semana2 = DateTime(2026, 11, 30);

  test('viajes de la semana', () async {
    SharedPreferences.setMockInitialValues({});
    final datos = Datos();
    expect(lunesDe(DateTime(2026, 11, 25)), semana1); // miércoles -> lunes 23

    datos.agregarTrabajador(semana1, 'Pedro');
    final t = datos.trabajadoresDe(semana1).first;
    datos.agregarViaje(t, DateTime(2026, 11, 23));
    datos.agregarViaje(t, DateTime(2026, 11, 23)); // dos viajes el mismo día
    datos.agregarViaje(t, DateTime(2026, 11, 24));

    expect(datos.viajesDe(t, DateTime(2026, 11, 23)), 2);
    expect(datos.viajesSemana(t, semana1), 3);
    expect(datos.viajesTotalesSemana(semana1), 3);

    datos.quitarViaje(t, DateTime(2026, 11, 23));
    expect(datos.viajesDe(t, DateTime(2026, 11, 23)), 1);
  });

  test('cada semana empieza sin clientes y la anterior se conserva', () async {
    SharedPreferences.setMockInitialValues({});
    final datos = Datos();
    datos.agregarTrabajador(semana1, 'Pedro');
    datos.agregarViaje(datos.trabajadoresDe(semana1).first, DateTime(2026, 11, 24));

    expect(datos.trabajadoresDe(semana2), isEmpty);
    expect(datos.viajesTotalesSemana(semana2), 0);
    expect(datos.trabajadoresDe(semana1).length, 1);
    expect(datos.viajesTotalesSemana(semana1), 1);

    // Copiar clientes a la semana nueva: llegan sin viajes
    expect(datos.semanaAnteriorConTrabajadores(semana2), semana1);
    expect(datos.copiarTrabajadores(semana1, semana2), 1);
    expect(datos.trabajadoresDe(semana2).single.nombre, 'Pedro');
    expect(datos.viajesTotalesSemana(semana2), 0);

    // Borrar en la semana nueva no toca la semana anterior
    datos.eliminarTrabajador(semana2, datos.trabajadoresDe(semana2).single);
    expect(datos.trabajadoresDe(semana2), isEmpty);
    expect(datos.viajesTotalesSemana(semana1), 1);
  });

  test('los datos se guardan y se vuelven a cargar', () async {
    SharedPreferences.setMockInitialValues({});
    final datos = Datos();
    datos.agregarTrabajador(semana1, 'María');
    datos.agregarViaje(datos.trabajadoresDe(semana1).first, DateTime(2026, 11, 25));
    await Future<void>.delayed(Duration.zero);

    final otra = Datos();
    await otra.cargar();
    expect(otra.trabajadoresDe(semana1).single.nombre, 'María');
    expect(otra.viajesTotalesSemana(semana1), 1);
    expect(otra.trabajadoresDe(semana2), isEmpty);
  });

  test('migra los datos de la versión anterior', () async {
    SharedPreferences.setMockInitialValues({
      'cosecha_cafe_v1': jsonEncode({
        'trabajadores': [
          {'id': '1', 'nombre': 'Juan', 'cedula': '789'},
        ],
        'pesos': {'1|2026-11-24': 2, '1|2026-12-01': 1},
        'precios': {'2026-11-23': 1000},
      }),
    });
    final datos = Datos();
    await datos.cargar();
    expect(datos.trabajadoresDe(semana1).single.nombre, 'Juan');
    expect(datos.viajesTotalesSemana(semana1), 2);
    expect(datos.viajesTotalesSemana(semana2), 1);
  });

  test('exporta la semana a PDF', () async {
    await initializeDateFormatting('es');
    SharedPreferences.setMockInitialValues({});
    final datos = Datos();
    datos.agregarTrabajador(semana1, 'Pedro Gómez');
    datos.agregarTrabajador(semana1, 'María López');
    final ts = datos.trabajadoresDe(semana1);
    for (var i = 0; i < 2; i++) {
      datos.agregarViaje(ts[0], DateTime(2026, 11, 23));
    }
    datos.agregarViaje(ts[0], DateTime(2026, 11, 24));
    datos.agregarViaje(ts[1], DateTime(2026, 11, 24));

    final bytes = await crearPdfSemana(datos, semana1);
    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
    expect(nombreArchivoPdf(semana1), 'Pablo_semana_2026-11-23.pdf');
  });
}
