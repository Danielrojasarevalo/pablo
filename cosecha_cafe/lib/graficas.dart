import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'datos.dart';
import 'widgets.dart';

const coloresTrabajadores = [
  Color(0xFF2E7D32),
  Color(0xFF1E88E5),
  Color(0xFFE53935),
  Color(0xFFFB8C00),
  Color(0xFF8E24AA),
  Color(0xFF00ACC1),
  Color(0xFF6D4C41),
  Color(0xFFD81B60),
  Color(0xFF7CB342),
  Color(0xFF3949AB),
];

Color colorDe(int i) => coloresTrabajadores[i % coloresTrabajadores.length];

const _duracion = Duration(milliseconds: 750);
const _curva = Curves.easeOutCubic;

double _techo(double max) {
  if (max <= 0) return 10;
  final paso = max <= 20 ? 5.0 : (max <= 100 ? 20.0 : 50.0);
  return (max * 1.15 / paso).ceil() * paso;
}

FlTitlesData _titulos(BuildContext context, List<DateTime> dias, double maxY) {
  final cs = Theme.of(context).colorScheme;
  final estilo = TextStyle(fontSize: 11, color: cs.onSurfaceVariant, fontWeight: FontWeight.w500);
  final hoy = claveDia(DateTime.now());
  return FlTitlesData(
    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    leftTitles: AxisTitles(
      axisNameWidget: Text('kg', style: estilo),
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 38,
        interval: maxY / 5,
        getTitlesWidget: (v, meta) =>
            SideTitleWidget(meta: meta, child: Text(fmtKg.format(v), style: estilo)),
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 40,
        interval: 1,
        getTitlesWidget: (v, meta) {
          final i = v.round();
          if (i < 0 || i > 6 || v != i) return const SizedBox.shrink();
          final d = dias[i];
          final esHoy = claveDia(d) == hoy;
          return SideTitleWidget(
            meta: meta,
            child: Text(
              '${mayuscula(DateFormat.E('es').format(d))}\n${d.day}',
              textAlign: TextAlign.center,
              style: estilo.copyWith(
                color: esHoy ? cs.primary : null,
                fontWeight: esHoy ? FontWeight.w900 : null,
              ),
            ),
          );
        },
      ),
    ),
  );
}

FlGridData _rejilla(BuildContext context, double maxY, {bool verticales = false}) {
  final c = Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.6);
  return FlGridData(
    drawVerticalLine: verticales,
    horizontalInterval: maxY / 5,
    getDrawingHorizontalLine: (_) => FlLine(color: c, strokeWidth: 1, dashArray: [5, 5]),
    getDrawingVerticalLine: (_) => FlLine(color: c, strokeWidth: 1, dashArray: [5, 5]),
  );
}

FlBorderData _borde(BuildContext context) {
  final c = Theme.of(context).colorScheme.outlineVariant;
  return FlBorderData(
    show: true,
    border: Border(bottom: BorderSide(color: c), left: BorderSide(color: c)),
  );
}

