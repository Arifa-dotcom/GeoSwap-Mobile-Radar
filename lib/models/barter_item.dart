class BarterItem {
  final String id;
  final String title;
  final String category;
  final String condition;
  final String description;
  final String desiredExchange;
  final String imageName;
  final DateTime createdAt;
  final List<String> imagePaths;
  final int? ownerId;
  final double? latitude;
  final double? longitude;
  final double? distanceMeters;
  final String listingStatus;

  const BarterItem({
    required this.id,
    required this.title,
    required this.category,
    required this.condition,
    required this.description,
    required this.desiredExchange,
    required this.imageName,
    required this.createdAt,
    this.imagePaths = const [],
    this.ownerId,
    this.latitude,
    this.longitude,
    this.distanceMeters,
    this.listingStatus = 'Available',
  });

  factory BarterItem.fromJson(Map<String, dynamic> json) {
    final paths =
        (json['image_paths'] as List<dynamic>?)
            ?.map((path) => path.toString())
            .toList() ??
        <String>[];
    final imageName = (json['imageName'] ?? json['image_path_1'] ?? '')
        .toString();
    return BarterItem(
      id: (json['id'] ?? json['item_id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      condition: (json['condition'] ?? json['item_condition'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      desiredExchange:
          (json['desiredExchange'] ?? json['desired_exchange'] ?? '')
              .toString(),
      imageName: imageName,
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      imagePaths: paths.isEmpty && imageName.isNotEmpty ? [imageName] : paths,
      ownerId: (json['owner_id'] as num?)?.toInt(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      distanceMeters: (json['distance_meters'] as num?)?.toDouble(),
      listingStatus: (json['listing_status'] ?? 'Available').toString(),
    );
  }
}
