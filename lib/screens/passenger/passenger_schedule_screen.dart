import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class PassengerScheduleScreen extends StatefulWidget {
  const PassengerScheduleScreen({super.key});

  @override
  State<PassengerScheduleScreen> createState() =>
      _PassengerScheduleScreenState();
}

class _PassengerScheduleScreenState extends State<PassengerScheduleScreen> {
  List<Map<String, dynamic>> _results = [];
  bool _isSearching = false;
  bool _searched = false;

  final _fromController = TextEditingController();
  final _toController = TextEditingController();

  @override
  void dispose() {
    _fromController.dispose();
    _toController.dispose();
    super.dispose();
  }

  Future<void> _searchSchedules() async {
    final from = _fromController.text.trim().toLowerCase();
    final to = _toController.text.trim().toLowerCase();
    if (from.isEmpty || to.isEmpty) return;

    setState(() {
      _isSearching = true;
      _results = [];
      _searched = false;
    });

    final snap =
        await FirebaseFirestore.instance.collection('busSchedules').get();

    final today = _todayShort();
    final List<Map<String, dynamic>> matched = [];

    for (final doc in snap.docs) {
      final data = doc.data();
      final stops = List<Map<String, dynamic>>.from(data['stops'] ?? []);
      final days = List<String>.from(data['days'] ?? []);

      if (!days.contains(today)) continue;

      final fromIdx = stops.indexWhere(
          (s) => (s['name'] ?? '').toString().trim().toLowerCase() == from);
      final toIdx = stops.indexWhere(
          (s) => (s['name'] ?? '').toString().trim().toLowerCase() == to);

      if (fromIdx == -1 || toIdx == -1 || fromIdx >= toIdx) continue;

      matched.add({
        'scheduleId': doc.id,
        'busNumber': data['busNumber'] ?? '',
        'routeName': data['routeName'] ?? '',
        'routeId': data['routeId'] ?? '',
        'boardingStop': stops[fromIdx],
        'destinationStop': stops[toIdx],
        'allStops': stops,
        'days': days,
      });
    }

    matched.sort((a, b) {
      final ta = a['boardingStop']['scheduledTime'] ?? '00:00';
      final tb = b['boardingStop']['scheduledTime'] ?? '00:00';
      return ta.compareTo(tb);
    });

    setState(() {
      _results = matched;
      _isSearching = false;
      _searched = true;
    });
  }

  String _todayShort() {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[DateTime.now().weekday - 1];
  }

  String _minutesUntil(String scheduledTime) {
    final parts = scheduledTime.split(':');
    if (parts.length != 2) return '';
    final now = DateTime.now();
    final scheduled = DateTime(
        now.year, now.month, now.day, int.parse(parts[0]), int.parse(parts[1]));
    final diff = scheduled.difference(now).inMinutes;
    if (diff < 0) return 'Departed';
    if (diff == 0) return 'Now';
    if (diff < 60) return 'in ${diff}m';
    final h = diff ~/ 60;
    final m = diff % 60;
    return 'in ${h}h ${m}m';
  }

