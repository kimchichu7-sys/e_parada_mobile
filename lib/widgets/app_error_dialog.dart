import 'package:flutter/material.dart';

/// Centered high-visibility pop-up modal for errors (red) and warnings (amber)
/// following Shneiderman & Norman visibility principles.
class AppErrorDialog {
  static bool _isShowing = false;

  static Future<void> show(
    BuildContext context, {
    String title = 'Something went wrong',
    required String message,
    String actionLabel = 'OK',
  }) {
    return _showInternal(
      context,
      title: title,
      message: message,
      actionLabel: actionLabel,
      isWarning: false,
    );
  }

  static Future<void> showWarning(
    BuildContext context, {
    String title = 'Warning',
    required String message,
    String actionLabel = 'Got It',
  }) {
    return _showInternal(
      context,
      title: title,
      message: message,
      actionLabel: actionLabel,
      isWarning: true,
    );
  }

  static Future<void> _showInternal(
    BuildContext context, {
    required String title,
    required String message,
    required String actionLabel,
    required bool isWarning,
  }) async {
    if (!context.mounted || _isShowing) return;
    final clean = message
        .replaceFirst(RegExp(r'^(ApiException|Exception):\s*'), '')
        .trim();
    final accentColor =
        isWarning ? const Color(0xFFD97706) : const Color(0xFFDC2626);
    final titleColor =
        isWarning ? const Color(0xFF92400E) : const Color(0xFF991B1B);
    final iconData =
        isWarning ? Icons.warning_amber_rounded : Icons.error_outline_rounded;

    _isShowing = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) {
          final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(iconData, color: accentColor, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: isDark
                          ? (isWarning
                              ? const Color(0xFFFDE68A)
                              : const Color(0xFFFCA5A5))
                          : titleColor,
                    ),
                  ),
                ),
              ],
            ),
            content: Text(
              clean.isEmpty
                  ? 'Please review your inputs and try again.'
                  : clean,
              style: const TextStyle(fontSize: 14, height: 1.45),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  actionLabel,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          );
        },
      );
    } finally {
      _isShowing = false;
    }
  }
}
