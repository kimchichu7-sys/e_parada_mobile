import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/driver_reservation.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/reservation_service.dart';
import '../widgets/app_error_dialog.dart';

class IncidentReportScreen extends StatefulWidget {
  const IncidentReportScreen({
    super.key,
    this.initialReference = '',
    this.initialSpaceName = '',
    this.initialPlateNumber = '',
    this.initialReservationId,
    this.initialParkingSpaceId,
  });

  final String initialReference;
  final String initialSpaceName;
  final String initialPlateNumber;
  final int? initialReservationId;
  final int? initialParkingSpaceId;

  @override
  State<IncidentReportScreen> createState() => _IncidentReportScreenState();
}

class _IncidentReportScreenState extends State<IncidentReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  String _category = 'Property Damage Complaint';
  String _severity = 'Medium';
  late final TextEditingController _referenceController;
  late final TextEditingController _spaceController;
  late final TextEditingController _plateController;
  final _descriptionController = TextEditingController();
  XFile? _evidencePhoto;
  bool _submitting = false;

  int? _selectedReservationId;
  int? _selectedParkingSpaceId;
  List<DriverReservation> _recentReservations = const [];
  List<Map<String, dynamic>> _parkingSpaces = const [];

  static const _categories = [
    'Property Damage Complaint',
    'Spatial Mismatch / Vehicle Overhang',
    'Overcharging / Billing Surcharge Dispute',
    'Unauthorized Vehicle in Slot',
    'Safety or Hazard Concern',
    'System Issue / Technical Bug',
    'Other Platform Concern',
  ];

  static const _severities = ['Low', 'Medium', 'High', 'Critical'];

  bool get _isSystemOrGeneralReport =>
      _category == 'System Issue / Technical Bug' ||
      _category == 'Other Platform Concern';

  String get _apiCategory {
    if (_category == 'System Issue / Technical Bug') return 'system_bug';
    if (_category == 'Other Platform Concern') return 'other';
    return 'incident_report';
  }

  @override
  void initState() {
    super.initState();
    _referenceController = TextEditingController(text: widget.initialReference);
    _spaceController = TextEditingController(text: widget.initialSpaceName);
    _plateController = TextEditingController(text: widget.initialPlateNumber);
    _selectedReservationId = widget.initialReservationId;
    _selectedParkingSpaceId = widget.initialParkingSpaceId;
    _loadContextOptions();
  }

  Future<void> _loadContextOptions() async {
    try {
      final results = await Future.wait<dynamic>([
        ReservationService.fetchReservations().catchError((_) => <DriverReservation>[]),
        () async {
          try {
            return await ApiClient.get('parking-spaces');
          } catch (_) {
            return null;
          }
        }(),
      ]);
      if (!mounted) return;
      final reservations = (results[0] as List<DriverReservation>);
      final spacesResp = results[1];
      final spaces = <Map<String, dynamic>>[];
      if (spacesResp != null) {
        try {
          final decoded = ApiClient.decodeObject(spacesResp);
          final list = decoded['data'] as List? ?? const [];
          for (final item in list) {
            if (item is Map && item['id'] != null && item['space_name'] != null) {
              spaces.add({
                'id': (item['id'] as num).toInt(),
                'name': item['space_name'].toString(),
              });
            }
          }
        } catch (_) {}
      }
      setState(() {
        _recentReservations = reservations.take(20).toList(growable: false);
        _parkingSpaces = spaces;
        if (_selectedReservationId == null &&
            _selectedParkingSpaceId == null &&
            _spaceController.text.trim().isEmpty &&
            _recentReservations.isNotEmpty) {
          final latest = _recentReservations.first;
          _selectedReservationId = latest.id;
          _selectedParkingSpaceId = latest.parkingSpaceId;
          _spaceController.text = latest.parkingSpaceName;
          _referenceController.text = latest.backupReference;
          if (_plateController.text.trim().isEmpty && latest.plateNumber.isNotEmpty) {
            _plateController.text = latest.plateNumber;
          }
        }
      });
    } catch (_) {}
  }

  void _onReservationSelected(int? reservationId) {
    setState(() {
      _selectedReservationId = reservationId;
      if (reservationId != null) {
        for (final r in _recentReservations) {
          if (r.id == reservationId) {
            _selectedParkingSpaceId = r.parkingSpaceId;
            _spaceController.text = r.parkingSpaceName;
            _referenceController.text = r.backupReference;
            if (r.plateNumber.isNotEmpty) {
              _plateController.text = r.plateNumber;
            }
            break;
          }
        }
      }
    });
  }

  void _onSpaceSelected(int? spaceId) {
    setState(() {
      _selectedParkingSpaceId = spaceId;
      if (spaceId != null) {
        for (final s in _parkingSpaces) {
          if (s['id'] == spaceId) {
            _spaceController.text = s['name'].toString();
            break;
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _referenceController.dispose();
    _spaceController.dispose();
    _plateController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final photo = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 78,
    );
    if (photo != null) {
      setState(() => _evidencePhoto = photo);
    }
  }

  Future<void> _submitReport() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    String incidentId;
    String? notifiedSpaceName;
    try {
      final token = await AuthService.requireToken();
      final isSystemOrGeneral = _isSystemOrGeneralReport;
      final response = await ApiClient.postJson(
        'support-requests',
        headers: AuthService.bearerHeaders(token),
        body: {
          'category': _apiCategory,
          'subject': _category,
          'severity': _severity,
          if (!isSystemOrGeneral && _selectedParkingSpaceId != null)
            'parking_space_id': _selectedParkingSpaceId,
          if (!isSystemOrGeneral && _selectedReservationId != null)
            'reservation_id': _selectedReservationId,
          if (!isSystemOrGeneral && _spaceController.text.trim().isNotEmpty)
            'parking_space': _spaceController.text.trim(),
          if (!isSystemOrGeneral && _referenceController.text.trim().isNotEmpty)
            'reservation_reference': _referenceController.text.trim(),
          if (!isSystemOrGeneral && _plateController.text.trim().isNotEmpty)
            'plate_number': _plateController.text.trim(),
          'message': _descriptionController.text.trim(),
        },
      );
      ApiClient.requireStatus(response, const {200, 201});
      final decoded = ApiClient.decodeObject(response);
      incidentId = decoded['tracking_id']?.toString().trim().isNotEmpty == true
          ? decoded['tracking_id'].toString()
          : 'INC-${decoded['support_request']?['id'] ?? 'SUBMITTED'}';
      notifiedSpaceName = decoded['support_request']?['parking_space_name']?.toString();
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      await AppErrorDialog.show(
        context,
        title: 'Unable to Submit Report',
        message: error.toString(),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _submitting = false);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.check_circle_rounded, color: Color(0xFF166534), size: 48),
        title: const Text('Incident Report Submitted'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              notifiedSpaceName != null && notifiedSpaceName.isNotEmpty
                  ? 'Your report has been sent to $notifiedSpaceName\'s parking owner (so they can issue an official damage report) and to E-Parada administrators.'
                  : 'Your report has been securely submitted to E-Parada administrative moderation.',
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Incident Tracking ID:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF166534),
                    ),
                  ),
                  const SizedBox(height: 2),
                  SelectableText(
                    incidentId,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF166534),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Our support team will review the details and reach out within 24-48 hours.',
              style: TextStyle(fontSize: 14, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.pop(context);
            },
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Submit Incident Report'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      color: theme.colorScheme.primary,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Administrative Moderation',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            'Report property damage, spatial mismatches, unauthorized parking, or system anomalies for official mediation.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Category
              const Text(
                'Incident Category *',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _category,
                isExpanded: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                items: _categories
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (val) => setState(() => _category = val ?? _category),
              ),
              const SizedBox(height: 18),

              // Severity
              const Text(
                'Severity Level *',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _severity,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.warning_amber_rounded),
                ),
                items: _severities
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (val) => setState(() => _severity = val ?? _severity),
              ),
              const SizedBox(height: 18),

              // Parking / Reservation fields — only shown for parking-related incidents (hidden for System Bugs / General Platform issues)
              if (!_isSystemOrGeneralReport) ...[
                // Reservation Link Dropdown (auto-notifies exact Parking Space Owner)
                if (_recentReservations.isNotEmpty) ...[
                  const Text(
                    'Related Reservation (Notifies Space Owner)',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int?>(
                    initialValue: _recentReservations.any((r) => r.id == _selectedReservationId)
                        ? _selectedReservationId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.bookmark_border_rounded),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('None / Choose parking space manually'),
                      ),
                      ..._recentReservations.map(
                        (r) => DropdownMenuItem<int?>(
                          value: r.id,
                          child: Text(
                            '${r.backupReference} — ${r.parkingSpaceName} (${r.reservationDate})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: _onReservationSelected,
                  ),
                  const SizedBox(height: 18),
                ],

                // Parking Space Picker Dropdown
                if (_parkingSpaces.isNotEmpty) ...[
                  const Text(
                    'Parking Space *',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int?>(
                    initialValue: _parkingSpaces.any((s) => s['id'] == _selectedParkingSpaceId)
                        ? _selectedParkingSpaceId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.local_parking_rounded),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('General / Select a parking space'),
                      ),
                      ..._parkingSpaces.map(
                        (s) => DropdownMenuItem<int?>(
                          value: s['id'] as int,
                          child: Text(
                            s['name'].toString(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: _onSpaceSelected,
                  ),
                  const SizedBox(height: 18),
                ] else ...[
                  // Fallback Space / Location text field
                  const Text(
                    'Parking Space / Location',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _spaceController,
                    decoration: const InputDecoration(
                      hintText: 'e.g. NU Laguna Parking Bay or Street Address',
                      prefixIcon: Icon(Icons.local_parking_rounded),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],

                // Reservation Reference & Vehicle Plate
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Reservation Ref (if any)',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _referenceController,
                            decoration: const InputDecoration(
                              hintText: 'e.g. EP-10293847',
                              prefixIcon: Icon(Icons.confirmation_number_outlined),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Vehicle Plate (if any)',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _plateController,
                            decoration: const InputDecoration(
                              hintText: 'e.g. ABC 1234 or ABC 123',
                              prefixIcon: Icon(Icons.directions_car_outlined),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
              ],

              // Description
              const Text(
                'Detailed Description *',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _descriptionController,
                maxLines: 4,
                maxLength: 1000,
                validator: (val) {
                  if (val == null || val.trim().length < 15) {
                    return 'Please provide at least 15 characters explaining what happened.';
                  }
                  return null;
                },
                decoration: InputDecoration(
                  hintText: _isSystemOrGeneralReport
                      ? 'Describe the technical bug, which screen it occurred on, and steps to reproduce...'
                      : 'Describe the incident, spatial mismatch, vehicle obstruction, or damage clearly...',
                ),
              ),
              const SizedBox(height: 14),

              // Photo Attachment
              Text(
                _isSystemOrGeneralReport
                    ? 'Screenshot / Attachment (Optional)'
                    : 'Photo Evidence / Attachment',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _pickPhoto,
                icon: const Icon(Icons.photo_camera_back_outlined),
                label: Text(
                  _evidencePhoto == null ? 'Attach Photo Evidence' : 'Change Attached Photo',
                ),
              ),
              if (_evidencePhoto != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.check_circle, color: Color(0xFF166534), size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _evidencePhoto!.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() => _evidencePhoto = null),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 28),

              // Submit Button
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _submitting ? null : _submitReport,
                  icon: _submitting
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                  label: Text(_submitting ? 'Submitting Report...' : 'Submit Incident Report'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
