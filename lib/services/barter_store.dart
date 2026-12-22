import 'package:flutter/foundation.dart';

import 'dart:io';

import '../models/barter_item.dart';
import 'api_client.dart';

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

  Future<Map<String, dynamic>> register({
    required String fullName,
    required String phoneNumber,
    required String password,
    required String address,
    required File displayPicture,
  }) async {
    final uploaded = await ApiClient.instance.upload(displayPicture);
    final result = await ApiClient.instance.post(
      '/auth/register',
      body: {
        'full_name': fullName,
        'phone_number': phoneNumber,
        'password': password,
        'address': address,
        'display_picture': uploaded['path'],
      },
    );
    await ApiClient.instance.saveToken(result['access_token'] as String);
    return result;
  }

  Future<Map<String, dynamic>> login({
    required String phoneNumber,
    required String password,
  }) async {
    final result = await ApiClient.instance.post(
      '/auth/login',
      body: {'phone_number': phoneNumber, 'password': password},
    );
    await ApiClient.instance.saveToken(result['access_token'] as String);
    return result;
  }

  Future<Map<String, dynamic>> profile() => ApiClient.instance.get('/auth/me');

  Future<void> updateUserLocation(double latitude, double longitude) async {
    if (await ApiClient.instance.token == null) return;
    final profile = await this.profile();
    if (profile['profile_status'] != 'Verified') return;
    await ApiClient.instance.put(
      '/users/location',
      body: {'latitude': latitude, 'longitude': longitude},
    );
  }

  Future<void> refreshDiscover({
    required double latitude,
    required double longitude,
    required double radiusKm,
  }) async {
    final response = await ApiClient.instance.get(
      '/discover',
      query: {
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
        'radius_km': radiusKm.toString(),
      },
    );
    final records = response['items'] as List<dynamic>? ?? const [];
    items.value = records
        .whereType<Map<String, dynamic>>()
        .map(BarterItem.fromJson)
        .toList();
  }

  Future<BarterItem> createListing({
    required String title,
    required String description,
    required String category,
    required String condition,
    required String desiredExchange,
    required List<File> images,
    required double latitude,
    required double longitude,
  }) async {
    if (images.length < 2) {
      throw const ApiException('Select at least two item photos');
    }
    final uploadedImages = <String>[];
    for (final image in images) {
      final response = await ApiClient.instance.upload(image);
      uploadedImages.add(response['path'] as String);
    }
    final response = await ApiClient.instance.post(
      '/listings',
      body: {
        'title': title,
        'description': description,
        'category': category,
        'item_condition': condition,
        'desired_exchange': desiredExchange,
        'image_paths': uploadedImages,
        'latitude': latitude,
        'longitude': longitude,
      },
    );
    final item = BarterItem.fromJson(response);
    addItem(item);
    return item;
  }

  Future<List<BarterItem>> myListings() async {
    final response = await ApiClient.instance.get('/listings');
    final records = response['items'] as List<dynamic>? ?? const [];
    return records
        .whereType<Map<String, dynamic>>()
        .map(BarterItem.fromJson)
        .toList();
  }

  Future<List<Map<String, dynamic>>> watchlists() async {
    final response = await ApiClient.instance.get('/watchlists');
    return (response['watchlists'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  Future<List<Map<String, dynamic>>> matchHistory() async {
    final response = await ApiClient.instance.get('/matches');
    return (response['matches'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  Future<Map<String, dynamic>> addWatchlist({
    String? keyword,
    String? category,
  }) => ApiClient.instance.post(
    '/watchlists',
    body: {'keyword': keyword, 'category': category, 'radius_meters': 10000},
  );

  Future<Map<String, dynamic>> createProposal({
    required int receiverId,
    required int offeredItemId,
    required int targetItemId,
    String? note,
  }) => ApiClient.instance.post(
    '/transactions',
    body: {
      'receiver_id': receiverId,
      'item_a_id': offeredItemId,
      'item_b_id': targetItemId,
      'note': note,
    },
  );

  Future<List<Map<String, dynamic>>> transactions() async {
    final response = await ApiClient.instance.get('/transactions');
    return (response['transactions'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  Future<Map<String, dynamic>> transactionAction(
    int transactionId,
    String action, {
    String? reason,
  }) => ApiClient.instance.post(
    '/transactions/$transactionId/$action',
    body: {'reason': reason},
  );

  Future<Map<String, dynamic>> counterProposal(
    int transactionId, {
    required int receiverId,
    required int offeredItemId,
    required int targetItemId,
  }) => ApiClient.instance.post(
    '/transactions/$transactionId/counter',
    body: {
      'receiver_id': receiverId,
      'item_a_id': offeredItemId,
      'item_b_id': targetItemId,
    },
  );

  Future<List<Map<String, dynamic>>> messages(int transactionId) async {
    final response = await ApiClient.instance.get(
      '/transactions/$transactionId/messages',
    );
    return (response['messages'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  Future<Map<String, dynamic>> sendMessage(int transactionId, String content) =>
      ApiClient.instance.post(
        '/transactions/$transactionId/messages',
        body: {'content': content},
      );
}
