import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../constants/currency_catalog.dart';
import '../models/currency_rates.dart';
import '../services/currency_service.dart';

class CurrencyRatesScreen extends StatefulWidget {
  const CurrencyRatesScreen({super.key});

  @override
  State<CurrencyRatesScreen> createState() => _CurrencyRatesScreenState();
}

class _CurrencyRatesScreenState extends State<CurrencyRatesScreen> {
  final _currencyService = CurrencyService();
  final _amountController = TextEditingController(text: '1');
  final _searchController = TextEditingController();

  CurrencyRates? _rates;
  bool _isLoading = false;
  String _fromCurrency = 'USD';
  String _toCurrency = 'INR';
  double? _convertedAmount;

  @override
  void initState() {
    super.initState();
    _loadRates();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRates({bool forceRefresh = false}) async {
    setState(() => _isLoading = true);
    try {
      final rates =
          await _currencyService.getLatestRates(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _rates = rates;
        if (!rates.rates.containsKey(_fromCurrency))
          _fromCurrency = rates.baseCode;
        if (!rates.rates.containsKey(_toCurrency))
          _toCurrency = rates.rates.keys.first;
      });
      _convert();
    } catch (e) {
      _showMessage(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _convert() {
    final rates = _rates;
    if (rates == null) return;
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    final fromRate = rates.rates[_fromCurrency];
    final toRate = rates.rates[_toCurrency];
    if (fromRate == null || toRate == null || fromRate == 0) return;
    setState(() => _convertedAmount = (amount / fromRate) * toRate);
  }

  List<String> get _codes {
    final codes = _rates?.rates.keys.toList() ?? currencyCatalog.keys.toList();
    codes.sort();
    return codes;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final rates = _rates;
    final query = _searchController.text.trim().toLowerCase();
    final filteredCodes = _codes.where((code) {
      final info = currencyCatalog[code];
      return query.isEmpty ||
          code.toLowerCase().contains(query) ||
          (info?.name.toLowerCase().contains(query) ?? false);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('World currency rates'),
        actions: [
          IconButton(
            tooltip: 'Refresh rates',
            onPressed: _isLoading ? null : () => _loadRates(forceRefresh: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _loadRates(forceRefresh: true),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Live exchange rates',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        rates == null
                            ? 'Fetching latest rates...'
                            : 'Base: ${rates.baseCode}. Fetched at: ${DateFormat.yMMMd().add_jm().format(rates.lastUpdatedUtc.toLocal())}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (_isLoading) ...[
                        const SizedBox(height: 12),
                        const LinearProgressIndicator(),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Currency converter',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _amountController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Amount',
                          prefixIcon: Icon(Icons.payments),
                        ),
                        onChanged: (_) => _convert(),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: _fromCurrency,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'From'),
                        items: _codes
                            .map((code) => DropdownMenuItem(
                                value: code, child: Text(currencyLabel(code))))
                            .toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _fromCurrency = value);
                          _convert();
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: _toCurrency,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'To'),
                        items: _codes
                            .map((code) => DropdownMenuItem(
                                value: code, child: Text(currencyLabel(code))))
                            .toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _toCurrency = value);
                          _convert();
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _convertedAmount == null
                            ? 'Converted value will appear here.'
                            : '${_amountController.text.trim()} $_fromCurrency = ${_convertedAmount!.toStringAsFixed(4)} $_toCurrency',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  labelText: 'Search currency',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              if (rates == null)
                const Center(
                    child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator()))
              else
                ...filteredCodes.map((code) {
                  final rate = rates.rates[code] ?? 0;
                  final symbol = currencySymbol(code);
                  return Card(
                    elevation: 0,
                    child: ListTile(
                      leading: CircleAvatar(
                          child: Text(
                              code.length >= 2 ? code.substring(0, 2) : code)),
                      title: Text(currencyLabel(code)),
                      subtitle: Text(
                          '1 ${rates.baseCode} = ${rate.toStringAsFixed(4)} $code'),
                      trailing: Text(symbol,
                          style: Theme.of(context).textTheme.titleMedium),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}