  Color _timeColor(String scheduledTime) {
    final parts = scheduledTime.split(':');
    if (parts.length != 2) return const Color(0xFF6B7280);
    final now = DateTime.now();
    final scheduled = DateTime(
        now.year, now.month, now.day, int.parse(parts[0]), int.parse(parts[1]));
    final diff = scheduled.difference(now).inMinutes;
    if (diff < 0) return const Color(0xFF9CA3AF);
    if (diff <= 15) return const Color(0xFFDC2626);
    if (diff <= 30) return const Color(0xFFB45309);
    return const Color(0xFF15803D);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Bus Schedule'),
        backgroundColor: const Color(0xFF15803D),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          // Search bar
          Container(
            color: const Color(0xFF15803D),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              children: [
                _StopField(
                  controller: _fromController,
                  hint: 'From stop (e.g. Ernakulam)',
                  icon: Icons.radio_button_checked,
                  iconColor: Colors.white,
                ),
                const SizedBox(height: 10),
                _StopField(
                  controller: _toController,
                  hint: 'To stop (e.g. Thrissur)',
                  icon: Icons.location_on_rounded,
                  iconColor: const Color(0xFFFCA5A5),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _isSearching ? null : _searchSchedules,
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('Search Schedules',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF15803D),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Results
          Expanded(
            child: _isSearching
                ? const Center(child: CircularProgressIndicator())
                : !_searched
                    ? const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.departure_board_rounded,
                                size: 64, color: Color(0xFFD1D5DB)),
                            SizedBox(height: 12),
                            Text('Search for bus schedules',
                                style: TextStyle(
                                    color: Color(0xFF6B7280), fontSize: 15)),
                          ],
                        ),
                      )
                    : _results.isEmpty
                        ? const Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.search_off_rounded,
                                    size: 64, color: Color(0xFFD1D5DB)),
                                SizedBox(height: 12),
                                Text('No schedules found for today',
                                    style: TextStyle(
                                        color: Color(0xFF6B7280),
                                        fontSize: 15)),
                              ],
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _results.length,
                            itemBuilder: (ctx, i) {
                              final r = _results[i];
                              final boarding =
                                  r['boardingStop'] as Map<String, dynamic>;
                              final destination =
                                  r['destinationStop'] as Map<String, dynamic>;
                              final boardingTime =
                                  boarding['scheduledTime'] ?? '--:--';
                              final destTime =
                                  destination['scheduledTime'] ?? '--:--';
                              final timeUntil = _minutesUntil(boardingTime);
                              final timeColor = _timeColor(boardingTime);
                              final isFirst = i == 0;

                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: isFirst
                                      ? Border.all(
                                          color: const Color(0xFF15803D),
                                          width: 2)
                                      : null,
                                  boxShadow: const [
                                    BoxShadow(
                                        color: Color(0x10000000),
                                        blurRadius: 8,
                                        offset: Offset(0, 3)),
                                  ],
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(
                                              Icons.directions_bus_rounded,
                                              color: Color(0xFF15803D),
                                              size: 20),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              r['busNumber'],
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 15),
                                            ),
                                          ),
                                          if (isFirst)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 3),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF15803D),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Text('Earliest',
                                                  style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700)),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  boarding['name'] ?? '',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 13),
                                                ),
                                                Text(
                                                  boardingTime,
                                                  style: TextStyle(
                                                      fontSize: 20,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: timeColor),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Column(
                                            children: [
                                              const Icon(
                                                  Icons.arrow_forward_rounded,
                                                  color: Color(0xFF9CA3AF)),
                                              const SizedBox(height: 4),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: timeColor
                                                      .withOpacity(0.1),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  timeUntil,
                                                  style: TextStyle(
                                                      color: timeColor,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 11),
                                                ),
                                              ),
                                            ],
                                          ),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.end,
                                              children: [
                                                Text(
                                                  destination['name'] ?? '',
                                                  textAlign: TextAlign.right,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 13),
                                                ),
                                                Text(
                                                  destTime,
                                                  style: const TextStyle(
                                                      fontSize: 20,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: Color(0xFF374151)),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      SizedBox(
                                        width: double.infinity,
                                        child: ElevatedButton.icon(
                                          onPressed: () {
                                            Navigator.pushNamed(
                                              context,
                                              '/passenger-live',
                                              arguments: {
                                                'routeId': r['routeId'],
                                                'startStop':
                                                    boarding['name'] ?? '',
                                                'destinationStop':
                                                    destination['name'] ?? '',
                                              },
                                            );
                                          },
                                          icon: const Icon(
                                              Icons.my_location_rounded,
                                              size: 16),
                                          label: const Text('Track Live'),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFF15803D),
                                            foregroundColor: Colors.white,
                                            shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10)),
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 10),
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
      ),
    );
  }
}

class _StopField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final Color iconColor;

  const _StopField({
    required this.controller,
    required this.hint,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white70),
        prefixIcon: Icon(icon, color: iconColor, size: 18),
        filled: true,
        fillColor: Colors.white.withOpacity(0.15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      ),
    );
  }
}
