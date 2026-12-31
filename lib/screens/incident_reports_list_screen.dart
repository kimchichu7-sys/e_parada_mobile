import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/record_export_service.dart';
import '../widgets/app_error_dialog.dart';
import 'incident_report_screen.dart';

class IncidentReportsListScreen extends StatefulWidget {
  const IncidentReportsListScreen({super.key, this.isOwnerView = false});

  final bool isOwnerView;

  @override
  State<IncidentReportsListScreen> createState() =>
      _IncidentReportsListScreenState();
}

class _IncidentReportsListScreenState extends State<IncidentReportsListScreen> {
  bool _loading = true;
  bool _acting = false;
  String? _error;
  List<Map<String, dynamic>> _reports = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = await AuthService.requireToken();
      final response = await ApiClient.get(
        'support-requests',
        headers: AuthService.bearerHeaders(token),
      );
      ApiClient.requireStatus(response, const {200});
      final decoded = ApiClient.decodeObject(response);
      final raw = decoded['support_requests'] as List? ?? const [];
      if (!mounted) return;
      setState(() {
        _reports = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(growable: false);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _issueDamageReport(Map<String, dynamic> report) async {
    final controller = TextEditingController(
      text: report['owner_findings']?.toString() ?? '',
    );
    final trackingId = report['tracking_id']?.toString() ?? 'INC';

    final findings = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Issue Official Damage Report ($trackingId)'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter your official premises inspection findings for "${report['subject'] ?? 'Incident'}". This report will be stamped with your name and timestamp for the driver\'s insurance or police documentation.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Owner Official Findings & Verification',
                  hintText:
                      'e.g., Verified scratch on rear bumper at Slot 2 via CCTV/attendant inspection...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () {
              final text = controller.text.trim();
              if (text.length < 10) {
                ScaffoldMessenger.of(dialogCtx).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Please enter at least 10 characters of official findings.',
                    ),
                  ),
                );
                return;
              }
              Navigator.pop(dialogCtx, text);
            },
            icon: const Icon(Icons.verified_outlined, size: 18),
            label: const Text('Issue Official Report'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (findings == null) return;

    setState(() => _acting = true);
    try {
      final token = await AuthService.requireToken();
      final id = (report['id'] as num).toInt();
      final response = await ApiClient.patchJson(
        'owner/support-requests/$id/issue-report',
        headers: AuthService.bearerHeaders(token),
        body: {'owner_findings': findings, 'status': 'resolved'},
      );
      ApiClient.requireStatus(response, const {200});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Official damage report issued by parking space owner.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  void _viewOfficialSummary(Map<String, dynamic> report) {
    final trackingId = report['tracking_id']?.toString() ?? 'INC';
    final isIssued = report['is_owner_report_issued'] == true;
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        icon: Icon(
          isIssued ? Icons.verified_rounded : Icons.hourglass_top_rounded,
          color: isIssued ? const Color(0xFF059669) : const Color(0xFFD97706),
          size: 36,
        ),
        title: Text('Official Damage Report ($trackingId)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _kv('Subject', report['subject']?.toString() ?? ''),
              _kv(
                'Parking Space',
                report['parking_space_name']?.toString() ?? 'Not linked',
              ),
              _kv(
                'Space Owner',
                report['parking_space_owner']?.toString() ?? 'N/A',
              ),
              _kv('Reporter', report['name']?.toString() ?? ''),
              if ((report['plate_number']?.toString() ?? '').isNotEmpty)
                _kv('Plate Number', report['plate_number'].toString()),
              if ((report['slot_label']?.toString() ?? '').isNotEmpty)
                _kv('Slot', report['slot_label'].toString()),
              const Divider(height: 20),
              const Text(
                'Statement:',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                report['message']?.toString() ?? '',
                style: const TextStyle(fontSize: 13),
              ),
              const Divider(height: 20),
              const Text(
                'Parking Space Owner Official Findings:',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                isIssued
                    ? '${report['owner_findings']}\n\nIssued by: ${report['owner_issued_by_name'] ?? report['parking_space_owner'] ?? 'Owner'}'
                    : 'Pending official issuance by the parking space owner.',
                style: TextStyle(
                  fontSize: 13,
                  color: isIssued ? const Color(0xFF065F46) : Colors.amber[900],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () async {
              final rawId = report['id'];
              final id = rawId is num ? rawId.toInt() : int.tryParse('$rawId');
              if (id == null) return;
              try {
                await RecordExportService.downloadRecord(
                  type: 'official_damage_report',
                  supportRequestId: id,
                );
              } catch (error) {
                if (!dialogCtx.mounted) return;
                await AppErrorDialog.show(
                  dialogCtx,
                  title: 'Download Failed',
                  message: error.toString(),
                );
              }
            },
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('Download Official Copy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: RichText(
        text: TextSpan(
          style: DefaultTextStyle.of(context).style.copyWith(fontSize: 13),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isOwnerView
              ? 'Space Damage & Incident Reports'
              : 'My Incident & Damage Reports',
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const IncidentReportScreen()),
          );
          if (mounted) _load();
        },
        icon: const Icon(Icons.add_alert_outlined),
        label: const Text('New Report'),
      ),
      body: Stack(
        children: [
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _load, child: const Text('Retry')),
                  ],
                ),
              ),
            )
          else if (_reports.isEmpty)
            const Center(
              child: Text('No incident or damage reports found yet.'),
            )
          else
            RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 84),
                itemCount: _reports.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final report = _reports[index];
                  final isIssued = report['is_owner_report_issued'] == true;
                  final adjacent = (report['adjacent_occupants'] as List? ?? [])
                      .whereType<Map>()
                      .toList();
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF173B64)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  report['tracking_id']?.toString() ?? 'INC',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: (isIssued
                                          ? const Color(0xFF059669)
                                          : const Color(0xFFD97706))
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  isIssued
                                      ? 'Owner Report Issued'
                                      : 'Pending Owner Issuance',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                    color: isIssued
                                        ? const Color(0xFF059669)
                                        : const Color(0xFFB45309),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            report['subject']?.toString() ?? 'Incident Report',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${report['parking_space_name'] ?? 'General Report'} • Reported by ${report['name'] ?? ''}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            report['message']?.toString() ?? '',
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                          if (adjacent.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Colors.amber.withValues(alpha: 0.5),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Adjacent-Slot Occupants (Traceability):',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  for (final occ in adjacent)
                                    Text(
                                      '• ${occ['slot_label']}: ${occ['driver_name']} (${occ['plate_number']})',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _viewOfficialSummary(report),
                                icon: const Icon(
                                  Icons.description_outlined,
                                  size: 18,
                                ),
                                label: const Text('View Official Report'),
                              ),
                              if (widget.isOwnerView &&
                                  report['parking_space_id'] != null)
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF059669),
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: _acting
                                      ? null
                                      : () => _issueDamageReport(report),
                                  icon: const Icon(
                                    Icons.verified_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    isIssued
                                        ? 'Update Damage Report'
                                        : 'Issue Official Damage Report',
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          if (_acting)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0x33000000),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }
}
