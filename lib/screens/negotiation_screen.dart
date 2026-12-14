import 'package:flutter/material.dart';

import '../models/barter_item.dart';
import '../services/barter_store.dart';
import '../theme/app_theme.dart';

class _SwapProposal {
  final String targetItemTitle;
  final String offeredItem;
  final String note;
  String status = 'Pending';

  _SwapProposal({
    required this.targetItemTitle,
    required this.offeredItem,
    required this.note,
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
  String? _selectedItemId;

  @override
  void dispose() {
    _offerController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _sendProposal(List<BarterItem> items) {
    if (items.isEmpty) return;

    final selectedItem = items.firstWhere(
      (item) => item.id == _selectedItemId,
      orElse: () => items.first,
    );
    final offerText = _offerController.text.trim();
    if (offerText.isEmpty) return;

    setState(() {
      _proposals.insert(
        0,
        _SwapProposal(
          targetItemTitle: selectedItem.title,
          offeredItem: offerText,
          note: _noteController.text.trim().isEmpty
              ? 'Open to meet nearby for exchange.'
              : _noteController.text.trim(),
        ),
      );
      _offerController.clear();
      _noteController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<BarterItem>>(
      valueListenable: BarterStore.instance.items,
      builder: (context, items, _) {
        final activeId = items.any((i) => i.id == _selectedItemId)
            ? _selectedItemId
            : (items.isNotEmpty ? items.first.id : null);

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
                items: items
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
                onChanged: (value) {
                  setState(() => _selectedItemId = value);
                },
              ),
              const SizedBox(height: 14),

              TextField(
                controller: _offerController,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Your Offer Item',
                  hintText: 'e.g., Study lamp or cycling gloves',
                  prefixIcon: Icon(Icons.card_giftcard_outlined),
                  border: OutlineInputBorder(),
                ),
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
                    items.isNotEmpty && _offerController.text.trim().isNotEmpty
                    ? () => _sendProposal(items)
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
              const SizedBox(height: 24),

              const Text(
                'Active Swap Offers',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),

              if (_proposals.isEmpty)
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
                          const SizedBox(height: 4),
                          Text(
                            proposal.note,
                            style: const TextStyle(color: Colors.black54),
                          ),
                          if (proposal.status == 'Pending') ...[
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  onPressed: () {
                                    setState(
                                      () => proposal.status = 'Declined',
                                    );
                                  },
                                  child: const Text('Decline'),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  onPressed: () {
                                    setState(
                                      () => proposal.status = 'Accepted',
                                    );
                                  },
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppTheme.actionGreen,
                                  ),
                                  child: const Text('Accept Swap'),
                                ),
                              ],
                            ),
                          ],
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
