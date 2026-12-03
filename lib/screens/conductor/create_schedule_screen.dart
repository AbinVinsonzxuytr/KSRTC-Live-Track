import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class CreateScheduleScreen extends StatefulWidget {
  const CreateScheduleScreen({super.key});

  @override
  State<CreateScheduleScreen> createState() => _CreateScheduleScreenState();
}

class _CreateScheduleScreenState extends State<CreateScheduleScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  bool _loadingRoutes = true;

  List<Map<String, dynamic>> _routes = [];
  String? _selectedRouteId;
  List<Map<String, dynamic>> _routeStops = [];
  List<TextEditingController> _timeControllers = [];

  final List<String> _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final Set<String> _selectedDays = {'Mon', 'Tue', 'Wed', 'Thu', 'Fri'};

  @override
  void initState() {
    super.initState();
    _loadRoutes();
  }

  @override
  void dispose() {
    for (final c in _timeControllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadRoutes() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final snap = await FirebaseFirestore.instance
        .collection('routes')
        .where('conductorId', isEqualTo: uid)
        .get();
    setState(() {
      _routes = snap.docs.map((d) {
        final data = d.data();
        data['id'] = d.id;
        return data;
      }).toList();
      _loadingRoutes = false;
    });
  }

  void _onRouteSelected(String? routeId) {
    if (routeId == null) return;
    final route = _routes.firstWhere((r) => r['id'] == routeId);
    final stops = List<Map<String, dynamic>>.from(route['stops'] ?? []);
    for (final c in _timeControllers) {
      c.dispose();
    }
    setState(() {
      _selectedRouteId = routeId;
      _routeStops = stops;
      _timeControllers =
          List.generate(stops.length, (_) => TextEditingController());
    });
  }

  Future<void> _pickTime(int index) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked != null) {
      final hour = picked.hour.toString().padLeft(2, '0');
      final minute = picked.minute.toString().padLeft(2, '0');
      setState(() {
        _timeControllers[index].text = '$hour:$minute';
      });
    }
  }

  Future<void> _saveSchedule() async {
    if (_selectedRouteId == null) {
      _showSnack('Please select a route');
      return;
    }
    if (_selectedDays.isEmpty) {
      _showSnack('Please select at least one day');
      return;
    }
    // Check all times filled
    for (int i = 0; i < _timeControllers.length; i++) {
      if (_timeControllers[i].text.trim().isEmpty) {
        _showSnack(
            'Please set time for stop ${i + 1}: ${_routeStops[i]['name']}');
        return;
      }
    }

    setState(() => _isLoading = true);

    final route = _routes.firstWhere((r) => r['id'] == _selectedRouteId);
    final stopsWithTime = List.generate(
        _routeStops.length,
        (i) => {
              'name': _routeStops[i]['name'],
              'lat': _routeStops[i]['lat'],
              'lng': _routeStops[i]['lng'],
              'scheduledTime': _timeControllers[i].text.trim(),
            });

    await FirebaseFirestore.instance.collection('busSchedules').add({
      'routeId': _selectedRouteId,
      'busNumber': route['busNumber'] ?? '',
      'routeName': route['routeName'] ?? '',
      'conductorId': FirebaseAuth.instance.currentUser?.uid,
      'stops': stopsWithTime,
      'days': _selectedDays.toList(),
      'createdAt': FieldValue.serverTimestamp(),
    });

    setState(() => _isLoading = false);
    if (mounted) {
      _showSnack('Schedule saved successfully!');
      Navigator.pop(context);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Schedule'),
        backgroundColor: const Color(0xFF15803D),
        foregroundColor: Colors.white,
      ),
      body: _loadingRoutes
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Route selector
                  const Text('Select Route',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: _selectedRouteId,
                    hint: const Text('Choose a route'),
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 14),
                    ),
                    items: _routes.map((r) {
                      return DropdownMenuItem<String>(
                        value: r['id'],
                        child: Text(
                            '${r['busNumber'] ?? ''} — ${r['routeName'] ?? ''}'),
                      );
                    }).toList(),
                    onChanged: _onRouteSelected,
                  ),
                  const SizedBox(height: 20),

                  // Days selector
                  const Text('Operating Days',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: _days.map((day) {
                      final selected = _selectedDays.contains(day);
                      return FilterChip(
                        label: Text(day),
                        selected: selected,
                        selectedColor: const Color(0xFF86EFAC),
                        onSelected: (val) {
                          setState(() {
                            if (val) {
                              _selectedDays.add(day);
                            } else {
                              _selectedDays.remove(day);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),

                  // Stop times
                  if (_routeStops.isNotEmpty) ...[
                    const Text('Stop Scheduled Times',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14)),
                    const SizedBox(height: 8),
                    ...List.generate(_routeStops.length, (i) {
                      final stop = _routeStops[i];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFBBF7D0)),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 14,
                              backgroundColor: i == 0
                                  ? const Color(0xFF15803D)
                                  : i == _routeStops.length - 1
                                      ? const Color(0xFFDC2626)
                                      : const Color(0xFF6B7280),
                              child: Text('${i + 1}',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                (stop['name'] ?? '').toString(),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => _pickTime(i),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: const Color(0xFFD1D5DB)),
                                ),
                                child: Text(
                                  _timeControllers[i].text.isEmpty
                                      ? 'Set Time'
                                      : _timeControllers[i].text,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: _timeControllers[i].text.isEmpty
                                        ? const Color(0xFF9CA3AF)
                                        : const Color(0xFF15803D),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],

                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _saveSchedule,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF15803D),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _isLoading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text('Save Schedule',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
