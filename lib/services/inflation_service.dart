import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/inflation_rate.dart';

class InflationService {
  InflationService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// World Bank indicator: Inflation, consumer prices (annual %).
  /// Country code examples: IN, US, GB, AE, SG. The API returns latest annual
  /// data, not live monthly inflation.
  Future<InflationRate?> getLatestInflationRate(String countryIso2Code) async {
    final country = countryIso2Code.trim().toUpperCase();
    final uri = Uri.parse(
      'https://api.worldbank.org/v2/country/$country/indicator/FP.CPI.TOTL.ZG?format=json&per_page=80',
    );

    final response = await _client.get(uri);
    if (response.statusCode != 200) {
      throw Exception('Unable to fetch inflation data.');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! List || decoded.length < 2 || decoded[1] is! List) {
      return null;
    }

    final rows = decoded[1] as List;
    for (final row in rows) {
      if (row is Map<String, dynamic> && row['value'] != null) {
        return InflationRate(
          countryCode: country,
          countryName: row['country']?['value']?.toString() ?? country,
          year: int.tryParse(row['date'].toString()) ?? DateTime.now().year,
          value: (row['value'] as num).toDouble(),
        );
      }
    }
    return null;
  }
}
