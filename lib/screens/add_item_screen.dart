import 'package:flutter/material.dart';

import '../models/barter_item.dart';
import '../services/barter_store.dart';
import '../theme/app_theme.dart';

class AddItemScreen extends StatefulWidget {
  final ValueChanged<BarterItem>? onItemCreated;

  const AddItemScreen({super.key, this.onItemCreated});

  @override
  State<AddItemScreen> createState() => _AddItemScreenState();
}

class _AddItemScreenState extends State<AddItemScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _desiredExchangeController = TextEditingController();

  static const List<String> _categories = [
    'Electronics',
    'Books & Study',
    'Clothing & Footwear',
    'Sports & Outdoors',
    'Home & Dorm',
    'Other',
  ];

  static const List<String> _conditions = ['Like New', 'Good', 'Fair'];

  String _selectedCategory = 'Electronics';
  String _selectedCondition = 'Good';
  String? _selectedPhotoName;

  bool get _isTitleValid => _titleController.text.trim().length >= 3;
  bool get _isDescriptionValid =>
      _descriptionController.text.trim().length >= 10;
  bool get _isExchangeValid =>
      _desiredExchangeController.text.trim().length >= 2;
  bool get _isPhotoValid => _selectedPhotoName != null;

  bool get _isFormValid =>
      _isTitleValid && _isDescriptionValid && _isExchangeValid && _isPhotoValid;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _desiredExchangeController.dispose();
    super.dispose();
  }

  void _pickSamplePhoto(String fileName) {
    setState(() {
      _selectedPhotoName = fileName;
    });
  }

  void _publishItem() {
    if (!_isFormValid) return;

    final newItem = BarterItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: _titleController.text.trim(),
      category: _selectedCategory,
      condition: _selectedCondition,
      description: _descriptionController.text.trim(),
      desiredExchange: _desiredExchangeController.text.trim(),
      imageName: _selectedPhotoName!,
      createdAt: DateTime.now(),
    );
    BarterStore.instance.addItem(newItem);
    widget.onItemCreated?.call(newItem);

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Item Listed on Radar'),
        content: Text(
          '"${newItem.title}" (${newItem.condition}) has been queued for local barter.\n\n'
          'Looking for: ${newItem.desiredExchange}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );

    setState(() {
      _titleController.clear();
      _descriptionController.clear();
      _desiredExchangeController.clear();
      _selectedCategory = 'Electronics';
      _selectedCondition = 'Good';
      _selectedPhotoName = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Post an Item for Swap',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'Provide clear item details, condition, photo, and what you want in exchange.',
            style: TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 20),

          // 1. Item Title
          TextField(
            controller: _titleController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Item Title',
              hintText: 'e.g., Scientific Calculator or Cycling Helmet',
              prefixIcon: const Icon(Icons.inventory_2_outlined),
              border: const OutlineInputBorder(),
              errorText: _titleController.text.isNotEmpty && !_isTitleValid
                  ? 'Enter at least 3 characters'
                  : null,
            ),
          ),
          const SizedBox(height: 16),

          // 2. Category & Condition Row
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<String>(
                  value: _selectedCategory,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 14,
                    ),
                  ),
                  items: _categories
                      .map(
                        (category) => DropdownMenuItem(
                          value: category,
                          child: Text(
                            category,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedCategory = value);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  value: _selectedCondition,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Condition',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 14,
                    ),
                  ),
                  items: _conditions
                      .map(
                        (condition) => DropdownMenuItem(
                          value: condition,
                          child: Text(
                            condition,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedCondition = value);
                    }
                  },
                ),
              ),
            ],
          ),

          // 3. Item Description
          TextField(
            controller: _descriptionController,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Description',
              hintText: 'Mention model, wear, accessories, or working state...',
              prefixIcon: const Icon(Icons.description_outlined),
              border: const OutlineInputBorder(),
              errorText:
                  _descriptionController.text.isNotEmpty && !_isDescriptionValid
                  ? 'Enter at least 10 characters'
                  : null,
            ),
          ),
          const SizedBox(height: 16),

          // 4. Desired Swap / Exchange
          TextField(
            controller: _desiredExchangeController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Desired Exchange',
              hintText: 'e.g., Programming book, headphones, or open to offers',
              prefixIcon: const Icon(Icons.swap_horiz),
              border: const OutlineInputBorder(),
              errorText:
                  _desiredExchangeController.text.isNotEmpty &&
                      !_isExchangeValid
                  ? 'Enter what you want to swap for'
                  : null,
            ),
          ),
          const SizedBox(height: 16),

          // 5. Item Photo Attachment
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(
                color: _isPhotoValid ? AppTheme.actionGreen : Colors.grey,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Item Photo (JPG/PNG)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        _isPhotoValid
                            ? Icons.check_circle
                            : Icons.image_outlined,
                        color: _isPhotoValid
                            ? AppTheme.actionGreen
                            : AppTheme.geoBlue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _selectedPhotoName ?? 'No item photo selected yet',
                        style: TextStyle(
                          color: _isPhotoValid
                              ? Colors.black87
                              : Colors.black54,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _pickSamplePhoto('item_listing.jpg'),
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('Select Photo'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // 6. Publish Button
          FilledButton.icon(
            onPressed: _isFormValid ? _publishItem : null,
            icon: const Icon(Icons.publish),
            label: const Text(
              'Publish Item Listing',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.actionGreen,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ),
    );
  }
}
