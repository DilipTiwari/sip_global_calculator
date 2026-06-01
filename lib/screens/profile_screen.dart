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
    super.dispose();
  }

  Future<void> _logout() async {
    await _authService.logout();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _saveProfile() async {
    final name = _nameController.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter a valid full name.')));
      return;
    }
    setState(() => _isSaving = true);
    try {
      await _authService.updateProfileDetails(
          name: name, country: _country, stateName: _stateName);
      if (mounted) {
        setState(() => _isEditing = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Profile updated.')));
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
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Unable to delete account. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  void _applyData(Map<String, dynamic> data, User? user) {
    if (_initialized || _isEditing) return;
    _nameController.text =
        (data['fullName'] ?? data['displayName'] ?? user?.displayName ?? '')
            .toString();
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
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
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
                            .map((country) => DropdownMenuItem(
                                value: country, child: Text(country)))
                            .toList(),
                        onChanged: _isEditing
                            ? (value) {
                                if (value == null) return;
                                final states =
                                    countryStates[value] ?? const ['Other'];
                                setState(() {
                                  _country = value;
                                  _stateName = states.first;
                                });
                              }
                            : null,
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
                        onChanged: _isEditing
                            ? (value) => setState(
                                () => _stateName = value ?? stateOptions.first)
                            : null,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isSaving
                                  ? null
                                  : () =>
                                      setState(() => _isEditing = !_isEditing),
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
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2))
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
                      subtitle: const Text(
                          'This removes the user profile and saved calculations from Firebase.'),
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
