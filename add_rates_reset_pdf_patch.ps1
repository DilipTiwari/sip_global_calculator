# Adds/updates three features for SIP Global Calculator:
# 1) World Currency Rates opens its own rates screen
# 2) Forgot password recovery link on Login screen
# 3) Share SIP result as PDF or text
# Run this file from the Flutter project root folder: sip_global_calculator

$ErrorActionPreference = "Stop"

function Require-File($Path) {
  if (!(Test-Path $Path)) { throw "Required file not found: $Path. Run this script from the Flutter project root folder." }
}

Require-File "pubspec.yaml"
Require-File "lib/screens/home_screen.dart"
Require-File "lib/screens/login_screen.dart"
Require-File "lib/screens/sip_calculator_screen.dart"
Require-File "lib/services/auth_service.dart"
Require-File "lib/services/currency_service.dart"
Require-File "lib/models/sip_result.dart"
Require-File "lib/widgets/ad_banner.dart"

Write-Host "Adding PDF/share packages..." -ForegroundColor Cyan
flutter pub add pdf printing share_plus

Write-Host "Updating AuthService with password reset..." -ForegroundColor Cyan
@'
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;
  bool get isLoggedIn => _auth.currentUser != null;

  Future<UserCredential> signUp({
    required String name,
    required String email,
    required String password,
    required String country,
    required String stateName,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await credential.user?.updateDisplayName(name.trim());
    await _upsertUserDocument(
      credential.user!,
      name: name.trim(),
      country: country.trim(),
      stateName: stateName.trim(),
      isNewUser: true,
    );
    return credential;
  }

  Future<UserCredential> login({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    if (credential.user != null) {
      await _upsertUserDocument(credential.user!, isNewUser: false);
    }
    return credential;
  }

  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> updateProfileDetails({
    required String name,
    required String country,
    required String stateName,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;
    await user.updateDisplayName(name.trim());
    await _firestore.collection('users').doc(user.uid).set({
      'uid': user.uid,
      'email': user.email,
      'displayName': name.trim(),
      'fullName': name.trim(),
      'country': country.trim(),
      'state': stateName.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> logout() => _auth.signOut();

  Future<void> saveCalculation(Map<String, dynamic> calculation) async {
    final user = _auth.currentUser;
    if (user == null) return;
    await _firestore.collection('users').doc(user.uid).collection('calculations').add({
      ...calculation,
      'createdAtServer': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteAccountAndData() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final calculations = await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('calculations')
        .limit(200)
        .get();

    final batch = _firestore.batch();
    for (final doc in calculations.docs) {
      batch.delete(doc.reference);
    }
    batch.delete(_firestore.collection('users').doc(user.uid));
    await batch.commit();
    await user.delete();
  }

  Future<void> _upsertUserDocument(
    User user, {
    String? name,
    String? country,
    String? stateName,
    required bool isNewUser,
  }) async {
    final ref = _firestore.collection('users').doc(user.uid);
    final snapshot = await ref.get();
    final data = <String, dynamic>{
      'uid': user.uid,
      'email': user.email,
      'displayName': name ?? user.displayName,
      'fullName': name ?? user.displayName,
      'emailVerified': user.emailVerified,
      'lastLoginAt': FieldValue.serverTimestamp(),
      'authProvider': 'email_password',
      'sourceApp': 'SIP Global Calculator',
    };

    if (country != null && country.isNotEmpty) data['country'] = country;
    if (stateName != null && stateName.isNotEmpty) data['state'] = stateName;

    if (!snapshot.exists || isNewUser) {
      data.addAll({
        'createdAt': FieldValue.serverTimestamp(),
        'acceptedTerms': true,
      });
    }

    await ref.set(data, SetOptions(merge: true));
  }
}
'@ | Set-Content -Path "lib/services/auth_service.dart" -Encoding UTF8

Write-Host "Creating currency rates screen..." -ForegroundColor Cyan
@'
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
      final rates = await _currencyService.getLatestRates(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _rates = rates;
        if (!rates.rates.containsKey(_fromCurrency)) _fromCurrency = rates.baseCode;
        if (!rates.rates.containsKey(_toCurrency)) _toCurrency = rates.rates.keys.first;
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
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
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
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
                            .map((code) => DropdownMenuItem(value: code, child: Text(currencyLabel(code))))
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
                            .map((code) => DropdownMenuItem(value: code, child: Text(currencyLabel(code))))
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
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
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
                const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
              else
                ...filteredCodes.map((code) {
                  final rate = rates.rates[code] ?? 0;
                  final symbol = currencySymbol(code);
                  return Card(
                    elevation: 0,
                    child: ListTile(
                      leading: CircleAvatar(child: Text(code.length >= 2 ? code.substring(0, 2) : code)),
                      title: Text(currencyLabel(code)),
                      subtitle: Text('1 ${rates.baseCode} = ${rate.toStringAsFixed(4)} $code'),
                      trailing: Text(symbol, style: Theme.of(context).textTheme.titleMedium),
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
'@ | Set-Content -Path "lib/screens/currency_rates_screen.dart" -Encoding UTF8

Write-Host "Updating home screen navigation..." -ForegroundColor Cyan
@'
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import 'currency_rates_screen.dart';
import 'login_screen.dart';
import 'profile_screen.dart';
import 'sip_calculator_screen.dart';

class HomeScreen extends StatelessWidget {
  HomeScreen({super.key});

  final _authService = AuthService();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authService.authStateChanges,
      builder: (context, snapshot) {
        final user = snapshot.data;
        final isLoggedIn = user != null;

        return Scaffold(
          appBar: AppBar(
            title: const Text('SIP Global Calculator'),
            actions: [
              IconButton(
                tooltip: isLoggedIn ? 'Profile' : 'Login',
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => isLoggedIn ? const ProfileScreen() : const LoginScreen(),
                    ),
                  );
                },
                icon: Icon(isLoggedIn ? Icons.account_circle : Icons.login),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Plan your SIP in any currency',
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      const Text('Calculate estimated maturity, returns, step-up SIP and inflation-adjusted value.'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _FeatureTile(
                icon: Icons.calculate,
                title: 'SIP Calculator',
                subtitle: 'SIP, step-up SIP, currency, inflation adjustment and chart.',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SipCalculatorScreen()),
                ),
              ),
              _FeatureTile(
                icon: Icons.public,
                title: 'World currency rates',
                subtitle: 'Open live currency converter and exchange-rate list.',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CurrencyRatesScreen()),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Disclaimer: This app is only a calculator and education tool. Mutual fund returns are market-linked and not guaranteed. It does not provide investment advice.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
'@ | Set-Content -Path "lib/screens/home_screen.dart" -Encoding UTF8

Write-Host "Updating login screen with forgot password..." -ForegroundColor Cyan
@'
import 'package:flutter/material.dart';

import '../services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _authService = AuthService();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSignup = false;
  bool _isLoading = false;
  bool _accepted = true;
  String _country = 'India';
  String _stateName = 'Telangana';

  static const Map<String, List<String>> countryStates = {
    'India': [
      'Andhra Pradesh',
      'Telangana',
      'Karnataka',
      'Tamil Nadu',
      'Kerala',
      'Maharashtra',
      'Delhi',
      'Gujarat',
      'Rajasthan',
      'Uttar Pradesh',
      'West Bengal',
      'Other',
    ],
    'United States': ['California', 'Texas', 'New York', 'Florida', 'Other'],
    'United Arab Emirates': ['Abu Dhabi', 'Dubai', 'Sharjah', 'Other'],
    'United Kingdom': ['England', 'Scotland', 'Wales', 'Northern Ireland', 'Other'],
    'Canada': ['Ontario', 'British Columbia', 'Alberta', 'Quebec', 'Other'],
    'Australia': ['New South Wales', 'Victoria', 'Queensland', 'Western Australia', 'Other'],
    'Other': ['Other'],
  };

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _onCountryChanged(String? value) {
    if (value == null) return;
    final states = countryStates[value] ?? const ['Other'];
    setState(() {
      _country = value;
      _stateName = states.first;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isSignup && !_accepted) {
      _showMessage('Please accept the terms and privacy policy.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      if (_isSignup) {
        await _authService.signUp(
          name: _nameController.text,
          email: _emailController.text,
          password: _passwordController.text,
          country: _country,
          stateName: _stateName,
        );
      } else {
        await _authService.login(
          email: _emailController.text,
          password: _passwordController.text,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _showMessage(_friendlyAuthError(e.toString()));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _showMessage('Enter your registered email ID first, then tap Forgot password.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      await _authService.sendPasswordResetEmail(email);
      _showMessage('Password reset link sent to $email. Please check inbox/spam folder.');
    } catch (e) {
      _showMessage(_friendlyAuthError(e.toString()));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _friendlyAuthError(String error) {
    if (error.contains('email-already-in-use')) return 'This email is already registered. Please login.';
    if (error.contains('invalid-email')) return 'Please enter a valid email address.';
    if (error.contains('weak-password')) return 'Password is too weak. Use at least 6 characters.';
    if (error.contains('user-not-found')) return 'No account found with this email ID.';
    if (error.contains('too-many-requests')) return 'Too many attempts. Please wait and try again.';
    if (error.contains('wrong-password') || error.contains('invalid-credential')) {
      return 'Email or password is incorrect.';
    }
    return 'Something went wrong. Please try again.';
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final stateOptions = countryStates[_country] ?? const ['Other'];
    return Scaffold(
      appBar: AppBar(title: Text(_isSignup ? 'Create account' : 'Login')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _isSignup ? 'Create your free account' : 'Login to access unlimited calculations',
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      const Text('Guest users get 3 free calculations. Login unlocks unlimited calculations.'),
                      const SizedBox(height: 20),
                      if (_isSignup) ...[
                        TextFormField(
                          controller: _nameController,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Full name',
                            prefixIcon: Icon(Icons.person),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().length < 2) return 'Please enter your full name.';
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: _country,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Country',
                            prefixIcon: Icon(Icons.public),
                          ),
                          items: countryStates.keys
                              .map((country) => DropdownMenuItem(value: country, child: Text(country)))
                              .toList(),
                          onChanged: _onCountryChanged,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: stateOptions.contains(_stateName) ? _stateName : stateOptions.first,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'State / Region',
                            prefixIcon: Icon(Icons.location_city),
                          ),
                          items: stateOptions
                              .map((state) => DropdownMenuItem(value: state, child: Text(state)))
                              .toList(),
                          onChanged: (value) => setState(() => _stateName = value ?? stateOptions.first),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Email ID',
                          prefixIcon: Icon(Icons.email),
                        ),
                        validator: (value) {
                          if (value == null || !value.contains('@')) return 'Please enter a valid email.';
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Password',
                          prefixIcon: Icon(Icons.lock),
                        ),
                        validator: (value) {
                          if (value == null || value.length < 6) return 'Password must be at least 6 characters.';
                          return null;
                        },
                      ),
                      if (!_isSignup) ...[
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _isLoading ? null : _resetPassword,
                            child: const Text('Forgot password?'),
                          ),
                        ),
                      ],
                      if (_isSignup) ...[
                        const SizedBox(height: 12),
                        CheckboxListTile(
                          value: _accepted,
                          onChanged: (value) => setState(() => _accepted = value ?? false),
                          title: const Text('I agree to use this calculator for education/planning only.'),
                          subtitle: const Text('Your profile details are saved in Firebase for app account management. Password is handled securely by Firebase Auth and is not stored as plain text.'),
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _isLoading ? null : _submit,
                        child: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(_isSignup ? 'Create account' : 'Login'),
                      ),
                      TextButton(
                        onPressed: _isLoading ? null : () => setState(() => _isSignup = !_isSignup),
                        child: Text(
                          _isSignup
                              ? 'Already have an account? Login'
                              : 'New user? Create account for unlimited access',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
'@ | Set-Content -Path "lib/screens/login_screen.dart" -Encoding UTF8

Write-Host "Creating result export service..." -ForegroundColor Cyan
@'
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../constants/currency_catalog.dart';
import '../models/sip_result.dart';

class ResultExportService {
  static String _money(String currencyCode, double value) {
    final formatter = NumberFormat.currency(
      symbol: currencySymbol(currencyCode),
      decimalDigits: 0,
    );
    return formatter.format(value);
  }

  static String buildSummaryText(SipResult result) {
    final buffer = StringBuffer()
      ..writeln('SIP Global Calculator Result')
      ..writeln('Generated at: ${DateFormat.yMMMd().add_jm().format(DateTime.now())}')
      ..writeln('')
      ..writeln('Currency: ${result.currencyCode}')
      ..writeln('Monthly SIP amount: ${_money(result.currencyCode, result.monthlyInvestment)}')
      ..writeln('Duration: ${result.durationYears} years')
      ..writeln('Expected annual return: ${result.expectedAnnualReturn.toStringAsFixed(2)}%')
      ..writeln('Annual SIP step-up: ${result.stepUpAnnualPercent.toStringAsFixed(2)}%')
      ..writeln('')
      ..writeln('Total invested: ${_money(result.currencyCode, result.totalInvested)}')
      ..writeln('Estimated returns: ${_money(result.currencyCode, result.estimatedReturns)}')
      ..writeln('Estimated maturity value: ${_money(result.currencyCode, result.futureValue)}');

    if (result.inflationEnabled && result.inflationAdjustedValue != null) {
      buffer
        ..writeln('Inflation rate used: ${result.inflationRate?.toStringAsFixed(2) ?? '-'}%')
        ..writeln('Inflation-adjusted value: ${_money(result.currencyCode, result.inflationAdjustedValue!)}');
    }

    buffer
      ..writeln('')
      ..writeln('Disclaimer: This is only an educational calculator. Returns are market-linked and not guaranteed.');
    return buffer.toString();
  }

  static Future<Uint8List> buildPdfBytes(SipResult result) async {
    final pdf = pw.Document();
    final generatedAt = DateFormat.yMMMd().add_jm().format(DateTime.now());

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Text('SIP Global Calculator Result', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Text('Generated at: $generatedAt'),
          pw.SizedBox(height: 18),
          _sectionTitle('Inputs'),
          _row('Currency', result.currencyCode),
          _row('Monthly SIP amount', _money(result.currencyCode, result.monthlyInvestment)),
          _row('Duration', '${result.durationYears} years'),
          _row('Expected annual return', '${result.expectedAnnualReturn.toStringAsFixed(2)}%'),
          _row('Annual SIP step-up', '${result.stepUpAnnualPercent.toStringAsFixed(2)}%'),
          pw.SizedBox(height: 14),
          _sectionTitle('Result Summary'),
          _row('Total invested', _money(result.currencyCode, result.totalInvested)),
          _row('Estimated returns', _money(result.currencyCode, result.estimatedReturns)),
          _row('Estimated maturity value', _money(result.currencyCode, result.futureValue)),
          if (result.inflationEnabled && result.inflationAdjustedValue != null) ...[
            _row('Inflation rate used', '${result.inflationRate?.toStringAsFixed(2) ?? '-'}%'),
            _row('Inflation-adjusted value', _money(result.currencyCode, result.inflationAdjustedValue!)),
          ],
          pw.SizedBox(height: 14),
          _sectionTitle('Year-wise projection'),
          pw.Table.fromTextArray(
            headers: ['Year', 'Invested', 'Maturity', if (result.inflationEnabled) 'Inflation adjusted'],
            data: result.yearlyPoints.map((point) {
              return [
                point.year.toString(),
                _money(result.currencyCode, point.totalInvested),
                _money(result.currencyCode, point.futureValue),
                if (result.inflationEnabled) point.inflationAdjustedValue == null ? '-' : _money(result.currencyCode, point.inflationAdjustedValue!),
              ];
            }).toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            cellAlignment: pw.Alignment.centerLeft,
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'Disclaimer: This is only an educational calculator. Returns are market-linked and not guaranteed. This is not investment advice.',
            style: const pw.TextStyle(fontSize: 10),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static pw.Widget _sectionTitle(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Text(text, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
      );

  static pw.Widget _row(String label, String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(width: 170, child: pw.Text(label, style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
            pw.Expanded(child: pw.Text(value)),
          ],
        ),
      );

  static Future<void> sharePdf(SipResult result) async {
    final bytes = await buildPdfBytes(result);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'sip_result_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }

  static Future<void> shareText(SipResult result) async {
    await Share.share(buildSummaryText(result), subject: 'SIP Calculator Result');
  }
}
'@ | Set-Content -Path "lib/services/result_export_service.dart" -Encoding UTF8

Write-Host "Updating SIP calculator screen with PDF/text share buttons..." -ForegroundColor Cyan
@'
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
      _showMessage('Currency rates could not be loaded. The calculator can still work manually.');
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
          final latest = await _inflationService.getLatestInflationRate(_countryController.text);
          if (latest == null) throw Exception('No latest inflation data found for this country code.');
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
        content: const Text('Please login to access unlimited calculations. You have used your 3 free guest calculations.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoginScreen()));
            },
            child: const Text('Login / Create account'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  List<String> get _currencyCodes {
    final apiCodes = _currencyRates?.rates.keys.toList() ?? currencyCatalog.keys.toList();
    apiCodes.sort();
    if (!apiCodes.contains(_selectedCurrency)) apiCodes.insert(0, _selectedCurrency);
    return apiCodes;
  }

  String _formatMoney(double value) {
    final info = currencyCatalog[_selectedCurrency];
    final formatter = NumberFormat.currency(symbol: info?.symbol ?? '$_selectedCurrency ', decimalDigits: 0);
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
                    Text('Currency rates', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    if (_isLoadingRates) ...[
                      const SizedBox(height: 12),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      Text('Fetching latest currency rates...', style: Theme.of(context).textTheme.bodySmall),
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
                        decoration: const InputDecoration(labelText: 'Currency', prefixIcon: Icon(Icons.public)),
                        items: _currencyCodes
                            .map((code) => DropdownMenuItem(value: code, child: Text(currencyLabel(code), overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (value) {
                          if (value != null) setState(() => _selectedCurrency = value);
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _monthlyController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Monthly SIP amount', prefixIcon: Icon(Icons.payments)),
                        validator: _positiveNumberValidator,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _yearsController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Duration in years', prefixIcon: Icon(Icons.calendar_month)),
                        validator: (value) {
                          final parsed = int.tryParse(value?.trim() ?? '');
                          if (parsed == null || parsed <= 0) return 'Enter valid years.';
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _returnController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Expected annual return %', prefixIcon: Icon(Icons.trending_up)),
                        validator: _nonNegativeNumberValidator,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _stepUpController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Annual SIP step-up %', prefixIcon: Icon(Icons.add_chart)),
                        validator: _nonNegativeNumberValidator,
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        value: _inflationEnabled,
                        onChanged: (value) => setState(() => _inflationEnabled = value),
                        title: const Text('Inflation adjustment'),
                        subtitle: const Text('Turn on to show real future value after inflation.'),
                      ),
                      if (_inflationEnabled) ...[
                        CheckboxListTile(
                          value: _useLatestInflation,
                          onChanged: (value) => setState(() => _useLatestInflation = value ?? false),
                          title: const Text('Use latest available country inflation rate'),
                          subtitle: const Text('Inflation data is usually annual/monthly, not live like currency rates.'),
                        ),
                        if (_useLatestInflation)
                          TextFormField(
                            controller: _countryController,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(labelText: 'Country code for inflation, e.g. IN, US, GB', prefixIcon: Icon(Icons.flag)),
                            validator: (value) {
                              if (!_inflationEnabled || !_useLatestInflation) return null;
                              if (value == null || value.trim().length < 2) return 'Enter ISO country code.';
                              return null;
                            },
                          )
                        else
                          TextFormField(
                            controller: _manualInflationController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Manual inflation rate %', prefixIcon: Icon(Icons.percent)),
                            validator: _nonNegativeNumberValidator,
                          ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _isCalculating ? null : _calculate,
                          icon: _isCalculating
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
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
              _ResultSection(result: _result!, formatMoney: _formatMoney, latestInflation: _latestInflation),
              _ShareResultCard(isSharing: _isSharing, onSharePdf: _sharePdf, onShareText: _shareText),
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
  const _ResultSection({required this.result, required this.formatMoney, required this.latestInflation});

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
          subtitle: 'At ${result.expectedAnnualReturn.toStringAsFixed(2)}% expected annual return',
          icon: Icons.account_balance_wallet,
        ),
        SummaryCard(title: 'Total invested', value: formatMoney(result.totalInvested), icon: Icons.savings),
        SummaryCard(title: 'Estimated returns', value: formatMoney(result.estimatedReturns), icon: Icons.auto_graph),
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
  const _ShareResultCard({required this.isSharing, required this.onSharePdf, required this.onShareText});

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
            Text('Share result', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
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
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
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
'@ | Set-Content -Path "lib/screens/sip_calculator_screen.dart" -Encoding UTF8

Write-Host "Formatting and fetching packages..." -ForegroundColor Cyan
dart format lib/screens/home_screen.dart lib/screens/currency_rates_screen.dart lib/screens/login_screen.dart lib/screens/sip_calculator_screen.dart lib/services/auth_service.dart lib/services/result_export_service.dart
flutter pub get

Write-Host "Patch completed successfully." -ForegroundColor Green
Write-Host "Now run: flutter run -d b0868256" -ForegroundColor Yellow
Write-Host "Then test World Currency Rates, Forgot password, and Share PDF/Text." -ForegroundColor Yellow
