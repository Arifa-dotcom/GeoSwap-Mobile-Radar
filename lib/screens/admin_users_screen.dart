import 'package:flutter/material.dart';

import '../services/api_client.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  List<Map<String, dynamic>> _users = [];
  int? _approvingUserId;
  String? _error;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final users = await ApiClient.instance.pendingAdminUsers();
      if (!mounted) return;
      setState(() => _users = users);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _approveUser(Map<String, dynamic> user) async {
    final userId = (user['user_id'] as num?)?.toInt();
    if (userId == null) {
      setState(() => _error = 'Unable to approve user: missing user ID.');
      return;
    }
    setState(() {
      _approvingUserId = userId;
      _error = null;
    });
    try {
      final result = await ApiClient.instance.moderateUser(
        userId,
        action: 'Approve',
        reason: 'Verified by admin',
      );
      final approvedUser = {
        ...user,
        'profile_status': result['profile_status']?.toString() ?? 'Verified',
      };
      if (!mounted) return;
      setState(() {
        _users = [
          approvedUser,
          ..._users.where((entry) => entry['user_id'] != userId),
        ];
        _error = null;
      });
      final refreshedUsers = await ApiClient.instance.pendingAdminUsers();
      if (!mounted) return;
      setState(() {
        _users = [
          approvedUser,
          ...refreshedUsers.where((entry) => entry['user_id'] != userId),
        ];
        _error = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${user['full_name']?.toString() ?? 'User'} approved.'),
        ),
      );
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _approvingUserId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Users'),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _loadUsers,
            tooltip: 'Refresh users',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadUsers,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (_isLoading && _users.isEmpty)
              const Center(child: CircularProgressIndicator()),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            if (!_isLoading && _users.isEmpty && _error == null)
              const Center(child: Text('No pending users.')),
            ..._users.map((user) {
              final userId = (user['user_id'] as num?)?.toInt();
              final isVerified = user['profile_status'] == 'Verified';
              final isApproving = _approvingUserId == userId;
              return Card(
                child: ListTile(
                  title: Text(user['full_name']?.toString() ?? 'Unnamed user'),
                  subtitle: Text(
                    '${user['phone_number']?.toString() ?? 'No phone number'}'
                    '\nStatus: ${user['profile_status']?.toString() ?? 'Pending'}',
                  ),
                  isThreeLine: true,
                  trailing: isVerified
                      ? const Chip(
                          avatar: Icon(Icons.verified, size: 18),
                          label: Text('Verified'),
                        )
                      : FilledButton.icon(
                          onPressed: userId == null || _approvingUserId != null
                              ? null
                              : () => _approveUser(user),
                          icon: isApproving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check),
                          label: const Text('Approve'),
                        ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
