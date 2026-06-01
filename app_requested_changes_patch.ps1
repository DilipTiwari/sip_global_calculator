# Applies the requested UI/login/profile/ad-space changes to SIP Global Calculator.
# Run this file from the Flutter project root folder: sip_global_calculator

$ErrorActionPreference = "Stop"

function Require-File($Path) {
    if (!(Test-Path $Path)) { throw "Required file not found: $Path. Run this script from the Flutter project root folder." }
}

Require-File "pubspec.yaml"
Require-File "lib/screens/home_screen.dart"
Require-File "lib/screens/login_screen.dart"
Require-File "lib/screens/sip_calculator_screen.dart"
Require-File "lib/screens/profile_screen.dart"
Require-File "lib/services/auth_service.dart"
Require-File "lib/services/guest_usage_service.dart"
Require-File "lib/widgets/ad_banner.dart"
Require-File "lib/services/ad_service.dart"

Write-Host "Updating guest free limit to 3 attempts..." -ForegroundColor Cyan
@'
import 'package:shared_preferences/shared_preferences.dart';

class GuestUsageService {
  static const int freeLimit = 3;
  static const String _guestUseCountKey = 'guest_calculation_count';

  Future<int> getGuestUseCount() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_guestUseCountKey) ?? 0;
  }

  Future<int> remainingGuestUses() async {
    final used = await getGuestUseCount();
    final remaining = freeLimit - used;
    return remaining < 0 ? 0 : remaining;
  }

  Future<bool> canUseAsGuest() async {
    final used = await getGuestUseCount();
    return used < freeLimit;
  }

  Future<int> recordGuestCalculation() async {
    final prefs = await SharedPreferences.getInstance();
    final next = (prefs.getInt(_guestUseCountKey) ?? 0) + 1;
    await prefs.setInt(_guestUseCountKey, next);
    return next;
  }

  Future<void> resetGuestCounterForTesting() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_guestUseCountKey);
  }
}
'@ | Set-Content -Path "lib/services/guest_usage_service.dart" -Encoding UTF8

Write-Host "Updating AuthService to save full name, country and state to Firestore..." -ForegroundColor Cyan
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

Write-Host "Updating ad banner to reserve banner space even when no ad is served..." -ForegroundColor Cyan
@'
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../services/ad_service.dart';

class AppBannerAd extends StatefulWidget {
  const AppBannerAd({super.key});

  @override
  State<AppBannerAd> createState() => _AppBannerAdState();
}

class _AppBannerAdState extends State<AppBannerAd> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    _bannerAd = BannerAd(
      adUnitId: AdService.bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted) setState(() => _isLoaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          if (mounted) setState(() => _isLoaded = false);
        },
      ),
    )..load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _bannerAd;
    return Center(
      child: Container(
        width: AdSize.banner.width.toDouble(),
        height: AdSize.banner.height.toDouble() + 12,
        margin: const EdgeInsets.symmetric(vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.4)),
        ),
        child: _isLoaded && ad != null
            ? SizedBox(
                width: ad.size.width.toDouble(),
                height: ad.size.height.toDouble(),
                child: AdWidget(ad: ad),
              )
            : Text(
                'Advertisement space',
                style: Theme.of(context).textTheme.bodySmall,
              ),
      ),
    );
  }
}
'@ | Set-Content -Path "lib/widgets/ad_banner.dart" -Encoding UTF8

Write-Host "Updating home screen to keep only the first two options..." -ForegroundColor Cyan
@'
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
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
              const _HeroCard(),
              const SizedBox(height: 16),
              _FeatureTile(
                icon: Icons.calculate,
                title: 'SIP Calculator',
                subtitle: 'SIP, step-up SIP, currency, inflation adjustment and chart.',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SipCalculatorScreen()),
                  );
                },
              ),
              _FeatureTile(
                icon: Icons.public,
                title: 'World currency rates',
                subtitle: 'Currency rates are fetched online and cached for fast loading.',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SipCalculatorScreen()),
                  );
                },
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

