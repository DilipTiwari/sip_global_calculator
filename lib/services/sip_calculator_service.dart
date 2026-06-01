import 'dart:math';

import '../models/sip_result.dart';

class SipCalculatorService {
  /// Iterative calculation is used instead of only a closed-form formula so
  /// annual step-up SIPs and yearly chart points stay accurate.
  SipResult calculate({
    required double monthlyInvestment,
    required int durationYears,
    required double expectedAnnualReturn,
    required double stepUpAnnualPercent,
    required String currencyCode,
    required bool inflationEnabled,
    double? inflationRate,
  }) {
    if (monthlyInvestment <= 0) {
      throw ArgumentError('Monthly investment should be greater than zero.');
    }
    if (durationYears <= 0) {
      throw ArgumentError('Duration should be at least 1 year.');
    }
    if (expectedAnnualReturn < 0) {
      throw ArgumentError('Expected return cannot be negative.');
    }
    if (stepUpAnnualPercent < 0) {
      throw ArgumentError('Step-up percentage cannot be negative.');
    }

    final monthlyReturn = expectedAnnualReturn / 100 / 12;
    final totalMonths = durationYears * 12;
    double futureValue = 0;
    double totalInvested = 0;
    final yearlyPoints = <SipYearPoint>[];

    for (var month = 1; month <= totalMonths; month++) {
      final yearIndex = ((month - 1) / 12).floor();
      final currentSip = monthlyInvestment * pow(1 + (stepUpAnnualPercent / 100), yearIndex);

      totalInvested += currentSip;
      futureValue = (futureValue + currentSip) * (1 + monthlyReturn);

      if (month % 12 == 0) {
        final year = month ~/ 12;
        final adjusted = inflationEnabled && inflationRate != null
            ? futureValue / pow(1 + inflationRate / 100, year)
            : null;
        yearlyPoints.add(
          SipYearPoint(
            year: year,
            totalInvested: totalInvested,
            futureValue: futureValue,
            inflationAdjustedValue: adjusted?.toDouble(),
          ),
        );
      }
    }

    final adjustedValue = inflationEnabled && inflationRate != null
        ? futureValue / pow(1 + inflationRate / 100, durationYears)
        : null;

    return SipResult(
      monthlyInvestment: monthlyInvestment,
      durationYears: durationYears,
      expectedAnnualReturn: expectedAnnualReturn,
      stepUpAnnualPercent: stepUpAnnualPercent,
      currencyCode: currencyCode,
      totalInvested: totalInvested,
      estimatedReturns: futureValue - totalInvested,
      futureValue: futureValue,
      inflationEnabled: inflationEnabled,
      inflationRate: inflationRate,
      inflationAdjustedValue: adjustedValue?.toDouble(),
      yearlyPoints: yearlyPoints,
    );
  }
}
