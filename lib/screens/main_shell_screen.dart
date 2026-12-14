import 'package:flutter/material.dart';

import 'add_item_screen.dart';
import 'negotiation_screen.dart';
import 'radar_screen.dart';
import 'registration_screen.dart';

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _selectedIndex = 0;

  static const List<String> _titles = [
    'GeoSwap Radar',
    'List a New Item',
    'Negotiation Hub',
  ];

  static const List<Widget> _screens = [
    RadarScreen(),
    AddItemScreen(),
    NegotiationScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_selectedIndex]),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const RegistrationScreen(),
                ),
              );
            },
            icon: const Icon(Icons.person_add, color: Colors.white),
            label: const Text(
              'Register',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: _screens[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.radar), label: 'Radar'),
          NavigationDestination(
            icon: Icon(Icons.add_box_outlined),
            label: 'Add Item',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            label: 'Negotiation',
          ),
        ],
      ),
    );
  }
}