class _HeroCard extends StatelessWidget {
  const _HeroCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Plan your SIP in any currency',
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Calculate estimated maturity, returns, step-up SIP and inflation-adjusted value.',
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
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

Write-Host "Updating login screen with full name, email, password, country and state dropdowns..." -ForegroundColor Cyan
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

  String _friendlyAuthError(String error) {
    if (error.contains('email-already-in-use')) return 'This email is already registered. Please login.';
    if (error.contains('invalid-email')) return 'Please enter a valid email address.';
    if (error.contains('weak-password')) return 'Password is too weak. Use at least 6 characters.';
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
                            if (value == null || value.trim().length < 2) {
                              return 'Please enter your full name.';
                            }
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

Write-Host "Updating profile screen with editable details..." -ForegroundColor Cyan
@'
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _authService = AuthService();
  final _nameController = TextEditingController();
  bool _isDeleting = false;
  bool _isSaving = false;
  bool _isEditing = false;
  bool _initialized = false;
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
    super.dispose();
  }

  Future<void> _logout() async {
    await _authService.logout();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _saveProfile() async {
    final name = _nameController.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a valid full name.')));
      return;
    }
    setState(() => _isSaving = true);
    try {
      await _authService.updateProfileDetails(name: name, country: _country, stateName: _stateName);
      if (mounted) {
        setState(() => _isEditing = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated.')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This will delete your app account and saved calculation data. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    setState(() => _isDeleting = true);
    try {
      await _authService.deleteAccountAndData();
      if (mounted) Navigator.of(context).pop();
    } on FirebaseAuthException catch (e) {
      final message = e.code == 'requires-recent-login'
          ? 'Please logout and login again, then delete the account. Firebase requires recent login for security.'
          : 'Unable to delete account. Please try again.';
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to delete account. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  void _applyData(Map<String, dynamic> data, User? user) {
    if (_initialized || _isEditing) return;
    _nameController.text = (data['fullName'] ?? data['displayName'] ?? user?.displayName ?? '').toString();
    final savedCountry = (data['country'] ?? 'India').toString();
    final savedState = (data['state'] ?? 'Telangana').toString();
    _country = countryStates.containsKey(savedCountry) ? savedCountry : 'Other';
    final states = countryStates[_country] ?? const ['Other'];
    _stateName = states.contains(savedState) ? savedState : states.first;
    _initialized = true;
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: Text('Please login.')));
    }
    final ref = FirebaseFirestore.instance.collection('users').doc(user.uid);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: ref.snapshots(),
        builder: (context, snapshot) {
          final data = snapshot.data?.data() ?? <String, dynamic>{};
          _applyData(data, user);
          final stateOptions = countryStates[_country] ?? const ['Other'];

          return ListView(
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
                        'Your details',
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _nameController,
                        enabled: _isEditing,
                        decoration: const InputDecoration(
                          labelText: 'Full name',
                          prefixIcon: Icon(Icons.person),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: user.email ?? '',
                        enabled: false,
                        decoration: const InputDecoration(
                          labelText: 'Email ID',
                          prefixIcon: Icon(Icons.email),
                        ),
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
                        onChanged: _isEditing
                            ? (value) {
                                if (value == null) return;
                                final states = countryStates[value] ?? const ['Other'];
                                setState(() {
                                  _country = value;
                                  _stateName = states.first;
                                });
                              }
                            : null,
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
                        onChanged: _isEditing ? (value) => setState(() => _stateName = value ?? stateOptions.first) : null,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isSaving ? null : () => setState(() => _isEditing = !_isEditing),
                              icon: Icon(_isEditing ? Icons.close : Icons.edit),
                              label: Text(_isEditing ? 'Cancel' : 'Edit'),
                            ),
                          ),
                          if (_isEditing) ...[
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _isSaving ? null : _saveProfile,
                                icon: _isSaving
                                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                    : const Icon(Icons.save),
                                label: const Text('Save'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                elevation: 0,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.logout),
                      title: const Text('Logout'),
                      onTap: _logout,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.delete_forever),
                      title: const Text('Delete account and data'),
                      subtitle: const Text('This removes the user profile and saved calculations from Firebase.'),
                      onTap: _isDeleting ? null : _deleteAccount,
                    ),
                  ],
                ),
              ),
              if (_isDeleting) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
              ],
              const SizedBox(height: 16),
              Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'App owner note: User profile details are stored in Firebase Firestore under users/{uid}. Passwords are never shown or saved as plain text.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
