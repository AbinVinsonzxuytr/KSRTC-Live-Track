import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../widgets/app_button.dart';
import '../../widgets/info_card.dart';

class PassengerResultsScreen extends StatelessWidget {
  const PassengerResultsScreen({super.key});

  bool _matchesRoute({
    required List<Map<String, dynamic>> stops,
    required String startStop,
    required String destinationStop,
  }) {
    int startIndex = -1;
    int destinationIndex = -1;

    for (int i = 0; i < stops.length; i++) {
      final stopName = (stops[i]['name'] ?? '').toString().trim().toLowerCase();

      if (stopName == startStop.trim().toLowerCase() && startIndex == -1) {
        startIndex = i;
      }

      if (stopName == destinationStop.trim().toLowerCase() &&
          destinationIndex == -1) {
        destinationIndex = i;
      }
    }

    return startIndex != -1 &&
        destinationIndex != -1 &&
        startIndex < destinationIndex;
  }

  @override
  Widget build(BuildContext context) {
    final args =
        ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;

    final String startStop = args['startStop'];
    final String destinationStop = args['destinationStop'];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Search Result'),
      ),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('routes')
              .where('isActive', isEqualTo: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Error: ${snapshot.error}',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final allDocs = snapshot.data!.docs;

            final matchedDocs = allDocs.where((doc) {
              final data = doc.data() as Map<String, dynamic>;
              final stops =
                  List<Map<String, dynamic>>.from(data['stops'] ?? []);
              return _matchesRoute(
                stops: stops,
                startStop: startStop,
                destinationStop: destinationStop,
              );
            }).toList();

            if (matchedDocs.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'No active bus found from $startStop to $destinationStop',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: matchedDocs.length,
              itemBuilder: (context, index) {
                final doc = matchedDocs[index];
                final data = doc.data() as Map<String, dynamic>;
                final stops =
                    List<Map<String, dynamic>>.from(data['stops'] ?? []);

                return InfoCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            data['busNumber'] ?? '',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Chip(
                            label: Text('Live'),
                            backgroundColor: Color(0xFFF0FDF4),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${data['startStopName']} → ${data['endStopName']}',
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$startStop → $destinationStop available on active route',
                        style: const TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: stops.map((stop) {
                          return Chip(
                            label: Text(stop['name'] ?? ''),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _MiniBox(title: 'From', value: startStop),
                          _MiniBox(title: 'To', value: destinationStop),
                          _MiniBox(
                            title: 'ETA',
                            value: (data['durationText'] ?? '--').toString(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      AppButton(
                        text: 'Track Bus',
                        onTap: () {
                          Navigator.pushNamed(
                            context,
                            '/passenger-live',
                            arguments: {
                              'routeId': doc.id,
                              'startStop': startStop,
                              'destinationStop': destinationStop,
                            },
                          );
                        },
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _MiniBox extends StatelessWidget {
  final String title;
  final String value;

  const _MiniBox({
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final boxWidth = screenWidth > 600 ? 150.0 : (screenWidth - 52) / 2;

    return Container(
      width: boxWidth,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            textAlign: TextAlign.center,
            softWrap: true,
            overflow: TextOverflow.visible,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
