import 'package:flutter/material.dart';

import '../utils/photo_quality_checker.dart';

class PhotoQualityBanner extends StatelessWidget {
  const PhotoQualityBanner({
    super.key,
    required this.label,
    required this.result,
  });

  final String label;
  final PhotoQualityResult result;

  @override
  Widget build(BuildContext context) {
    final isGood = result.isGood;
    final accent = isGood ? Colors.green.shade700 : Colors.amber.shade900;
    final bg = isGood
        ? Colors.green.withValues(alpha: 0.09)
        : Colors.amber.withValues(alpha: 0.14);
    final border = isGood
        ? Colors.green.withValues(alpha: 0.35)
        : Colors.amber.shade700.withValues(alpha: 0.45);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isGood
                ? Icons.check_circle_outline_rounded
                : Icons.warning_amber_rounded,
            size: 17,
            color: accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$label: ${result.summary}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
