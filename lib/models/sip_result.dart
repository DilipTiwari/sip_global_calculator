class SipYearPoint {
  const SipYearPoint({
    required this.year,
    required this.totalInvested,
    required this.futureValue,
    this.inflationAdjustedValue,
  });

  final int year;
  final double totalInvested;
  final double futureValue;
  final double? inflationAdjustedValue;
}

class SipResult {
  const SipResult({
    required this.monthlyInvestment,
    required this.durationYears,
    required this.expectedAnnualReturn,
    required this.stepUpAnnualPercent,
    required this.currencyCode,
    required this.totalInvested,
    required this.estimatedReturns,
    required this.futureValue,
    required this.inflationEnabled,
    this.inflationRate,
    this.inflationAdjustedValue,
    required this.yearlyPoints,
  });

  final double monthlyInvestment;
  final int durationYears;
  final double expectedAnnualReturn;
  final double stepUpAnnualPercent;
  final String currencyCode;
  final double totalInvested;
  final double estimatedReturns;
  final double futureValue;
  final bool inflationEnabled;
  final double? inflationRate;
  final double? inflationAdjustedValue;
  final List<SipYearPoint> yearlyPoints;

  Map<String, dynamic> toMap() => {
        'monthlyInvestment': monthlyInvestment,
        'durationYears': durationYears,
        'expectedAnnualReturn': expectedAnnualReturn,
        'stepUpAnnualPercent': stepUpAnnualPercent,
        'currencyCode': currencyCode,
        'totalInvested': totalInvested,
        'estimatedReturns': estimatedReturns,
        'futureValue': futureValue,
        'inflationEnabled': inflationEnabled,
        'inflationRate': inflationRate,
        'inflationAdjustedValue': inflationAdjustedValue,
        'createdAt': DateTime.now().toIso8601String(),
      };
}
