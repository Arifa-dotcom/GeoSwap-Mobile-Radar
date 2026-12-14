class BarterItem {
  final String id;
  final String title;
  final String category;
  final String condition;
  final String description;
  final String desiredExchange;
  final String imageName;
  final DateTime createdAt;

  const BarterItem({
    required this.id,
    required this.title,
    required this.category,
    required this.condition,
    required this.description,
    required this.desiredExchange,
    required this.imageName,
    required this.createdAt,
  });
}
