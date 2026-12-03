import 'package:flutter/material.dart';

enum StatusType { error, success, warning }

class StatusMessage extends StatelessWidget {
  final String message;
  final StatusType type;

  const StatusMessage({
    super.key,
    required this.message,
    this.type = StatusType.error,
  });

  @override
  Widget build(BuildContext context) {
    final config = switch (type) {
      StatusType.error => (
          icon: Icons.error_outline_rounded,
          bg: Colors.red.shade50,
          border: Colors.red.shade200,
          iconColor: Colors.red.shade700,
          textColor: Colors.red.shade800,
        ),
      StatusType.success => (
          icon: Icons.check_circle_outline_rounded,
          bg: Colors.green.shade50,
          border: Colors.green.shade200,
          iconColor: Colors.green.shade700,
          textColor: Colors.green.shade800,
        ),
      StatusType.warning => (
          icon: Icons.warning_amber_rounded,
          bg: Colors.orange.shade50,
          border: Colors.orange.shade200,
          iconColor: Colors.orange.shade700,
          textColor: Colors.orange.shade800,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: config.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: config.border),
      ),
      child: Row(
        children: [
          Icon(config.icon, color: config.iconColor, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: config.textColor, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
