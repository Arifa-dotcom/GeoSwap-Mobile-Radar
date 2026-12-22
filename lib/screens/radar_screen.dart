import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/barter_item.dart';
import '../services/barter_store.dart';
import '../theme/app_theme.dart';

class RadarScreen extends StatefulWidget {
  const RadarScreen({super.key});

  @override
  State<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends State<RadarScreen> {
  double _radiusKm = 5;
  LatLng? _center;
  String? _error;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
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
      final center = LatLng(position.latitude, position.longitude);
      await BarterStore.instance.refreshDiscover(
        latitude: center.latitude,
        longitude: center.longitude,
        radiusKm: _radiusKm,
      );
      await BarterStore.instance.updateUserLocation(
        center.latitude,
        center.longitude,
      );
      if (!mounted) return;
      setState(() => _center = center);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<BarterItem>>(
      valueListenable: BarterStore.instance.items,
      builder: (context, items, _) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  const Text('Search radius'),
                  Expanded(
                    child: Slider(
                      value: _radiusKm,
                      min: 1,
                      max: 20,
                      divisions: 19,
                      label: '${_radiusKm.round()} km',
                      onChanged: (value) => setState(() => _radiusKm = value),
                      onChangeEnd: (_) => _refresh(),
                    ),
                  ),
                  Text('${_radiusKm.round()} km'),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Location or network unavailable: $_error',
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Retry',
                      onPressed: _isLoading ? null : _refresh,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
              ),
            SizedBox(
              height: 220,
              child: _center == null
                  ? Center(
                      child: _isLoading
                          ? const CircularProgressIndicator()
                          : const Text(
                              'Enable location to view nearby radar pins.',
                            ),
                    )
                  : FlutterMap(
                      options: MapOptions(
                        initialCenter: _center!,
                        initialZoom: 12,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.geoswap.mobile',
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: _center!,
                              width: 36,
                              height: 36,
                              child: const Icon(
                                Icons.my_location,
                                color: AppTheme.geoBlue,
                                size: 30,
                              ),
                            ),
                            for (final item in items)
                              if (item.latitude != null &&
                                  item.longitude != null)
                                Marker(
                                  point: LatLng(
                                    item.latitude!,
                                    item.longitude!,
                                  ),
                                  width: 42,
                                  height: 42,
                                  child: IconButton(
                                    tooltip: item.title,
                                    onPressed: () => showDialog<void>(
                                      context: context,
                                      builder: (context) => AlertDialog(
                                        title: Text(item.title),
                                        content: Text(
                                          '${item.category} • ${item.condition}\n${item.description}',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(context),
                                            child: const Text('Close'),
                                          ),
                                        ],
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.location_on,
                                      color: AppTheme.actionGreen,
                                      size: 38,
                                    ),
                                  ),
                                ),
                          ],
                        ),
                        const RichAttributionWidget(
                          attributions: [
                            TextSourceAttribution('OpenStreetMap contributors'),
                          ],
                        ),
                      ],
                    ),
            ),
            if (_isLoading) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: _isLoading
                          ? const SizedBox.shrink()
                          : const Text(
                              'No items nearby. Try expanding your search radius.',
                            ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return Card(
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: AppTheme.geoBlue
                                          .withOpacity(0.12),
                                      foregroundColor: AppTheme.geoBlue,
                                      child: const Icon(Icons.swap_horiz),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.title,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${item.category} • ${item.condition}',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: Colors.black54,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (item.distanceMeters != null)
                                      Text(
                                        '${(item.distanceMeters! / 1000).toStringAsFixed(1)} km',
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(item.description),
                                const SizedBox(height: 10),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.actionGreen.withOpacity(
                                      0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'Wants: ${item.desiredExchange}',
                                    style: const TextStyle(
                                      color: AppTheme.actionGreen,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
