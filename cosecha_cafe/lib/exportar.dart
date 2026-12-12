import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import 'datos.dart';

String nombreArchivoPdf(DateTime lunes) => 'Pablo_semana_${DateFormat('yyyy-MM-dd').format(lunes)}.pdf';

String _mayuscula(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Crea el PDF con la tabla de viajes de la semana que empieza en [lunes].
Future<Uint8List> crearPdfSemana(Datos datos, DateTime lunes) async {
  final dias = diasDeSemana(lunes);
  final domingo = dias.last;
  final clientes = datos.trabajadoresDe(lunes);

  final pdf = pw.Document();
  final rojo = PdfColor.fromInt(0xFFC62828);
  final rojoClaro = PdfColor.fromInt(0xFFFFEBEE);

  pw.TextStyle estilo({bool negrita = false, double tam = 9, PdfColor? color}) => pw.TextStyle(
        fontSize: tam,
        fontWeight: negrita ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: color,
      );

  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      build: (context) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('Pablo · Viajes de ganado de la semana',
            style: estilo(negrita: true, tam: 18, color: rojo)),
        pw.SizedBox(height: 4),
        pw.Text(
            'Semana del ${DateFormat("d 'de' MMMM 'de' yyyy", 'es').format(lunes)} al ${DateFormat("d 'de' MMMM 'de' yyyy", 'es').format(domingo)}',
            style: estilo(tam: 11, negrita: true)),
        pw.SizedBox(height: 14),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColor.fromInt(0xFFE0E0E0), width: 0.5),
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFC62828)),
              children: [
                'Cliente',
                for (final d in dias) '${_mayuscula(DateFormat.E('es').format(d))}\n${DateFormat('dd/MM').format(d)}',
                'Viajes',
              ].map((t) => pw.Padding(
                    padding: const pw.EdgeInsets.all(4),
                    child: pw.Text(t,
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                            fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
                  )).toList(),
            ),
            for (final c in clientes)
              pw.TableRow(children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.all(4),
                  child: pw.Text(c.nombre, style: estilo(negrita: true)),
                ),
                for (final d in dias)
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(4),
                    child: pw.Text(
                      datos.viajesDe(c, d) == 0 ? '' : 'x${datos.viajesDe(c, d)}',
                      textAlign: pw.TextAlign.center,
                      style: estilo(),
                    ),
                  ),
                pw.Padding(
                  padding: const pw.EdgeInsets.all(4),
                  child: pw.Text(
                    '${datos.kilosSemana(c, lunes).round()}',
                    textAlign: pw.TextAlign.center,
                    style: estilo(negrita: true, color: rojo),
                  ),
                ),
              ]),
            pw.TableRow(
              decoration: pw.BoxDecoration(color: rojoClaro),
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.all(4),
                  child: pw.Text('TOTAL VIAJES', style: estilo(negrita: true)),
                ),
                for (final d in dias)
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(4),
                    child: pw.Text('${datos.kilosDia(d).round()}',
                        textAlign: pw.TextAlign.center, style: estilo(negrita: true)),
                  ),
                pw.Padding(
                  padding: const pw.EdgeInsets.all(4),
                  child: pw.Text('${datos.viajesTotalesSemana(lunes).round()}',
                      textAlign: pw.TextAlign.center, style: estilo(negrita: true, color: rojo)),
                ),
              ]),
          ],
        ),
        pw.SizedBox(height: 20),
        pw.Text('Exportado el ${DateFormat('d/MM/yyyy HH:mm').format(DateTime.now())}',
            style: estilo(tam: 8, color: PdfColors.grey)),
        pw.Text('Hecho por Daniel Rojas Arevalo',
            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: rojo)),
      ]),
    ),
  );

  return pdf.save();
}

/// Crea el PDF de la semana y abre el menú de compartir del celular
/// (WhatsApp, Drive, Archivos...). En el navegador lo descarga.
Future<ShareResult> compartirPdfSemana(Datos datos, DateTime lunes) async {
  final nombre = nombreArchivoPdf(lunes);
  final bytes = await crearPdfSemana(datos, lunes);
  return SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, name: nombre, mimeType: 'application/pdf')],
    fileNameOverrides: [nombre],
    title: 'Pablo',
    subject: 'Viajes de la semana del ${DateFormat('dd/MM/yyyy').format(lunes)}',
    downloadFallbackEnabled: true,
  ));
}
