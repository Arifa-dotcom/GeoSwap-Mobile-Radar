import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../services/api_client.dart';
import '../services/barter_store.dart';
import 'admin_users_screen.dart';
import 'registration_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _keywordController = TextEditingController();
  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _watchlists = [];
  List<Map<String, dynamic>> _matches = [];
  StreamSubscription<dynamic>? _alertSubscription;
  WebSocketChannel? _alertChannel;
  bool _isLoading = false;
  String? _error;
  String? _liveAlert;

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  @override
  void dispose() {
    _alertSubscription?.cancel();
    _alertChannel?.sink.close();
    _phoneController.dispose();
    _passwordController.dispose();
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _loadAccount() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final profile = await BarterStore.instance.profile();
      if (!mounted) return;
      setState(() => _profile = profile);
      if (profile['profile_status'] == 'Verified') {
        final watchlists = await BarterStore.instance.watchlists();
        final matches = await BarterStore.instance.matchHistory();
        if (!mounted) return;
        setState(() {
          _watchlists = watchlists;
          _matches = matches;
        });
        _connectAlerts();
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Unable to load account: $error');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _connectAlerts() {
    _alertSubscription?.cancel();
    _alertChannel?.sink.close();
    ApiClient.instance.token.then((token) {
      if (token == null || !mounted) return;
      _alertChannel = ApiClient.instance.connectWebSocket(
        '/watchlists/ws?token=${Uri.encodeQueryComponent(token)}',
      );
      _alertSubscription = _alertChannel!.stream.listen(
        (event) {
          final payload = jsonDecode(event.toString()) as Map<String, dynamic>;
          if (!mounted) return;
          setState(() {
            _liveAlert =
                '${payload['title']} • ${((payload['distance_meters'] as num) / 1000).toStringAsFixed(1)} km away';
          });
          BarterStore.instance.matchHistory().then((matches) {
            if (mounted) setState(() => _matches = matches);
          });
        },
        onError: (Object error) {
          if (mounted) {
            setState(() => _error = 'Alert connection failed: $error');
          }
        },
      );
    });
  }

  Future<void> _login() async {
    try {
      await BarterStore.instance.login(
        phoneNumber: _phoneController.text.trim(),
        password: _passwordController.text,
      );
      await _loadAccount();
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _addWatchlist() async {
    final keyword = _keywordController.text.trim();
    if (keyword.isEmpty) return;
    try {
      await BarterStore.instance.addWatchlist(keyword: keyword);
      _keywordController.clear();
      await _loadAccount();
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _logout() async {
    await ApiClient.instance.clearToken();
    _alertSubscription?.cancel();
    await _alertChannel?.sink.close();
    _alertChannel = null;
    if (!mounted) return;
    setState(() {
      _profile = null;
      _watchlists = [];
      _matches = [];
      _liveAlert = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    return RefreshIndicator(
      onRefresh: _loadAccount,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_isLoading) const LinearProgressIndicator(),
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: Colors.red)),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _loadAccount,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ),
          ],
          if (profile == null) ...[
            const Text(
              'Sign in to manage your GeoSwap profile, watchlists, and matches.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'WhatsApp Phone Number',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _login, child: const Text('Sign In')),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const RegistrationScreen(),
                ),
              ),
              child: const Text('Create an account'),
            ),
          ] else ...[
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person)),
                title: Text(
                  profile['full_name']?.toString() ?? 'GeoSwap member',
                ),
                subtitle: Text(
                  '${profile['phone_number']}\nStatus: ${profile['profile_status']}',
                ),
                isThreeLine: true,
                trailing: IconButton(
                  tooltip: 'Sign out',
                  onPressed: _logout,
                  icon: const Icon(Icons.logout),
                ),
              ),
            ),
            if (profile['account_role'] == 'Admin') ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminUsersScreen(),
                  ),
                ),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: const Text('Admin Panel'),
              ),
            ],
            if (profile['profile_status'] != 'Verified')
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                    'Your account is Pending verification. Watchlists and swap actions become available after approval.',
                  ),
                ),
              )
            else ...[
              const SizedBox(height: 10),
              const Text(
                'Watchlist',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _keywordController,
                      decoration: const InputDecoration(
                        labelText: 'Keyword to watch',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _addWatchlist,
                    tooltip: 'Add watchlist',
                    icon: const Icon(Icons.add_circle),
                  ),
                ],
              ),
              if (_watchlists.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text('No active watchlists.'),
                )
              else
                ..._watchlists.map(
                  (watch) => ListTile(
                    leading: const Icon(Icons.notifications_active_outlined),
                    title: Text(
                      watch['keyword']?.toString() ??
                          watch['category']?.toString() ??
                          'Watchlist',
                    ),
                    subtitle: Text(
                      '${((watch['radius_meters'] as num?)?.toInt() ?? 10000) ~/ 1000} km radius',
                    ),
                  ),
                ),
              if (_liveAlert != null)
                Card(
                  color: Colors.green.shade50,
                  child: ListTile(
                    leading: const Icon(Icons.notifications_active),
                    title: const Text('New nearby match'),
                    subtitle: Text(_liveAlert!),
                  ),
                ),
              const SizedBox(height: 10),
              const Text(
                'Match History',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              if (_matches.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text('Matched listings will appear here.'),
                )
              else
                ..._matches.map(
                  (match) => ListTile(
                    leading: const Icon(Icons.history),
                    title: Text(match['title']?.toString() ?? 'Nearby listing'),
                    subtitle: Text(
                      '${((match['distance_meters'] as num?)?.toDouble() ?? 0).toStringAsFixed(0)} m away',
                    ),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
