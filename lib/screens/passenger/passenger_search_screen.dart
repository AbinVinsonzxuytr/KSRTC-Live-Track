import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../widgets/app_button.dart';
import '../../widgets/info_card.dart';

class PassengerSearchScreen extends StatefulWidget {
  const PassengerSearchScreen({super.key});

  @override
  State<PassengerSearchScreen> createState() => _PassengerSearchScreenState();
}

class _PassengerSearchScreenState extends State<PassengerSearchScreen> {
  final TextEditingController _startController = TextEditingController();
  final TextEditingController _destinationController = TextEditingController();

  List<String> _allStops = [];
  List<String> _startSuggestions = [];
  List<String> _destinationSuggestions = [];

  @override
  void initState() {
    super.initState();
    _loadStopsFromActiveRoutes();
  }

  @override
  void dispose() {
    _startController.dispose();
    _destinationController.dispose();
    super.dispose();
  }

  Future<void> _loadStopsFromActiveRoutes() async {
    final snapshot = await FirebaseFirestore.instance
        .collection('routes')
        .where('isActive', isEqualTo: true)
        .get();

    final Set<String> stopSet = {};

    for (final doc in snapshot.docs) {
      final data = doc.data();
      final stops = List<Map<String, dynamic>>.from(data['stops'] ?? []);
      for (final stop in stops) {
        final name = (stop['name'] ?? '').toString().trim();
        if (name.isNotEmpty) {
          stopSet.add(name);
        }
      }
    }

    setState(() {
      _allStops = stopSet.toList()..sort();
    });
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Log Out'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Log Out',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await AuthService().logout();
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
      }
    }
  }

  void _filterStartSuggestions(String value) {
    setState(() {
      if (value.trim().isEmpty) {
        _startSuggestions = [];
      } else {
        _startSuggestions = _allStops
            .where(
              (stop) =>
                  stop.toLowerCase().startsWith(value.trim().toLowerCase()),
            )
            .toList();
      }
    });
  }

  void _filterDestinationSuggestions(String value) {
    setState(() {
      if (value.trim().isEmpty) {
        _destinationSuggestions = [];
      } else {
        _destinationSuggestions = _allStops
            .where(
              (stop) =>
                  stop.toLowerCase().startsWith(value.trim().toLowerCase()),
            )
            .toList();
      }
    });
  }

  void _searchBus() {
    final start = _startController.text.trim();
    final destination = _destinationController.text.trim();

    if (start.isEmpty || destination.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter both start and destination stops')),
      );
      return;
    }

    if (start.toLowerCase() == destination.toLowerCase()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Start and destination cannot be same')),
      );
      return;
    }

    Navigator.pushNamed(
      context,
      '/passenger-results',
      arguments: {
        'startStop': start,
        'destinationStop': destination,
      },
    );
  }

  Widget _buildSuggestionList({
    required List<String> suggestions,
    required Function(String) onTap,
  }) {
    if (suggestions.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.green.shade100),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: suggestions.map((stop) {
          return ListTile(
            title: Text(stop),
            onTap: () => onTap(stop),
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Find Active Bus'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Log Out',
            onPressed: _logout,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            InfoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Start Stop',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _startController,
                    onChanged: _filterStartSuggestions,
                    decoration: const InputDecoration(
                      hintText: 'Type start stop',
                    ),
                  ),
                  _buildSuggestionList(
                    suggestions: _startSuggestions,
                    onTap: (value) {
                      _startController.text = value;
                      setState(() {
                        _startSuggestions = [];
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Destination Stop',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _destinationController,
                    onChanged: _filterDestinationSuggestions,
                    decoration: const InputDecoration(
                      hintText: 'Type destination stop',
                    ),
                  ),
                  _buildSuggestionList(
                    suggestions: _destinationSuggestions,
                    onTap: (value) {
                      _destinationController.text = value;
                      setState(() {
                        _destinationSuggestions = [];
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  AppButton(
                    text: 'Search Bus',
                    onTap: _searchBus,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const InfoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Search Rule',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Passenger can travel from start to middle, middle to middle, or middle to end, as long as both stops exist in the same active route in the correct order.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
