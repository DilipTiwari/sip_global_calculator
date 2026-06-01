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
    'United Kingdom': [
      'England',
      'Scotland',
      'Wales',
      'Northern Ireland',
      'Other'
    ],
    'Canada': ['Ontario', 'British Columbia', 'Alberta', 'Quebec', 'Other'],
    'Australia': [
      'New South Wales',
      'Victoria',
      'Queensland',
      'Western Australia',
      'Other'
    ],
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
      _showMessage(
          'Enter your registered email ID first, then tap Forgot password.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      await _authService.sendPasswordResetEmail(email);
      _showMessage(
          'Password reset link sent to $email. Please check inbox/spam folder.');
    } catch (e) {
      _showMessage(_friendlyAuthError(e.toString()));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _friendlyAuthError(String error) {
    if (error.contains('email-already-in-use'))
      return 'This email is already registered. Please login.';
    if (error.contains('invalid-email'))
      return 'Please enter a valid email address.';
    if (error.contains('weak-password'))
      return 'Password is too weak. Use at least 6 characters.';
    if (error.contains('user-not-found'))
      return 'No account found with this email ID.';
    if (error.contains('too-many-requests'))
      return 'Too many attempts. Please wait and try again.';
    if (error.contains('wrong-password') ||
        error.contains('invalid-credential')) {
      return 'Email or password is incorrect.';
    }
    return 'Something went wrong. Please try again.';
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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
                        _isSignup
                            ? 'Create your free account'
                            : 'Login to access unlimited calculations',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                          'Guest users get 3 free calculations. Login unlocks unlimited calculations.'),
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
                            if (value == null || value.trim().length < 2)
                              return 'Please enter your full name.';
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
                              .map((country) => DropdownMenuItem(
                                  value: country, child: Text(country)))
                              .toList(),
                          onChanged: _onCountryChanged,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: stateOptions.contains(_stateName)
                              ? _stateName
                              : stateOptions.first,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'State / Region',
                            prefixIcon: Icon(Icons.location_city),
                          ),
                          items: stateOptions
                              .map((state) => DropdownMenuItem(
                                  value: state, child: Text(state)))
                              .toList(),
                          onChanged: (value) => setState(
                              () => _stateName = value ?? stateOptions.first),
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
                          if (value == null || !value.contains('@'))
                            return 'Please enter a valid email.';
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
                          if (value == null || value.length < 6)
                            return 'Password must be at least 6 characters.';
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
                          onChanged: (value) =>
                              setState(() => _accepted = value ?? false),
                          title: const Text(
                              'I agree to use this calculator for education/planning only.'),
                          subtitle: const Text(
                              'Your profile details are saved in Firebase for app account management. Password is handled securely by Firebase Auth and is not stored as plain text.'),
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
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(_isSignup ? 'Create account' : 'Login'),
                      ),
                      TextButton(
                        onPressed: _isLoading
                            ? null
                            : () => setState(() => _isSignup = !_isSignup),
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
