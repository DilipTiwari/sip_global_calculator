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
                      builder: (_) => isLoggedIn
                          ? const ProfileScreen()
                          : const LoginScreen(),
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
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                          'Calculate estimated maturity, returns, step-up SIP and inflation-adjusted value.'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _FeatureTile(
                icon: Icons.calculate,
                title: 'SIP Calculator',
                subtitle:
                    'SIP, step-up SIP, currency, inflation adjustment and chart.',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                      builder: (_) => const SipCalculatorScreen()),
                ),
              ),
              _FeatureTile(
                icon: Icons.public,
                title: 'World currency rates',
                subtitle:
                    'Open live currency converter and exchange-rate list.',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                      builder: (_) => const CurrencyRatesScreen()),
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