'@ | Set-Content -Path "lib/screens/profile_screen.dart" -Encoding UTF8

Write-Host "Updating SIP calculator screen: rates-only info, 3-attempt gate, ad space, inflation inside calculator..." -ForegroundColor Cyan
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
      if (mounted) {
        setState(() {
          _currencyRates = rates;
        });
      }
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
          if (latest == null) {
            throw Exception('No latest inflation data found for this country code.');
          }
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

      if (mounted) {
        setState(() => _result = calculated);
      }
      _adService.onCalculationCompleted();
    } catch (e) {
      _showMessage(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isCalculating = false);
    }
  }

  Future<void> _showLoginRequiredDialog() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Login required'),
        content: const Text(
          'Please login to access unlimited calculations. You have used your 3 free guest calculations.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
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
    final formatter = NumberFormat.currency(
      symbol: info?.symbol ?? '$_selectedCurrency ',
      decimalDigits: 0,
    );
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
                    Text(
                      'Currency rates',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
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
                        decoration: const InputDecoration(
                          labelText: 'Currency',
                          prefixIcon: Icon(Icons.public),
                        ),
                        items: _currencyCodes
                            .map((code) => DropdownMenuItem(
                                  value: code,
                                  child: Text(currencyLabel(code), overflow: TextOverflow.ellipsis),
                                ))
                            .toList(),
                        onChanged: (value) {
                          if (value != null) setState(() => _selectedCurrency = value);
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _monthlyController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Monthly SIP amount',
                          prefixIcon: Icon(Icons.payments),
                        ),
                        validator: _positiveNumberValidator,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _yearsController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Duration in years',
                          prefixIcon: Icon(Icons.calendar_month),
                        ),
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
                        decoration: const InputDecoration(
                          labelText: 'Expected annual return %',
                          prefixIcon: Icon(Icons.trending_up),
                        ),
                        validator: _nonNegativeNumberValidator,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _stepUpController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Annual SIP step-up %',
                          prefixIcon: Icon(Icons.add_chart),
                        ),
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
                            decoration: const InputDecoration(
                              labelText: 'Country code for inflation, e.g. IN, US, GB',
                              prefixIcon: Icon(Icons.flag),
                            ),
                            validator: (value) {
                              if (!_inflationEnabled || !_useLatestInflation) return null;
                              if (value == null || value.trim().length < 2) {
                                return 'Enter ISO country code.';
                              }
                              return null;
                            },
                          )
                        else
                          TextFormField(
                            controller: _manualInflationController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Manual inflation rate %',
                              prefixIcon: Icon(Icons.percent),
                            ),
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
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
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
                latestInflation: _latestInflation,
              ),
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
  const _ResultSection({
    required this.result,
    required this.formatMoney,
    required this.latestInflation,
  });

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
        SummaryCard(
          title: 'Total invested',
          value: formatMoney(result.totalInvested),
          icon: Icons.savings,
        ),
        SummaryCard(
          title: 'Estimated returns',
          value: formatMoney(result.estimatedReturns),
          icon: Icons.auto_graph,
        ),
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
'@ | Set-Content -Path "lib/screens/sip_calculator_screen.dart" -Encoding UTF8

Write-Host "Formatting updated Dart files..." -ForegroundColor Cyan
dart format lib/services/guest_usage_service.dart lib/services/auth_service.dart lib/widgets/ad_banner.dart lib/screens/home_screen.dart lib/screens/login_screen.dart lib/screens/profile_screen.dart lib/screens/sip_calculator_screen.dart

Write-Host "Fetching packages..." -ForegroundColor Cyan
flutter pub get

Write-Host "Requested changes applied successfully." -ForegroundColor Green
Write-Host "Next: flutter run -d emulator-5554" -ForegroundColor Cyan
Write-Host "Then test: guest 3 calculations, 4th click login prompt, profile edit, banner placeholder." -ForegroundColor Cyan
