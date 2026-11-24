import 'dart:convert';
import 'dart:io';

import 'package:cosecha_cafe/exportar.dart';
import 'package:excel/excel.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:cosecha_cafe/datos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final semana1 = DateTime(2026, 11, 23);
  final semana2 = DateTime(2026, 11, 30);

  test('kilos y precio de la semana', () async {
    SharedPreferences.setMockInitialValues({});
    final datos = Datos();
    expect(lunesDe(DateTime(2026, 11, 25)), semana1); // miércoles -> lunes 23

    datos.agregarTrabajador(semana1, 'Pedro', '123');
    final t = datos.trabajadoresDe(semana1).first;
    datos.ponerPeso(t, DateTime(2026, 11, 23), 40);
    datos.ponerPeso(t, DateTime(2026, 11, 24), 35.5);
    datos.ponerPrecio(semana1, 1200);

    expect(datos.kilosSemana(t, semana1), 75.5);
    expect(datos.kilosTotalesSemana(semana1), 75.5);
    expect(datos.precioSemana(semana1), 1200);
    // La semana siguiente hereda el último precio
    expect(datos.precioSemana(semana2), 1200);
  });

  test('cada semana empieza sin trabajadores y la anterior se conserva', () async {
    SharedPreferences.setMockInitialValues({});
    final datos = Datos();
    datos.agregarTrabajador(semana1, 'Pedro', '123');
    datos.ponerPeso(datos.trabajadoresDe(semana1).first, DateTime(2026, 11, 24), 50);

    expect(datos.trabajadoresDe(semana2), isEmpty);
    expect(datos.kilosTotalesSemana(semana2), 0);
    expect(datos.trabajadoresDe(semana1).length, 1);
    expect(datos.kilosTotalesSemana(semana1), 50);

    // Copiar trabajadores a la semana nueva: llegan sin pesos
    expect(datos.semanaAnteriorConTrabajadores(semana2), semana1);
    expect(datos.copiarTrabajadores(semana1, semana2), 1);
    expect(datos.trabajadoresDe(semana2).single.nombre, 'Pedro');
    expect(datos.kilosTotalesSemana(semana2), 0);

    // Borrar en la semana nueva no toca la semana anterior
    datos.eliminarTrabajador(semana2, datos.trabajadoresDe(semana2).single);
    expect(datos.trabajadoresDe(semana2), isEmpty);
    expect(datos.kilosTotalesSemana(semana1), 50);
  });

  test('los datos se guardan y se vuelven a cargar', () async {
    SharedPreferences.setMockInitialValues({});
    final datos = Datos();
    datos.agregarTrabajador(semana1, 'María', '456');
    datos.ponerPeso(datos.trabajadoresDe(semana1).first, DateTime(2026, 11, 25), 30);
    await Future<void>.delayed(Duration.zero);

    final otra = Datos();
    await otra.cargar();
    expect(otra.trabajadoresDe(semana1).single.nombre, 'María');
    expect(otra.kilosTotalesSemana(semana1), 30);
    expect(otra.trabajadoresDe(semana2), isEmpty);
  });

  test('migra los datos de la versión anterior', () async {
    SharedPreferences.setMockInitialValues({
      'cosecha_cafe_v1': jsonEncode({
        'trabajadores': [
          {'id': '1', 'nombre': 'Juan', 'cedula': '789'},
        ],
        'pesos': {'1|2026-11-24': 40, '1|2026-12-01': 20},
        'precios': {'2026-11-23': 1000},
      }),
    });
    final datos = Datos();
    await datos.cargar();
    expect(datos.trabajadoresDe(semana1).single.nombre, 'Juan');
    expect(datos.kilosTotalesSemana(semana1), 40);
    expect(datos.kilosTotalesSemana(semana2), 20);
  });

  test('exporta la semana a Excel', () async {
    await initializeDateFormatting('es');
    SharedPreferences.setMockInitialValues({});
    final datos = Datos();
    datos.agregarTrabajador(semana1, 'Pedro Gómez', '1023456789');
    datos.agregarTrabajador(semana1, 'María López', '52345678');
    final ts = datos.trabajadoresDe(semana1);
    datos.ponerPeso(ts[0], DateTime(2026, 11, 23), 40);
    datos.ponerPeso(ts[0], DateTime(2026, 11, 24), 35.5);
    datos.ponerPeso(ts[1], DateTime(2026, 11, 24), 60);
    datos.ponerPrecio(semana1, 1200);

    final bytes = crearExcelSemana(datos, semana1);
    final ruta = Platform.environment['EXCEL_PRUEBA'];
    if (ruta != null) File(ruta).writeAsBytesSync(bytes);

    final leido = Excel.decodeBytes(bytes);
    final hoja = leido['Semana 23-11-2026'];
    String? texto(int c, int f) => hoja.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: f)).value?.toString();
    expect(texto(0, 4), 'Trabajador');
    expect(texto(0, 5), 'Pedro Gómez');
    expect(texto(1, 5), '1023456789');
    expect(texto(9, 5), '75.5'); // total kg Pedro
    expect(double.parse(texto(10, 5)!), 90600); // 75.5 * 1200
    expect(texto(0, 7), 'TOTAL');
    expect(texto(9, 7), '135.5');
    expect(nombreArchivoExcel(semana1), 'Cosecha_Cafe_semana_2026-11-23.xlsx');
  });
}
