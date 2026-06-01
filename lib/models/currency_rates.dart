class CurrencyRates {
  const CurrencyRates({
    required this.baseCode,
    required this.rates,
    required this.lastUpdatedUtc,
  });

  final String baseCode;
  final Map<String, double> rates;
  final DateTime lastUpdatedUtc;

  factory CurrencyRates.fromExchangeRateApi(Map<String, dynamic> json) {
    final ratesJson = json['rates'] as Map<String, dynamic>? ??
        json['conversion_rates'] as Map<String, dynamic>? ??
        <String, dynamic>{};

    return CurrencyRates(
      baseCode: (json['base_code'] ?? json['base'] ?? 'USD').toString(),
      rates: ratesJson.map((key, value) => MapEntry(key, (value as num).toDouble())),
      lastUpdatedUtc: DateTime.tryParse(
            json['time_last_update_utc']?.toString() ?? '',
          ) ??
          DateTime.now().toUtc(),
    );
  }
}
