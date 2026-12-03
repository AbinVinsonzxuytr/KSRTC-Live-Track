import 'package:flutter/material.dart';
import '../widgets/info_card.dart';
import '../widgets/app_button.dart';

class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      appBar: AppBar(title: const Text("Choose Role")),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: screenHeight - kToolbarHeight - 48,
            ),
            child: IntrinsicHeight(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  InfoCard(
                    child: Column(
                      children: [
                        const CircleAvatar(
                          radius: 28,
                          child: Text(
                            "🧍",
                            style: TextStyle(fontSize: 24),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          "Passenger",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          "Search active buses and track them live",
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        AppButton(
                          text: "Continue as Passenger",
                          onTap: () => Navigator.pushNamed(
                            context,
                            '/passenger-login',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: () => Navigator.pushNamed(
                            context,
                            '/passenger-signup',
                          ),
                          child: const Text('Create Passenger Account'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  InfoCard(
                    child: Column(
                      children: [
                        const CircleAvatar(
                          radius: 28,
                          child: Text(
                            "🧑‍✈️",
                            style: TextStyle(fontSize: 24),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          "Conductor",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          "Create routes and start live bus tracking",
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        AppButton(
                          text: "Continue as Conductor",
                          onTap: () => Navigator.pushNamed(
                            context,
                            '/conductor-login',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: () => Navigator.pushNamed(
                            context,
                            '/conductor-signup',
                          ),
                          child: const Text('Create Conductor Account'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
