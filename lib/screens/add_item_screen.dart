import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../models/barter_item.dart';
import '../services/barter_store.dart';
import '../services/media_utils.dart';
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
  final List<File> _selectedPhotos = [];
  double? _latitude;
  double? _longitude;
  bool _isPublishing = false;
  String? _errorMessage;

  bool get _isTitleValid => _titleController.text.trim().length >= 3;
  bool get _isDescriptionValid =>
      _descriptionController.text.trim().length > 20;
  bool get _isExchangeValid =>
      _desiredExchangeController.text.trim().length >= 2;
  bool get _isPhotoValid => _selectedPhotos.length >= 2;
  bool get _isLocationValid => _latitude != null && _longitude != null;

  bool get _isFormValid =>
      _isTitleValid &&
      _isDescriptionValid &&
      _isExchangeValid &&
      _isPhotoValid &&
      _isLocationValid;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _desiredExchangeController.dispose();
    super.dispose();
  }

  Future<void> _pickPhotos() async {
    final picked = await ImagePicker().pickMultiImage();
    if (picked.isEmpty) return;
    try {
      final compressed = <File>[];
      for (final image in picked) {
        final extension = image.path.split('.').last.toLowerCase();
        if (!{'jpg', 'jpeg', 'png'}.contains(extension)) continue;
        compressed.add(await compressImage(image));
      }
      if (!mounted) return;
      setState(() {
        _selectedPhotos.addAll(compressed);
        _errorMessage = _selectedPhotos.length < 2
            ? 'Select at least two JPG or PNG photos.'
            : null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Could not process photos: $error');
    }
  }

  Future<void> _useCurrentLocation() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const LocationServiceDisabledException();
      }
      final position = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _errorMessage = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(
        () => _errorMessage = 'Location unavailable. Set a manual pin. $error',
      );
    }
  }

  Future<void> _setManualLocation() async {
    final latitudeController = TextEditingController(
      text: _latitude?.toString() ?? '',
    );
    final longitudeController = TextEditingController(
      text: _longitude?.toString() ?? '',
    );
    final coordinates = await showDialog<List<double>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Set Manual Map Pin'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: latitudeController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Latitude'),
            ),
            TextField(
              controller: longitudeController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Longitude'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final latitude = double.tryParse(latitudeController.text.trim());
              final longitude = double.tryParse(
                longitudeController.text.trim(),
              );
              if (latitude == null ||
                  longitude == null ||
                  latitude < -90 ||
                  latitude > 90 ||
                  longitude < -180 ||
                  longitude > 180) {
                return;
              }
              Navigator.pop(context, [latitude, longitude]);
            },
            child: const Text('Use Pin'),
          ),
        ],
      ),
    );
    latitudeController.dispose();
    longitudeController.dispose();
    if (coordinates != null && mounted) {
      setState(() {
        _latitude = coordinates[0];
        _longitude = coordinates[1];
        _errorMessage = null;
      });
    }
  }

  Future<void> _publishItem() async {
    if (!_isFormValid) return;
    setState(() {
      _isPublishing = true;
      _errorMessage = null;
    });
    try {
      final newItem = await BarterStore.instance.createListing(
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        category: _selectedCategory,
        condition: _selectedCondition,
        desiredExchange: _desiredExchangeController.text.trim(),
        images: _selectedPhotos,
        latitude: _latitude!,
        longitude: _longitude!,
      );
      if (!mounted) return;
      widget.onItemCreated?.call(newItem);
      await showDialog<void>(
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
      if (!mounted) return;
      setState(() {
        _titleController.clear();
        _descriptionController.clear();
        _desiredExchangeController.clear();
        _selectedCategory = 'Electronics';
        _selectedCondition = 'Good';
        _selectedPhotos.clear();
        _latitude = null;
        _longitude = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.toString());
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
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
                  ? 'Enter more than 20 characters'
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
                        _selectedPhotos.isEmpty
                            ? 'No item photos selected'
                            : '${_selectedPhotos.length} compressed photo(s) selected',
                        style: TextStyle(
                          color: _isPhotoValid
                              ? Colors.black87
                              : Colors.black54,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _isPublishing ? null : _pickPhotos,
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('Select Photo'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isLocationValid
                        ? 'Pin: ${_latitude!.toStringAsFixed(5)}, ${_longitude!.toStringAsFixed(5)}'
                        : 'Listing location required',
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _isPublishing ? null : _useCurrentLocation,
                        icon: const Icon(Icons.my_location),
                        label: const Text('Use GPS'),
                      ),
                      TextButton.icon(
                        onPressed: _isPublishing ? null : _setManualLocation,
                        icon: const Icon(Icons.place_outlined),
                        label: const Text('Manual Pin'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 24),

          // 6. Publish Button
          FilledButton.icon(
            onPressed: _isFormValid && !_isPublishing ? _publishItem : null,
            icon: const Icon(Icons.publish),
            label: _isPublishing
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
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
