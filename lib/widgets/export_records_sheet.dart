import 'package:flutter/material.dart';

import '../services/record_export_service.dart';
import 'app_error_dialog.dart';

class _ExportOption {
  const _ExportOption({
    required this.type,
    required this.title,
    required this.subtitle,
    required this.formatBadge,
    required this.icon,
    required this.color,
  });

  final String type;
  final String title;
  final String subtitle;
  final String formatBadge;
  final IconData icon;
  final Color color;
}

class ExportRecordsSheet extends StatefulWidget {
  const ExportRecordsSheet({super.key, required this.role});

  final String role;

  static Future<void> show(BuildContext context, {required String role}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ExportRecordsSheet(role: role),
    );
  }

  @override
  State<ExportRecordsSheet> createState() => _ExportRecordsSheetState();
}

class _ExportRecordsSheetState extends State<ExportRecordsSheet> {
  DateTime? _startDate;
  DateTime? _endDate;
  String? _busyType;

  List<_ExportOption> get _options {
    if (widget.role == 'admin') {
      return const [
        _ExportOption(
          type: 'admin_reports_pdf',
          title: 'Platform Summary & Revenue Report',
          subtitle: 'Formatted executive PDF with KPIs and bookings ledger',
          formatBadge: 'PDF',
          icon: Icons.picture_as_pdf_rounded,
          color: Color(0xFFDC2626),
        ),
        _ExportOption(
          type: 'admin_reports_csv',
          title: 'All Platform Reservations Ledger',
          subtitle: 'Spreadsheet-ready booking and payment records',
          formatBadge: 'CSV',
          icon: Icons.table_chart_rounded,
          color: Color(0xFF16A34A),
        ),
        _ExportOption(
          type: 'admin_feedback_csv',
          title: 'Driver Reviews & Ratings Export',
          subtitle: 'All parking space ratings, comments, and moderation notes',
          formatBadge: 'CSV',
          icon: Icons.reviews_outlined,
          color: Color(0xFFD97706),
        ),
        _ExportOption(
          type: 'admin_audit_csv',
          title: 'System Audit Logs',
          subtitle: 'Chronological admin, owner, and security activity trail',
          formatBadge: 'CSV',
          icon: Icons.history_rounded,
          color: Color(0xFF2563EB),
        ),
      ];
    }

    if (widget.role == 'parking_owner') {
      return const [
        _ExportOption(
          type: 'owner_reports_pdf',
          title: 'Earnings & Reservations Statement',
          subtitle: 'Printable PDF statement of settled revenue & bookings',
          formatBadge: 'PDF',
          icon: Icons.picture_as_pdf_rounded,
          color: Color(0xFFDC2626),
        ),
        _ExportOption(
          type: 'owner_reports_csv',
          title: 'Earnings & Reservations Ledger',
          subtitle: 'Spreadsheet CSV of all bookings for your spaces',
          formatBadge: 'CSV',
          icon: Icons.table_chart_rounded,
          color: Color(0xFF16A34A),
        ),
        _ExportOption(
          type: 'owner_feedback_csv',
          title: 'Customer Reviews & Ratings',
          subtitle: 'All driver feedback left for your parking spaces',
          formatBadge: 'CSV',
          icon: Icons.star_outline_rounded,
          color: Color(0xFFD97706),
        ),
      ];
    }

    return const [
      _ExportOption(
        type: 'driver_bookings_csv',
        title: 'My Bookings History',
        subtitle: 'Complete CSV of your reservations, schedules & payments',
        formatBadge: 'CSV',
        icon: Icons.receipt_long_rounded,
        color: Color(0xFF16A34A),
      ),
      _ExportOption(
        type: 'driver_activity_csv',
        title: 'My Account Activity Log',
        subtitle: 'Timestamped log of your E-Parada account actions',
        formatBadge: 'CSV',
        icon: Icons.history_rounded,
        color: Color(0xFF2563EB),
      ),
    ];
  }

  static String? _fmtDate(DateTime? dt) {
    if (dt == null) return null;
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _pickDate(bool isStart) async {
    final now = DateTime.now();
    final initial = isStart ? (_startDate ?? now) : (_endDate ?? now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 2),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _download(_ExportOption option) async {
    if (_busyType != null) return;
    setState(() => _busyType = option.type);
    try {
      await RecordExportService.downloadRecord(
        type: option.type,
        startDate: _fmtDate(_startDate),
        endDate: _fmtDate(_endDate),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Started downloading ${option.title} (${option.formatBadge})'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      await AppErrorDialog.show(
        context,
        title: 'Download Failed',
        message: error.toString(),
      );
    } finally {
      if (mounted) setState(() => _busyType = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.download_rounded, color: colors.primary),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Download Records',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'Export official CSV or PDF reports directly from the app',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(true),
                      icon: const Icon(Icons.date_range_rounded, size: 16),
                      label: Text(
                        _startDate == null
                            ? 'From: All dates'
                            : 'From: ${_fmtDate(_startDate)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(false),
                      icon: const Icon(Icons.date_range_rounded, size: 16),
                      label: Text(
                        _endDate == null
                            ? 'To: Today'
                            : 'To: ${_fmtDate(_endDate)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (_startDate != null || _endDate != null)
                    IconButton(
                      tooltip: 'Clear date filter',
                      onPressed: () => setState(() {
                        _startDate = null;
                        _endDate = null;
                      }),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              for (final option in _options) ...[
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: option.color.withValues(alpha: 0.14),
                      child: Icon(option.icon, color: option.color, size: 22),
                    ),
                    title: Text(
                      option.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                    subtitle: Text(
                      option.subtitle,
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: _busyType == option.type
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: option.color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: option.color.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              option.formatBadge,
                              style: TextStyle(
                                color: option.color,
                                fontWeight: FontWeight.w900,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                    onTap: _busyType != null ? null : () => _download(option),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
