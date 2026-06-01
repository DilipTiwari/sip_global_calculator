class InflationRate {
  const InflationRate({
    required this.countryCode,
    required this.countryName,
    required this.year,
    required this.value,
  });

  final String countryCode;
  final String countryName;
  final int year;
  final double value;
}
