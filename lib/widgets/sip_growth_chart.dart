import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/sip_result.dart';

class SipGrowthChart extends StatelessWidget {
  const SipGrowthChart({super.key, required this.points});

  final List<SipYearPoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();

    final maxY = points
        .map((p) => p.futureValue)
        .fold<double>(0, (previous, current) => current > previous ? current : previous);

    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Growth chart',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 240,
              child: LineChart(
                LineChartData(
                  minX: 1,
                  maxX: points.last.year.toDouble(),
                  minY: 0,
                  maxY: maxY == 0 ? 1 : maxY * 1.1,
                  gridData: const FlGridData(show: true),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        interval: points.length <= 10 ? 1 : 2,
                        getTitlesWidget: (value, meta) => Text('${value.toInt()}y'),
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 48,
                        getTitlesWidget: (value, meta) {
                          if (value == 0) return const Text('0');
                          if (value >= 10000000) return Text('${(value / 10000000).toStringAsFixed(1)}Cr');
                          if (value >= 100000) return Text('${(value / 100000).toStringAsFixed(1)}L');
                          if (value >= 1000) return Text('${(value / 1000).toStringAsFixed(0)}K');
                          return Text(value.toStringAsFixed(0));
                        },
                      ),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      isCurved: true,
                      spots: points
                          .map((p) => FlSpot(p.year.toDouble(), p.futureValue))
                          .toList(),
                      barWidth: 3,
                      dotData: const FlDotData(show: false),
                    ),
                    LineChartBarData(
                      isCurved: true,
                      spots: points
                          .map((p) => FlSpot(p.year.toDouble(), p.totalInvested))
                          .toList(),
                      barWidth: 2,
                      dotData: const FlDotData(show: false),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text('Line 1: maturity value. Line 2: total invested.'),
          ],
        ),
      ),
    );
  }
}