/// Gráfica con todos los trabajadores juntos: una línea por trabajador.
class GraficaTodos extends StatelessWidget {
  final Datos datos;
  final DateTime lunes;
  const GraficaTodos({super.key, required this.datos, required this.lunes});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dias = diasDeSemana(lunes);
    final ts = datos.trabajadoresDe(lunes);
    if (ts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(children: [
            Icon(Icons.insights_rounded, size: 48, color: cs.outline),
            const SizedBox(height: 8),
            Text('Agregue trabajadores para ver la gráfica.', style: TextStyle(color: cs.onSurfaceVariant)),
          ]),
        ),
      );
    }
    var maxKg = 0.0;
    for (final t in ts) {
      for (final d in dias) {
        maxKg = max(maxKg, datos.peso(t, d) ?? 0);
      }
    }
    final maxY = _techo(maxKg);

    return Column(
      children: [
        SizedBox(
          height: 270,
          child: Padding(
            padding: const EdgeInsets.only(right: 8, top: 8),
            child: LineChart(
              duration: _duracion,
              curve: _curva,
              LineChartData(
                minX: 0,
                maxX: 6,
                minY: 0,
                maxY: maxY,
                titlesData: _titulos(context, dias, maxY),
                gridData: _rejilla(context, maxY, verticales: true),
                borderData: _borde(context),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => cs.inverseSurface,
                    tooltipBorderRadius: BorderRadius.circular(12),
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipItems: (spots) => spots
                        .map((s) => LineTooltipItem(
                              '${ts[s.barIndex].nombre}: ${fmtKg.format(s.y)} kg',
                              TextStyle(
                                  color: Color.lerp(colorDe(s.barIndex), Colors.white, 0.45),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12),
                            ))
                        .toList(),
                  ),
                ),
                lineBarsData: [
                  for (var i = 0; i < ts.length; i++)
                    LineChartBarData(
                      spots: [
                        for (var x = 0; x < 7; x++) FlSpot(x.toDouble(), datos.peso(ts[i], dias[x]) ?? 0),
                      ],
                      isCurved: true,
                      curveSmoothness: 0.3,
                      preventCurveOverShooting: true,
                      color: colorDe(i),
                      barWidth: 3.5,
                      isStrokeCapRound: true,
                      dotData: FlDotData(
                        getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                          radius: 4,
                          color: colorDe(i),
                          strokeWidth: 2,
                          strokeColor: cs.surfaceContainerLowest,
                        ),
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [colorDe(i).withValues(alpha: 0.18), colorDe(i).withValues(alpha: 0)],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (var i = 0; i < ts.length; i++)
              Container(
                padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                decoration: BoxDecoration(
                  color: colorDe(i).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  AvatarTrabajador(nombre: ts[i].nombre, color: colorDe(i), radio: 11),
                  const SizedBox(width: 6),
                  Text(ts[i].nombre, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                ]),
              ),
          ],
        ),
      ],
    );
  }
}

/// Gráfica de barras de un solo trabajador.
class GraficaTrabajador extends StatelessWidget {
  final Datos datos;
  final DateTime lunes;
  final Trabajador trabajador;
  final Color color;
  const GraficaTrabajador({
    super.key,
    required this.datos,
    required this.lunes,
    required this.trabajador,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dias = diasDeSemana(lunes);
    final kilos = [for (final d in dias) datos.peso(trabajador, d) ?? 0];
    final maxY = _techo(kilos.reduce(max));
    final totalKg = datos.kilosSemana(trabajador, lunes);
    final pago = totalKg * datos.precioSemana(lunes);

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 18, offset: const Offset(0, 6)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            AvatarTrabajador(nombre: trabajador.nombre, color: color, radio: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(trabajador.nombre,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                Text('C.C. ${trabajador.cedula}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Pildora(icono: Icons.scale_rounded, texto: '${fmtKg.format(totalKg)} kg', color: color),
            Pildora(icono: Icons.payments_rounded, texto: fmtPesos.format(pago), color: const Color(0xFF2E7D32)),
          ]),
          const SizedBox(height: 14),
          SizedBox(
            height: 190,
            child: BarChart(
              duration: _duracion,
              curve: _curva,
              BarChartData(
                minY: 0,
                maxY: maxY,
                titlesData: _titulos(context, dias, maxY),
                gridData: _rejilla(context, maxY),
                borderData: _borde(context),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => cs.inverseSurface,
                    tooltipBorderRadius: BorderRadius.circular(12),
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipItem: (g, _, rod, _) => BarTooltipItem(
                      '${fmtKg.format(rod.toY)} kg',
                      TextStyle(color: cs.onInverseSurface, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                barGroups: [
                  for (var x = 0; x < 7; x++)
                    BarChartGroupData(x: x, barRods: [
                      BarChartRodData(
                        toY: kilos[x],
                        width: 16,
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [color.withValues(alpha: 0.55), color],
                        ),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: maxY,
                          color: color.withValues(alpha: 0.06),
                        ),
                      ),
                    ]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
