import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/barter_item.dart';
import '../services/api_client.dart';
import '../services/barter_store.dart';
import '../theme/app_theme.dart';

class _SwapProposal {
  final int transactionId;
  final int senderId;
  final int receiverId;
  final int offeredItemId;
  final int targetItemId;
  final String targetItemTitle;
  final String offeredItem;
  final bool isIncoming;
  String status;

  _SwapProposal({
    required this.transactionId,
    required this.senderId,
    required this.receiverId,
    required this.offeredItemId,
    required this.targetItemId,
    required this.targetItemTitle,
    required this.offeredItem,
    required this.isIncoming,
    required this.status,
  });
}

class NegotiationScreen extends StatefulWidget {
  const NegotiationScreen({super.key});

  @override
  State<NegotiationScreen> createState() => _NegotiationScreenState();
}

class _NegotiationScreenState extends State<NegotiationScreen> {
  final _offerController = TextEditingController();
  final _noteController = TextEditingController();
  final List<_SwapProposal> _proposals = [];
  List<BarterItem> _ownedItems = [];
  int? _currentUserId;
  bool _isLoggedIn = false;
  bool _isVerified = false;
  String? _selectedItemId;
  String? _selectedOfferItemId;
  String? _error;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadNegotiations();
  }

  @override
  void dispose() {
    _offerController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadNegotiations() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final profile = await BarterStore.instance.profile();
      final userId = (profile['user_id'] as num).toInt();
      final isVerified = profile['profile_status'] == 'Verified';
      if (!mounted) return;
      setState(() {
        _currentUserId = userId;
        _isLoggedIn = true;
        _isVerified = isVerified;
        if (!isVerified) {
          _ownedItems = [];
          _selectedOfferItemId = null;
          _offerController.clear();
          _proposals.clear();
          _error = 'Your account must be verified before you can manage swap offers.';
        }
      });
      if (!isVerified) return;

      final results = await Future.wait([
        BarterStore.instance.myListings(),
        BarterStore.instance.transactions(),
      ]);
      final owned = (results[0] as List<BarterItem>)
          .where((item) => item.listingStatus == 'Available')
          .toList();
      final records = results[1] as List<Map<String, dynamic>>;
      final previouslySelectedOffer = owned.where(
        (item) => item.id == _selectedOfferItemId,
      );
      final selectedOffer = previouslySelectedOffer.isNotEmpty
          ? previouslySelectedOffer.first
          : (owned.isNotEmpty ? owned.first : null);
      if (!mounted) return;
      setState(() {
        _ownedItems = owned;
        _selectedOfferItemId = selectedOffer?.id;
        _offerController.text = selectedOffer?.title ?? '';
        _proposals
          ..clear()
          ..addAll(
            records.map((record) {
              final senderId = (record['sender_id'] as num).toInt();
              return _SwapProposal(
                transactionId: (record['trans_id'] as num).toInt(),
                senderId: senderId,
                receiverId: (record['receiver_id'] as num).toInt(),
                offeredItemId: (record['item_a_id'] as num).toInt(),
                targetItemId: (record['item_b_id'] as num).toInt(),
                targetItemTitle: record['target_item'].toString(),
                offeredItem: record['offered_item'].toString(),
                isIncoming: senderId != userId,
                status: record['trans_status'].toString(),
              );
            }),
          );
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _ownedItems = [];
          _selectedOfferItemId = null;
          _offerController.clear();
          if (error is ApiException && error.statusCode == 401) {
            _isLoggedIn = false;
            _isVerified = false;
            _currentUserId = null;
            _proposals.clear();
          }
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendProposal(List<BarterItem> items) async {
    if (items.isEmpty) return;
    if (!_isLoggedIn || !_isVerified) {
      setState(
        () => _error = !_isLoggedIn
            ? 'Sign in to send a swap offer.'
            : 'Your account must be verified to send a swap offer.',
      );
      return;
    }
    final selectedItem = items.firstWhere(
      (item) => item.id == _selectedItemId,
      orElse: () => items.first,
    );
    final targetId = int.tryParse(selectedItem.id);
    final chosenOfferId =
        _selectedOfferItemId ??
        (_ownedItems.isEmpty ? null : _ownedItems.first.id);
    final ownedItem = _ownedItems.where((item) => item.id == chosenOfferId);
    final offer = ownedItem.isEmpty ? null : ownedItem.first;
    if (offer == null) {
      setState(
        () => _error = 'Sign in as a verified member and choose one of your listed items to offer.',
      );
      return;
    }
    if (targetId == null || selectedItem.ownerId == null) {
      setState(() => _error = 'The selected target listing is unavailable.');
      return;
    }
    if (selectedItem.id == offer.id) {
      setState(
        () => _error = 'Choose different items for the target and offer.',
      );
      return;
    }
    try {
      await BarterStore.instance.createProposal(
        receiverId: selectedItem.ownerId!,
        offeredItemId: int.parse(offer.id),
        targetItemId: targetId,
        note: _noteController.text.trim(),
      );
      _offerController.text = offer.title;
      _noteController.clear();
      await _loadNegotiations();
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _respond(_SwapProposal proposal, String action) async {
    try {
      final response = await BarterStore.instance.transactionAction(
        proposal.transactionId,
        action,
      );
      if (mounted) {
        setState(() {
          proposal.status = action == 'accept' ? 'Accepted' : 'Declined';
          _error = null;
        });
      }
      if (action == 'decline' &&
          response['three_way_alternatives'] != null &&
          mounted) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Alternative three-way trade'),
            content: Text(response['three_way_alternatives'].toString()),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _counterOffer(_SwapProposal proposal) async {
    final chosenOfferId =
        _selectedOfferItemId ??
        (_ownedItems.isEmpty ? null : _ownedItems.first.id);
    final owned = _ownedItems.where((item) => item.id == chosenOfferId);
    if (owned.isEmpty) {
      setState(() => _error = 'Choose one of your listed items to counter.');
      return;
    }
    try {
      await BarterStore.instance.counterProposal(
        proposal.transactionId,
        receiverId: proposal.senderId,
        offeredItemId: int.parse(owned.first.id),
        targetItemId: proposal.offeredItemId,
      );
      await _loadNegotiations();
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _openChat(_SwapProposal proposal) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _ChatDialog(transactionId: proposal.transactionId),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<BarterItem>>(
      valueListenable: BarterStore.instance.items,
      builder: (context, items, _) {
        final activeOfferId =
            _ownedItems.any((item) => item.id == _selectedOfferItemId)
            ? _selectedOfferItemId
            : (_ownedItems.isNotEmpty ? _ownedItems.first.id : null);
        final targetItems = items.where((item) {
          final isOwnedByCurrentUser =
              _currentUserId != null && item.ownerId == _currentUserId;
          final isInInventory = _ownedItems.any(
            (ownedItem) => ownedItem.id == item.id,
          );
          return !isOwnedByCurrentUser &&
              !isInInventory &&
              item.id != activeOfferId;
        }).toList();
        final activeId = targetItems.any((i) => i.id == _selectedItemId)
            ? _selectedItemId
            : (targetItems.isNotEmpty ? targetItems.first.id : null);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Propose a Swap',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'Select a radar item and send what you would like to trade.',
                style: TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: activeId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Select Item from Radar',
                  border: OutlineInputBorder(),
                ),
                items: targetItems
                    .map(
                      (item) => DropdownMenuItem(
                        value: item.id,
                        child: Text(
                          '${item.title} (Wants: ${item.desiredExchange})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: !_isLoggedIn || !_isVerified || _isLoading
                    ? null
                    : (value) => setState(() {
                        _selectedItemId = value;
                        _error = null;
                      }),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _offerController,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Your Offer Item',
                  hintText: 'Choose an item from your inventory below',
                  prefixIcon: Icon(Icons.card_giftcard_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: activeOfferId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Choose from Your Inventory',
                  border: OutlineInputBorder(),
                ),
                items: _ownedItems
                    .map(
                      (item) => DropdownMenuItem(
                        value: item.id,
                        child: Text(
                          item.title,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged:
                    !_isLoggedIn ||
                        !_isVerified ||
                        _isLoading ||
                        _ownedItems.isEmpty
                    ? null
                    : (value) {
                        setState(() {
                          _selectedOfferItemId = value;
                          final selected = _ownedItems.where(
                            (item) => item.id == value,
                          );
                          _offerController.text = selected.isEmpty
                              ? ''
                              : selected.first.title;
                          if (selected.isNotEmpty) _error = null;
                        });
                      },
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _noteController,
                decoration: const InputDecoration(
                  labelText: 'Meetup / Swap Note (Optional)',
                  hintText: 'e.g., Available near campus gate in the evening',
                  prefixIcon: Icon(Icons.chat_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed:
                    _isLoggedIn &&
                        _isVerified &&
                        _ownedItems.isNotEmpty &&
                        targetItems.isNotEmpty &&
                        !_isLoading
                    ? () => _sendProposal(targetItems)
                    : null,
                icon: const Icon(Icons.send),
                label: const Text(
                  'Send Swap Offer',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.actionGreen,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: Colors.red)),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _loadNegotiations,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Active Swap Offers',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    onPressed: _isLoading ? null : _loadNegotiations,
                    tooltip: 'Refresh offers',
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_isLoading && _proposals.isEmpty)
                const Center(child: CircularProgressIndicator())
              else if (_proposals.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No swap offers sent yet. Propose an item above to start a negotiation.',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ),
                )
              else
                ..._proposals.map(
                  (proposal) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'For: ${proposal.targetItemTitle}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              Chip(
                                label: Text(proposal.status),
                                backgroundColor: proposal.status == 'Accepted'
                                    ? AppTheme.actionGreen.withValues(
                                        alpha: 0.15,
                                      )
                                    : AppTheme.geoBlue.withValues(alpha: 0.12),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text('Offering: ${proposal.offeredItem}'),
                          if (proposal.status == 'Pending' &&
                              proposal.isIncoming) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              alignment: WrapAlignment.end,
                              spacing: 8,
                              children: [
                                TextButton(
                                  onPressed: () =>
                                      _respond(proposal, 'decline'),
                                  child: const Text('Decline'),
                                ),
                                OutlinedButton(
                                  onPressed: () => _counterOffer(proposal),
                                  child: const Text('Counter Offer'),
                                ),
                                FilledButton(
                                  onPressed: () => _respond(proposal, 'accept'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppTheme.actionGreen,
                                  ),
                                  child: const Text('Accept Swap'),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _openChat(proposal),
                              icon: const Icon(Icons.chat_outlined),
                              label: const Text('Open Chat'),
                            ),
                          ),
                        ],
                      ),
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

class _ChatDialog extends StatefulWidget {
  final int transactionId;

  const _ChatDialog({required this.transactionId});

  @override
  State<_ChatDialog> createState() => _ChatDialogState();
}

class _ChatDialogState extends State<_ChatDialog> {
  final _controller = TextEditingController();
  final List<Map<String, dynamic>> _messages = [];
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  String? _retryText;
  String? _error;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _loadChat();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _channel?.sink.close();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadChat() async {
    try {
      final messages = await BarterStore.instance.messages(
        widget.transactionId,
      );
      if (mounted) setState(() => _messages.addAll(messages));
      final token = await ApiClient.instance.token;
      if (token == null) return;
      _channel = ApiClient.instance.connectWebSocket(
        '/transactions/ws/${widget.transactionId}?token=${Uri.encodeQueryComponent(token)}',
      );
      _subscription = _channel!.stream.listen(
        (event) {
          final message = jsonDecode(event.toString()) as Map<String, dynamic>;
          if (!mounted) return;
          setState(() {
            if (!_messages.any(
              (existing) =>
                  existing['content'] == message['content'] &&
                  existing['sender_id'] == message['sender_id'],
            )) {
              _messages.add(message);
            }
            _retryText = null;
            _error = null;
          });
        },
        onError: (Object error) {
          if (mounted) {
            setState(() => _error = 'Live chat disconnected: $error');
          }
        },
      );
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _send({bool retry = false}) async {
    final content = (retry ? _retryText : _controller.text)?.trim() ?? '';
    if (content.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final channel = _channel;
      if (channel != null) {
        try {
          await channel.ready.timeout(const Duration(seconds: 4));
          channel.sink.add(jsonEncode({'content': content}));
          if (!retry) _controller.clear();
          setState(() => _retryText = null);
          return;
        } on Object {
          // Use the persisted HTTP endpoint when the live connection is unavailable.
        }
      }
      final result = await BarterStore.instance.sendMessage(
        widget.transactionId,
        content,
      );
      if (!mounted) return;
      setState(() {
        _messages.add({
          'msg_id': result['msg_id'],
          'sender_id': result['sender_id'],
          'content': content,
          'sent_at': result['sent_at'],
        });
        _retryText = null;
      });
      if (!retry) _controller.clear();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _retryText = content;
        _error = 'Message not sent. Retry when connected. $error';
      });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Swap Chat'),
      content: SizedBox(
        width: 420,
        height: 360,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                children: _messages
                    .map(
                      (message) => Align(
                        alignment: Alignment.centerLeft,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Text(message['content'].toString()),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
            if (_retryText != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _sending ? null : () => _send(retry: true),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry message'),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      hintText: 'Write a message',
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                IconButton(
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
