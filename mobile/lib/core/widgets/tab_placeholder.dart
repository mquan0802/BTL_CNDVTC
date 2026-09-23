import 'package:flutter/material.dart';

/// Placeholder cho các tab chưa có UI thật.
class TabPlaceholder extends StatelessWidget {
  const TabPlaceholder({super.key, required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: const Color(0xFFD1D5DB)),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Color(0xFF9CA3AF),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Đang phát triển',
              style: TextStyle(fontSize: 14, color: Color(0xFFD1D5DB)),
            ),
          ],
        ),
      ),
    );
  }
}
