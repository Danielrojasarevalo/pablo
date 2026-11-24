import 'package:cosecha_cafe/datos.dart';
import 'package:cosecha_cafe/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('los trabajadores solo aparecen en la semana donde se agregaron', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await initializeDateFormatting('es');
    SharedPreferences.setMockInitialValues({});
    final datos = Datos();
    await datos.cargar();

    await tester.pumpWidget(CosechaApp(datos: datos));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // Agregar un trabajador con el botón, como lo haría el usuario
    await tester.tap(find.text('Agregar trabajador').first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextFormField).at(0), 'Pedro Gómez');
    await tester.enterText(find.byType(TextFormField).at(1), '123456');
    await tester.tap(find.text('Guardar'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Pedro Gómez'), findsWidgets, reason: 'debe aparecer en esta semana');

    // Semana siguiente: no debe aparecer
    await tester.tap(find.byTooltip('Semana siguiente'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Pedro Gómez'), findsNothing, reason: 'la semana siguiente debe estar vacía');
    expect(find.text('No hay trabajadores en esta semana'), findsOneWidget);

    // Dos semanas atrás (semana anterior a la actual): tampoco
    await tester.tap(find.byTooltip('Semana anterior'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Semana anterior'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Pedro Gómez'), findsNothing, reason: 'la semana anterior debe estar vacía');

    // Volver a esta semana: sigue ahí
    await tester.tap(find.byTooltip('Semana siguiente'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Pedro Gómez'), findsWidgets, reason: 'debe seguir guardado en su semana');
  });
}
