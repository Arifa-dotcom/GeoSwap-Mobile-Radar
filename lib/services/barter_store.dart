import 'package:flutter/foundation.dart';

import '../models/barter_item.dart';

class BarterStore {
  BarterStore._();

  static final BarterStore instance = BarterStore._();

  final ValueNotifier<List<BarterItem>> items = ValueNotifier<List<BarterItem>>(
    [
      BarterItem(
        id: 'seed-1',
        title: 'Scientific Calculator (fx-991ES)',
        category: 'Electronics',
        condition: 'Good',
        description: 'Works smoothly with fresh battery; great for exam prep.',
        desiredExchange: 'Programming textbook or study lamp',
        imageName: 'calculator.jpg',
        createdAt: DateTime.now().subtract(const Duration(minutes: 25)),
      ),
      BarterItem(
        id: 'seed-2',
        title: 'Commuter Bicycle Lock & Bell',
        category: 'Sports & Outdoors',
        condition: 'Like New',
        description: 'Steel cable lock with two keys plus a loud brass bell.',
        desiredExchange: 'Water bottle or cycling gloves',
        imageName: 'bike_lock.jpg',
        createdAt: DateTime.now().subtract(const Duration(hours: 1)),
      ),
      BarterItem(
        id: 'seed-3',
        title: 'Algorithm & Data Structures Notes',
        category: 'Books & Study',
        condition: 'Good',
        description:
            'Neat printed and bound revision notes with solved examples.',
        desiredExchange: 'USB flash drive or notebook bundle',
        imageName: 'study_notes.jpg',
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
    ],
  );

  void addItem(BarterItem item) {
    items.value = [item, ...items.value];
  }
}
