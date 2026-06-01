import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/currency_rates.dart';

class CurrencyService {
  CurrencyService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const String _cacheKey = 'currency_rates_cache_v1';
  static const String _cacheTimeKey = 'currency_rates_cache_time_v1';
  static const Duration _cacheDuration = Duration(hours: 12);

  /// Open endpoint. For production, replace with a paid API key provider if you
  /// need hourly/near-real-time updates and a commercial SLA.
  static const String _endpoint = 'https://open.er-api.com/v6/latest/USD';

  Future<CurrencyRates> getLatestRates({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cached = await _readCache();
      if (cached != null) return cached;
    }

    final response = await _client.get(Uri.parse(_endpoint));
    if (response.statusCode != 200) {
      final cached = await _readAnyCache();
      if (cached != null) return cached;
      throw Exception('Unable to fetch exchange rates. Please check internet.');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final rates = CurrencyRates.fromExchangeRateApi(json);
    await _writeCache(jsonEncode(json));
    return rates;
  }

  Future<double> convert({
    required double amount,
    required String fromCurrency,
    required String toCurrency,
  }) async {
    if (fromCurrency == toCurrency) return amount;
    final latest = await getLatestRates();
    final fromRate = latest.rates[fromCurrency];
    final toRate = latest.rates[toCurrency];
    if (fromRate == null || toRate == null) {
      throw Exception('Unsupported currency conversion: $fromCurrency to $toCurrency');
    }
    final amountInUsd = amount / fromRate;
    return amountInUsd * toRate;
  }

  Future<CurrencyRates?> _readCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    final timeMs = prefs.getInt(_cacheTimeKey);
    if (raw == null || timeMs == null) return null;
    final cachedAt = DateTime.fromMillisecondsSinceEpoch(timeMs);
    if (DateTime.now().difference(cachedAt) > _cacheDuration) return null;
    return CurrencyRates.fromExchangeRateApi(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<CurrencyRates?> _readAnyCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    if (raw == null) return null;
    return CurrencyRates.fromExchangeRateApi(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> _writeCache(String rawJson) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cacheKey, rawJson);
    await prefs.setInt(_cacheTimeKey, DateTime.now().millisecondsSinceEpoch);
  }
}
