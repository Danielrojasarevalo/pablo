import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import 'datos.dart';

const _mimeXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

String nombreArchivoExcel(DateTime lunes) => 'Cosecha_Cafe_semana_${DateFormat('yyyy-MM-dd').format(lunes)}.xlsx';

String _mayuscula(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Crea el archivo de Excel (.xlsx) con la tabla de la semana que empieza en [lunes].
Uint8List crearExcelSemana(Datos datos, DateTime lunes) {
  final dias = diasDeSemana(lunes);
  final domingo = dias.last;
  final trabajadores = datos.trabajadoresDe(lunes);
  final precio = datos.precioSemana(lunes);

  final excel = Excel.createExcel();
  final nombreHoja = 'Semana ${DateFormat('dd-MM-yyyy').format(lunes)}';
  excel.rename(excel.getDefaultSheet() ?? 'Sheet1', nombreHoja);
  final hoja = excel[nombreHoja];

  // ---------- Estilos ----------
  final verde = ExcelColor.fromHexString('FF2E7D32');
  final verdeClaro = ExcelColor.fromHexString('FFE8F5E9');
  final borde = Border(borderStyle: BorderStyle.Thin, borderColorHex: ExcelColor.fromHexString('FFA5D6A7'));
  const formatoKg = CustomNumericNumFormat(formatCode: '#,##0.0');
  const formatoPesos = CustomNumericNumFormat(formatCode: '"\$" #,##0');

  CellStyle celda({
    bool negrita = false,
    ExcelColor? fondo,
    ExcelColor? letra,
    NumFormat numero = NumFormat.standard_0,
    HorizontalAlign alinear = HorizontalAlign.Left,
  }) =>
      CellStyle(
        bold: negrita,
        backgroundColorHex: fondo ?? ExcelColor.none,
        fontColorHex: letra ?? ExcelColor.black,
        numberFormat: numero,
        horizontalAlign: alinear,
        verticalAlign: VerticalAlign.Center,
        leftBorder: borde,
        rightBorder: borde,
        topBorder: borde,
        bottomBorder: borde,
      );

  void poner(int col, int fila, CellValue? valor, [CellStyle? estilo]) =>
      hoja.updateCell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: fila), valor, cellStyle: estilo);

  final ultimaCol = 2 + 7 + 1; // Trabajador, Cédula, 7 días, Total kg, A pagar
  final fSemana = DateFormat("d 'de' MMMM 'de' yyyy", 'es');

  // ---------- Encabezado del documento ----------
  poner(0, 0, TextCellValue('Cosecha de Café · Pesos de la semana'),
      CellStyle(bold: true, fontSize: 16, fontColorHex: verde));
  poner(0, 1, TextCellValue('Semana del ${fSemana.format(lunes)} al ${fSemana.format(domingo)}'),
      CellStyle(bold: true));
  poner(0, 2, TextCellValue('Precio por kilo:'), CellStyle(bold: true));
  poner(1, 2, DoubleCellValue(precio), CellStyle(bold: true, numberFormat: formatoPesos, fontColorHex: verde));

  // ---------- Encabezados de la tabla ----------
  const filaTitulos = 4;
  final estiloTitulo =
      celda(negrita: true, fondo: verde, letra: ExcelColor.white, alinear: HorizontalAlign.Center);
  final titulos = [
    'Trabajador',
    'Cédula',
    for (final d in dias) '${_mayuscula(DateFormat.E('es').format(d))} ${DateFormat('dd/MM').format(d)}',
    'Total kg',
    'A pagar',
  ];
  for (var c = 0; c < titulos.length; c++) {
    poner(c, filaTitulos, TextCellValue(titulos[c]), estiloTitulo);
  }

  // ---------- Filas de trabajadores ----------
  var fila = filaTitulos + 1;
  for (final t in trabajadores) {
    final kg = datos.kilosSemana(t, lunes);
    poner(0, fila, TextCellValue(t.nombre), celda());
    poner(1, fila, TextCellValue(t.cedula), celda());
    for (var i = 0; i < 7; i++) {
      final p = datos.peso(t, dias[i]);
      poner(2 + i, fila, p == null ? null : DoubleCellValue(p), celda(numero: formatoKg));
    }
    poner(9, fila, DoubleCellValue(kg), celda(negrita: true, numero: formatoKg));
    poner(10, fila, DoubleCellValue(kg * precio), celda(negrita: true, numero: formatoPesos, letra: verde));
    fila++;
  }

  // ---------- Fila de totales ----------
  final totalKg = datos.kilosTotalesSemana(lunes);
  final estiloTotal = celda(negrita: true, fondo: verdeClaro, numero: formatoKg);
  poner(0, fila, TextCellValue('TOTAL'), celda(negrita: true, fondo: verdeClaro));
  poner(1, fila, TextCellValue('${trabajadores.length} trabajadores'), celda(fondo: verdeClaro));
  for (var i = 0; i < 7; i++) {
    poner(2 + i, fila, DoubleCellValue(datos.kilosDia(dias[i])), estiloTotal);
  }
  poner(9, fila, DoubleCellValue(totalKg), estiloTotal);
  poner(10, fila, DoubleCellValue(totalKg * precio),
      celda(negrita: true, fondo: verdeClaro, numero: formatoPesos, letra: verde));

  // ---------- Pie ----------
  poner(0, fila + 2, TextCellValue('Exportado el ${DateFormat('d/MM/yyyy HH:mm').format(DateTime.now())}'),
      CellStyle(italic: true, fontColorHex: ExcelColor.grey));
  poner(0, fila + 3, TextCellValue('Hecho por Daniel Rojas Arevalo'), CellStyle(bold: true, fontColorHex: verde));

  // ---------- Anchos de columna ----------
  hoja.setColumnWidth(0, 26);
  hoja.setColumnWidth(1, 15);
  for (var c = 2; c < 9; c++) {
    hoja.setColumnWidth(c, 10);
  }
  hoja.setColumnWidth(9, 11);
  hoja.setColumnWidth(ultimaCol, 15);

  return Uint8List.fromList(excel.encode()!);
}

/// Crea el Excel de la semana y abre el menú de compartir del celular
/// (WhatsApp, Drive, Archivos...). En el navegador lo descarga.
Future<ShareResult> compartirExcelSemana(Datos datos, DateTime lunes) {
  final nombre = nombreArchivoExcel(lunes);
  final bytes = crearExcelSemana(datos, lunes);
  return SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, name: nombre, mimeType: _mimeXlsx)],
    fileNameOverrides: [nombre],
    title: 'Cosecha de Café',
    subject: 'Pesos de la semana del ${DateFormat('dd/MM/yyyy').format(lunes)}',
    downloadFallbackEnabled: true,
  ));
}
