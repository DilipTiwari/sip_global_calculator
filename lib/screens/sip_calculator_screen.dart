import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../constants/currency_catalog.dart';
import '../models/currency_rates.dart';
import '../models/inflation_rate.dart';
import '../models/sip_result.dart';
import '../services/ad_service.dart';
import '../services/auth_service.dart';
import '../services/currency_service.dart';
import '../services/guest_usage_service.dart';
import '../services/inflation_service.dart';
import '../services/result_export_service.dart';
import '../services/sip_calculator_service.dart';
import '../widgets/ad_banner.dart';
import '../widgets/sip_growth_chart.dart';
import '../widgets/summary_card.dart';
import 'login_screen.dart';

class SipCalculatorScreen extends StatefulWidget {
  const SipCalculatorScreen({super.key});

  @override
  State<SipCalculatorScreen> createState() => _SipCalculatorScreenState();
}

class _SipCalculatorScreenState extends State<SipCalculatorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _authService = AuthService();
  final _guestUsageService = GuestUsageService();
  final _sipCalculator = SipCalculatorService();
  final _currencyService = CurrencyService();
  final _inflationService = InflationService();
  final _adService = AdService();

  final _monthlyController = TextEditingController(text: '5000');
  final _yearsController = TextEditingController(text: '10');
  final _returnController = TextEditingController(text: '12');
  final _stepUpController = TextEditingController(text: '0');
  final _manualInflationController = TextEditingController(text: '6');
  final _countryController = TextEditingController(text: 'IN');

  CurrencyRates? _currencyRates;
  String _selectedCurrency = 'INR';
  bool _inflationEnabled = false;
  bool _useLatestInflation = false;
  InflationRate? _latestInflation;
  SipResult? _result;
  bool _isLoadingRates = false;
  bool _isCalculating = false;
  bool _isSharing = false;

  @override
  void initState() {
    super.initState();
    _adService.loadInterstitial();
    _loadInitialData();
  }

  @override
  void dispose() {
    _monthlyController.dispose();
    _yearsController.dispose();
    _returnController.dispose();
    _stepUpController.dispose();
    _manualInflationController.dispose();
    _countryController.dispose();
    _adService.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoadingRates = true);
    try {
      final rates = await _currencyService.getLatestRates();
      if (mounted) setState(() => _currencyRates = rates);
    } catch (_) {
      _showMessage(
          'Currency rates could not be loaded. The calculator can still work manually.');
    } finally {
      if (mounted) setState(() => _isLoadingRates = false);
    }
  }

  Future<void> _calculate() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isCalculating = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        final canUse = await _guestUsageService.canUseAsGuest();
        if (!canUse) {
          if (!mounted) return;
          await _showLoginRequiredDialog();
          return;
        }
      }

      double? inflationRate;
      if (_inflationEnabled) {
        if (_useLatestInflation) {
          final latest = await _inflationService
              .getLatestInflationRate(_countryController.text);
          if (latest == null)
            throw Exception(
                'No latest inflation data found for this country code.');
          _latestInflation = latest;
          inflationRate = latest.value;
        } else {
          inflationRate = double.parse(_manualInflationController.text.trim());
        }
      }

      final calculated = _sipCalculator.calculate(
        monthlyInvestment: double.parse(_monthlyController.text.trim()),
        durationYears: int.parse(_yearsController.text.trim()),
        expectedAnnualReturn: double.parse(_returnController.text.trim()),
        stepUpAnnualPercent: double.parse(_stepUpController.text.trim()),
        currencyCode: _selectedCurrency,
        inflationEnabled: _inflationEnabled,
        inflationRate: inflationRate,
      );

      if (user == null) {
        await _guestUsageService.recordGuestCalculation();
      } else {
        await _authService.saveCalculation(calculated.toMap());
      }

      if (mounted) setState(() => _result = calculated);
      _adService.onCalculationCompleted();
    } catch (e) {
      _showMessage(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isCalculating = false);
    }
  }

  Future<void> _sharePdf() async {
    final result = _result;
    if (result == null) return;
    setState(() => _isSharing = true);
    try {
      await ResultExportService.sharePdf(result);
    } catch (e) {
      _showMessage('Could not share PDF. Please try again.');
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _shareText() async {
    final result = _result;
    if (result == null) return;
    setState(() => _isSharing = true);
    try {
      await ResultExportService.shareText(result);
    } catch (e) {
      _showMessage('Could not share result. Please try again.');
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _showLoginRequiredDialog() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Login required'),
        content: const Text(
            'Please login to access unlimited calculations. You have used your 3 free guest calculations.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const LoginScreen()));
            },
            child: const Text('Login / Create account'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  List<String> get _currencyCodes {
    final apiCodes =
        _currencyRates?.rates.keys.toList() ?? currencyCatalog.keys.toList();
    apiCodes.sort();
    if (!apiCodes.contains(_selectedCurrency))
      apiCodes.insert(0, _selectedCurrency);
    return apiCodes;
  }

  String _formatMoney(double value) {
    final info = currencyCatalog[_selectedCurrency];
    final formatter = NumberFormat.currency(
        symbol: info?.symbol ?? '$_selectedCurrency ', decimalDigits: 0);
    return formatter.format(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SIP Calculator')),
      body: SafeArea(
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
                    Text('Currency rates',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    if (_isLoadingRates) ...[
                      const SizedBox(height: 12),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      Text('Fetching latest currency rates...',
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                    if (_currencyRates != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Fetched at: ${DateFormat.yMMMd().add_jm().format(_currencyRates!.lastUpdatedUtc.toLocal())}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const AppBannerAd(),
            Form(
              key: _formKey,
              child: Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      DropdownButtonFormField<String>(
                        value: _selectedCurrency,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Currency',
                            prefixIcon: Icon(Icons.public)),
                        items: _currencyCodes
                            .map((code) => DropdownMenuItem(
                                value: code,
                                child: Text(currencyLabel(code),
                                    overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (value) {
                          if (value != null)
                            setState(() => _selectedCurrency = value);
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _monthlyController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Monthly SIP amount',
                            prefixIcon: Icon(Icons.payments)),
                        validator: _positiveNumberValidator,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _yearsController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Duration in years',
                            prefixIcon: Icon(Icons.calendar_month)),
                        validator: (value) {
                          final parsed = int.tryParse(value?.trim() ?? '');
                          if (parsed == null || parsed <= 0)
                            return 'Enter valid years.';
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _returnController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Expected annual return %',
                            prefixIcon: Icon(Icons.trending_up)),
                        validator: _nonNegativeNumberValidator,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _stepUpController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Annual SIP step-up %',
                            prefixIcon: Icon(Icons.add_chart)),
                        validator: _nonNegativeNumberValidator,
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        value: _inflationEnabled,
                        onChanged: (value) =>
                            setState(() => _inflationEnabled = value),
                        title: const Text('Inflation adjustment'),
                        subtitle: const Text(
                            'Turn on to show real future value after inflation.'),
                      ),
                      if (_inflationEnabled) ...[
                        CheckboxListTile(
                          value: _useLatestInflation,
                          onChanged: (value) => setState(
                              () => _useLatestInflation = value ?? false),
                          title: const Text(
                              'Use latest available country inflation rate'),
                          subtitle: const Text(
                              'Inflation data is usually annual/monthly, not live like currency rates.'),
                        ),
                        if (_useLatestInflation)
                          TextFormField(
                            controller: _countryController,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                                labelText:
                                    'Country code for inflation, e.g. IN, US, GB',
                                prefixIcon: Icon(Icons.flag)),
                            validator: (value) {
                              if (!_inflationEnabled || !_useLatestInflation)
                                return null;
                              if (value == null || value.trim().length < 2)
                                return 'Enter ISO country code.';
                              return null;
                            },
                          )
                        else
                          TextFormField(
                            controller: _manualInflationController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Manual inflation rate %',
                                prefixIcon: Icon(Icons.percent)),
                            validator: _nonNegativeNumberValidator,
                          ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _isCalculating ? null : _calculate,
                          icon: _isCalculating
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.calculate),
                          label: const Text('Calculate'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_result != null) ...[
              const SizedBox(height: 16),
              _ResultSection(
                  result: _result!,
                  formatMoney: _formatMoney,
                  latestInflation: _latestInflation),
              _ShareResultCard(
                  isSharing: _isSharing,
                  onSharePdf: _sharePdf,
                  onShareText: _shareText),
              SipGrowthChart(points: _result!.yearlyPoints),
            ],
          ],
        ),
      ),
    );
  }

  String? _positiveNumberValidator(String? value) {
    final parsed = double.tryParse(value?.trim() ?? '');
    if (parsed == null || parsed <= 0) return 'Enter a value greater than 0.';
    return null;
  }

  String? _nonNegativeNumberValidator(String? value) {
    final parsed = double.tryParse(value?.trim() ?? '');
    if (parsed == null || parsed < 0) return 'Enter a valid value.';
    return null;
  }
}

class _ResultSection extends StatelessWidget {
  const _ResultSection(
      {required this.result,
      required this.formatMoney,
      required this.latestInflation});

  final SipResult result;
  final String Function(double value) formatMoney;
  final InflationRate? latestInflation;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SummaryCard(
          title: 'Estimated maturity value',
          value: formatMoney(result.futureValue),
          subtitle:
              'At ${result.expectedAnnualReturn.toStringAsFixed(2)}% expected annual return',
          icon: Icons.account_balance_wallet,
        ),
        SummaryCard(
            title: 'Total invested',
            value: formatMoney(result.totalInvested),
            icon: Icons.savings),
        SummaryCard(
            title: 'Estimated returns',
            value: formatMoney(result.estimatedReturns),
            icon: Icons.auto_graph),
        if (result.inflationEnabled && result.inflationAdjustedValue != null)
          SummaryCard(
            title: 'Inflation-adjusted value',
            value: formatMoney(result.inflationAdjustedValue!),
            subtitle: latestInflation == null
                ? 'Using manual inflation: ${result.inflationRate?.toStringAsFixed(2)}%'
                : 'Using ${latestInflation!.countryName} inflation ${latestInflation!.value.toStringAsFixed(2)}% for ${latestInflation!.year}',
            icon: Icons.price_change,
          ),
      ],
    );
  }
}

class _ShareResultCard extends StatelessWidget {
  const _ShareResultCard(
      {required this.isSharing,
      required this.onSharePdf,
      required this.onShareText});

  final bool isSharing;
  final VoidCallback onSharePdf;
  final VoidCallback onShareText;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Share result',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text('Share the SIP result as PDF or simple text.'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: isSharing ? null : onShareText,
                    icon: const Icon(Icons.ios_share),
                    label: const Text('Text'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: isSharing ? null : onSharePdf,
                    icon: isSharing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.picture_as_pdf),
                    label: const Text('PDF'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
