import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class AppButton extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  final bool secondary;
  final IconData? icon;

  const AppButton({
    super.key,
    required this.text,
    required this.onTap,
    this.secondary = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: icon != null ? Icon(icon, size: 20) : const SizedBox.shrink(),
        label: Text(
          text,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: secondary ? AppTheme.primaryGreen : Colors.white,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor:
              secondary ? const Color(0xFFECFDF5) : AppTheme.primaryGreen,
          elevation: secondary ? 0 : 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: secondary
                ? BorderSide(color: Colors.green.shade200)
                : BorderSide.none,
          ),
        ),
      ),
    );
  }
}
