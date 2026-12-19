import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../models/owner_parking_space.dart';
import '../models/parking_layout_config.dart';
import '../services/api_client.dart';
import '../services/owner_operations_service.dart';
import '../utils/geotag_helper.dart';
import '../widgets/owner_slot_layout_editor.dart';

class OwnerSpaceFormScreen extends StatefulWidget {
  const OwnerSpaceFormScreen({super.key, this.space});

  final OwnerParkingSpace? space;

  bool get isEditing => space != null;

  @override
  State<OwnerSpaceFormScreen> createState() => _OwnerSpaceFormScreenState();
}

class _OwnerSpaceFormScreenState extends State<OwnerSpaceFormScreen> {
  static const _calambaCenter = LatLng(14.2117, 121.1653);
  static const _graceOptions = [15, 30, 45, 60];
  static const _abandonedOptions = [24, 48, 72];

  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _dimensionsController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _unavailabilityReasonController = TextEditingController();
  final _barangayController = TextEditingController();

  final Set<String> _vehicleTypes = <String>{};
  final List<EditableSlotItem> _slots = <EditableSlotItem>[];
  ParkingLayoutConfig _layoutConfig = const ParkingLayoutConfig();
  int _motorcyclesPerCarSlot = 3;
  final List<XFile> _images = <XFile>[];
  XFile? _barangayClearance;
  XFile? _taxDeclaration;

  final MapController _mapController = MapController();
  LatLng? _location;
  bool _isAvailable = true;
  bool _open24Hours = true;
  TimeOfDay _openingTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _closingTime = const TimeOfDay(hour: 20, minute: 0);
  int _graceMinutes = 30;
  int _abandonedHours = 24;
  bool _locating = false;
  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final space = widget.space;

    if (space == null) {
      _vehicleTypes.addAll(['Car', 'Motorcycle']);
      _motorcyclesPerCarSlot = 3;
      _slots.add(
        EditableSlotItem(
          label: 'Slot 1',
          types: ['Car', 'Motorcycle'],
          rotation: 0,
          motorcycleCapacity: 3,
        ),
      );
      return;
    }

    _nameController.text = space.name;
    _addressController.text = space.address;
    _barangayController.text = space.barangayName ?? '';
    _dimensionsController.text = space.dimensionsSquareMeters?.toString() ?? '';
    _descriptionController.text = space.description;
    _isAvailable = space.isAvailable;
    _unavailabilityReasonController.text = space.unavailabilityReason ?? '';
    if (space.latitude != null && space.longitude != null) {
      _location = LatLng(space.latitude!, space.longitude!);
    }
    _vehicleTypes.addAll(space.vehicleTypes);
    _layoutConfig = space.layoutConfig;
    _motorcyclesPerCarSlot = space.motorcyclesPerCarSlot.clamp(1, 4);
    _open24Hours = space.isOpen24Hours;
    _openingTime = _parseTime(space.openingTime) ?? _openingTime;
    _closingTime = _parseTime(space.closingTime) ?? _closingTime;
    _graceMinutes = _graceOptions.contains(space.overstayGraceMinutes)
        ? space.overstayGraceMinutes
        : 30;
    _abandonedHours = _abandonedOptions.contains(space.abandonedAfterHours)
        ? space.abandonedAfterHours
        : 24;

    if (space.slots.isNotEmpty) {
      for (final slot in space.slots) {
        final rot = (slot.layoutRotation == 0 ||
                slot.layoutRotation == 45 ||
                slot.layoutRotation == 90)
            ? slot.layoutRotation
            : _layoutConfig.defaultRotation;
        _slots.add(
          EditableSlotItem(
            label: slot.label.isNotEmpty ? slot.label : 'Slot ${slot.number}',
            types: List<String>.from(slot.supportedVehicleTypes),
            rotation: rot,
            motorcycleCapacity: slot.motorcycleCapacity.clamp(1, 6),
          ),
        );
      }
    } else {
      final slotCount = space.totalSlots > 0 ? space.totalSlots : 1;
      for (var index = 0; index < slotCount; index++) {
        _slots.add(
          EditableSlotItem(
            label: 'Slot ${index + 1}',
            types: List<String>.from(_vehicleTypes),
            rotation: _layoutConfig.defaultRotation,
            motorcycleCapacity: _motorcyclesPerCarSlot,
          ),
        );
      }
    }

    if (_vehicleTypes.isEmpty) {
      _vehicleTypes.add('Car');
    }
    _normaliseSlots();
  }

  @override
  void dispose() {
    _mapController.dispose();
    _nameController.dispose();
    _addressController.dispose();
    _barangayController.dispose();
    _dimensionsController.dispose();
    _descriptionController.dispose();
    _unavailabilityReasonController.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    setState(() {
      _locating = true;
      _errorMessage = null;
    });

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const ApiException('Turn on location services, then try again.');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const ApiException(
          'Location permission is required to use your current position.',
        );
      }

      final position = await Geolocator.getCurrentPosition();
      final location = LatLng(position.latitude, position.longitude);
      if (!mounted) return;

      setState(() => _location = location);
      try {
        _mapController.move(location, 17);
      } catch (_) {}
    } catch (error) {
      if (mounted) setState(() => _errorMessage = error.toString());
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pickImages() async {
    final selected = await _picker.pickMultiImage(
      imageQuality: 85,
      maxWidth: 2000,
    );
    if (!mounted || selected.isEmpty) return;

    final remaining = 5 - _images.length;
    if (remaining <= 0) {
      _showMessage('You can upload up to five images.');
      return;
    }

    final added = selected.take(remaining).toList();
    setState(() {
      _images.addAll(added);
      _errorMessage = null;
    });

    if (selected.length > remaining) {
      _showMessage('Only the first five selected images were added.');
    }

    await _checkImagesForGeotag(added);
  }

  Future<void> _checkImagesForGeotag(List<XFile> files) async {
    for (final file in files) {
      try {
        final bytes = await file.readAsBytes();
        final coordinates = await GeotagHelper.extractCoordinates(bytes);
        if (coordinates != null && mounted) {
          final pin = LatLng(coordinates.latitude, coordinates.longitude);
          setState(() {
            _location = pin;
          });
          try {
            _mapController.move(pin, 17);
          } catch (_) {}
          if (mounted) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  content: Text(
                    'Location detected from your photo! Please drag the pin if you need to adjust the exact entrance.',
                  ),
                  duration: Duration(seconds: 5),
                  backgroundColor: Color(0xFF10B981),
                ),
              );
          }
          return;
        }
      } catch (_) {
        // Fall back gracefully without showing an error
      }
    }
  }

  Future<void> _pickTime({required bool opening}) async {
    final initial = opening ? _openingTime : _closingTime;
    final selected = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (selected == null || !mounted) return;

    setState(() {
      if (opening) {
        _openingTime = selected;
      } else {
        _closingTime = selected;
      }
    });
  }

  void _toggleVehicleType(String type, bool selected) {
    setState(() {
      final previousCount = _vehicleTypes.length;
      if (selected) {
        _vehicleTypes.add(type);
        // Include newly enabled type in bays that already accepted all previous types
        for (final slot in _slots) {
          if (slot.types.length == previousCount && !slot.types.contains(type)) {
            slot.types.add(type);
          }
        }
      } else if (_vehicleTypes.length > 1) {
        _vehicleTypes.remove(type);
      }
      _normaliseSlots();
    });
  }

  void _normaliseSlots() {
    final fallback = _vehicleTypes.first;
    for (final slot in _slots) {
      slot.types.removeWhere((type) => !_vehicleTypes.contains(type));
      if (slot.types.isEmpty) slot.types.add(fallback);
      final hasFourWheel = slot.types.any((t) => !t.toLowerCase().contains('motorcycle'));
      if (!hasFourWheel && slot.motorcycleCapacity < 1) {
        slot.motorcycleCapacity = 1;
      } else if (hasFourWheel && slot.motorcycleCapacity < 1) {
        slot.motorcycleCapacity = _motorcyclesPerCarSlot;
      }
    }
    if (_slots.isEmpty) {
      _slots.add(
        EditableSlotItem(
          label: 'Slot 1',
          types: List<String>.from(_vehicleTypes),
          rotation: _layoutConfig.defaultRotation,
          motorcycleCapacity: _motorcyclesPerCarSlot,
        ),
      );
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    if (_location == null) {
      setState(() => _errorMessage = 'Choose the exact location on the map.');
      return;
    }
    if (!widget.isEditing && _images.isEmpty) {
      setState(
        () => _errorMessage = 'Upload at least one parking-space image.',
      );
      return;
    }
    if (!_open24Hours && _openingTime == _closingTime) {
      setState(() {
        _errorMessage = 'Opening and closing times must be different.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final uploads = <UploadFileData>[];
      for (final image in _images) {
        uploads.add(
          UploadFileData(
            bytes: await image.readAsBytes(),
            filename: image.name,
          ),
        );
      }

      final message = await OwnerOperationsService.saveSpace(
        parkingSpaceId: widget.space?.id,
        name: _nameController.text.trim(),
        address: _addressController.text.trim(),
        barangayName: _barangayController.text.trim(),
        latitude: _location!.latitude,
        longitude: _location!.longitude,
        vehicleTypes: _vehicleTypes.toList(growable: false),
        dimensionsSquareMeters: double.tryParse(_dimensionsController.text.trim()) ?? 0.0,
        description: _descriptionController.text.trim(),
        isOpen24Hours: _open24Hours,
        openingTime: _formatTime(_openingTime),
        closingTime: _formatTime(_closingTime),
        overstayGraceMinutes: _graceMinutes,
        abandonedAfterHours: _abandonedHours,
        slotVehicleTypes: _slots.map((s) => s.types).toList(growable: false),
        motorcyclesPerCarSlot: _motorcyclesPerCarSlot,
        layoutConfig: _layoutConfig,
        slotRotations: _slots.map((s) => s.rotation).toList(growable: false),
        slotLabels: _slots.map((s) => s.label).toList(growable: false),
        slotMotorcycleCapacities:
            _slots.map((s) => s.motorcycleCapacity).toList(growable: false),
        images: uploads,
        barangayClearance: _barangayClearance != null
            ? UploadFileData(
                bytes: await _barangayClearance!.readAsBytes(),
                filename: _barangayClearance!.name,
              )
            : null,
        taxDeclaration: _taxDeclaration != null
            ? UploadFileData(
                bytes: await _taxDeclaration!.readAsBytes(),
                filename: _taxDeclaration!.name,
              )
            : null,
        isAvailable: _isAvailable,
        unavailabilityReason:
            !_isAvailable ? _unavailabilityReasonController.text.trim() : null,
      );

      if (!mounted) return;
      Navigator.pop(context, message);
    } catch (error) {
      if (mounted) {
        final cleanMsg = error
            .toString()
            .replaceFirst('ApiException: ', '')
            .replaceFirst('Exception: ', '');
        setState(() => _errorMessage = cleanMsg);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(cleanMsg),
            backgroundColor: Colors.red.shade700,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mapCenter = _location ?? _calambaCenter;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isEditing ? 'Edit Parking Space' : 'Add Parking Space',
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              if (_errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _Notice(
                    icon: Icons.error_outline,
                    color: colors.error,
                    title: 'Submission Error',
                    message: _errorMessage!,
                  ),
                ),
              if (widget.space?.approvalStatus == 'rejected' &&
                  widget.space?.adminNotes?.isNotEmpty == true)
                _Notice(
                  icon: Icons.report_outlined,
                  color: colors.error,
                  title: 'Admin review notes',
                  message: widget.space!.adminNotes!,
                ),
              if (widget.isEditing)
                _Section(
                  title: 'Space availability',
                  icon: Icons.event_busy_rounded,
                  children: [
                    Text(
                      'Select whether this space is open for driver bookings or temporarily unavailable.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment<bool>(
                          value: true,
                          label: Text('Available'),
                          icon: Icon(Icons.check_circle_outline, color: Colors.green),
                        ),
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('Unavailable'),
                          icon: Icon(Icons.cancel_outlined, color: Colors.red),
                        ),
                      ],
                      selected: {_isAvailable},
                      onSelectionChanged: (selected) {
                        setState(() {
                          _isAvailable = selected.first;
                        });
                      },
                    ),
                    if (!_isAvailable) ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _unavailabilityReasonController,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Reason for unavailability',
                          hintText: 'e.g., Road repair, private event, space maintenance...',
                          alignLabelWithHint: true,
                        ),
                        validator: (value) {
                          if (!_isAvailable && (value == null || value.trim().isEmpty)) {
                            return 'Please enter a reason for marking this space unavailable.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Note: Marking this space unavailable notifies drivers with active reservations and offers them rebooking to nearby spaces or cancellation.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.error,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              _Section(
                title: 'Parking details',
                icon: Icons.local_parking_rounded,
                children: [
                  TextFormField(
                    controller: _nameController,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Space name'),
                    validator: _required,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _addressController,
                    textInputAction: TextInputAction.next,
                    minLines: 2,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Complete address',
                      alignLabelWithHint: true,
                    ),
                    validator: _required,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _barangayController,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Barangay Name',
                      hintText: 'e.g., Barangay San Antonio',
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _dimensionsController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Area in square meters',
                      suffixText: 'sqm',
                    ),
                    validator: (value) {
                      final number = double.tryParse(value?.trim() ?? '');
                      return number != null && number > 0
                          ? null
                          : 'Enter an area greater than zero.';
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _descriptionController,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      alignLabelWithHint: true,
                      hintText:
                          'Access instructions, landmarks, and useful details',
                    ),
                    validator: _required,
                  ),
                ],
              ),
              _Section(
                title: 'Exact location',
                icon: Icons.location_on_outlined,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      height: 280,
                      child: FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: mapCenter,
                          initialZoom: _location == null ? 12 : 17,
                          minZoom: 3,
                          maxZoom: 20,
                          onTap: (_, position) =>
                              setState(() => _location = position),
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://{s}.google.com/vt/lyrs=m&hl=en&x={x}&y={y}&z={z}',
                            subdomains: const ['mt0', 'mt1', 'mt2', 'mt3'],
                            userAgentPackageName: 'com.eparada.app',
                            maxZoom: 20,
                          ),
                          if (_location != null)
                            MarkerLayer(
                              markers: [
                                Marker(
                                  key: const ValueKey('parking-space'),
                                  point: _location!,
                                  width: 44,
                                  height: 44,
                                  alignment: Alignment.topCenter,
                                  child: const Icon(
                                    Icons.location_on_rounded,
                                    color: Color(0xFFEF4444),
                                    size: 40,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _location == null
                              ? 'Tap the map to place the parking marker.'
                              : '${_location!.latitude.toStringAsFixed(6)}, '
                                    '${_location!.longitude.toStringAsFixed(6)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _locating ? null : _useCurrentLocation,
                        icon: _locating
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.my_location_rounded),
                        label: const Text('My location'),
                      ),
                    ],
                  ),
                ],
              ),
              _Section(
                title: 'Vehicle support',
                icon: Icons.directions_car_outlined,
                children: [
                  Text(
                    'Choose every vehicle type that this space can accept.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: OwnerOperationsService.vehicleTypes
                        .map((type) {
                          return FilterChip(
                            label: Text(type),
                            selected: _vehicleTypes.contains(type),
                            onSelected: (selected) =>
                                _toggleVehicleType(type, selected),
                          );
                        })
                        .toList(growable: false),
                  ),
                ],
              ),
              _Section(
                title: 'Slots & Interactive Layout',
                icon: Icons.grid_view_outlined,
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${_slots.length} ${_slots.length == 1 ? 'Slot' : 'Slots'}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                children: [
                  OwnerSlotLayoutEditor(
                    vehicleTypes: _vehicleTypes.toList(growable: false),
                    slots: _slots,
                    layoutConfig: _layoutConfig,
                    motorcyclesPerCarSlot: _motorcyclesPerCarSlot,
                    onMotorcyclesPerCarSlotChanged: (val) {
                      setState(() => _motorcyclesPerCarSlot = val.clamp(1, 4));
                    },
                    onChanged: (nextSlots, nextConfig) {
                      final safeSlots = List<EditableSlotItem>.from(nextSlots);
                      setState(() {
                        _slots
                          ..clear()
                          ..addAll(safeSlots);
                        _layoutConfig = nextConfig;
                      });
                    },
                  ),
                ],
              ),
              _Section(
                title: 'Operating policy',
                icon: Icons.schedule_outlined,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _open24Hours,
                    onChanged: (value) => setState(() => _open24Hours = value),
                    title: const Text(
                      'Open 24 hours',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Turn this off to set daily opening and closing times.',
                    ),
                  ),
                  if (!_open24Hours) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _TimeButton(
                            label: 'Opens',
                            time: _openingTime.format(context),
                            onPressed: () => _pickTime(opening: true),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _TimeButton(
                            label: 'Closes',
                            time: _closingTime.format(context),
                            onPressed: () => _pickTime(opening: false),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int>(
                    initialValue: _graceMinutes,
                    decoration: const InputDecoration(
                      labelText: 'Overstay grace period',
                    ),
                    items: _graceOptions
                        .map(
                          (minutes) => DropdownMenuItem(
                            value: minutes,
                            child: Text('$minutes minutes'),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (value) {
                      if (value != null) setState(() => _graceMinutes = value);
                    },
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    initialValue: _abandonedHours,
                    decoration: const InputDecoration(
                      labelText: 'Unattended vehicle threshold',
                    ),
                    items: _abandonedOptions
                        .map(
                          (hours) => DropdownMenuItem(
                            value: hours,
                            child: Text('$hours hours'),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _abandonedHours = value);
                      }
                    },
                  ),
                ],
              ),
              _Section(
                title: 'Photos',
                icon: Icons.photo_library_outlined,
                children: [
                  if (widget.space?.imageUrls.isNotEmpty == true &&
                      _images.isEmpty) ...[
                    _PhotoStrip(networkUrls: widget.space!.imageUrls),
                    const SizedBox(height: 10),
                  ],
                  if (_images.isNotEmpty) ...[
                    _PhotoStrip(
                      files: _images,
                      onRemove: (index) =>
                          setState(() => _images.removeAt(index)),
                    ),
                    const SizedBox(height: 10),
                  ],
                  OutlinedButton.icon(
                    onPressed: _images.length >= 5 ? null : _pickImages,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(
                      widget.isEditing
                          ? 'Replace parking photos'
                          : 'Add parking photos',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.isEditing
                        ? 'Choosing new photos replaces the current gallery. Up to five JPG or PNG images.'
                        : 'Upload 1 to 5 clear JPG or PNG images of the actual parking area.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
              _Section(
                title: 'Verification Documents',
                icon: Icons.verified_user_outlined,
                children: [
                  Text(
                    'As required for space provider compliance, upload your Barangay Clearance / Business Permit and Land Title / Real Property Tax Declaration.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    elevation: 0,
                    color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.description_outlined, size: 18),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Barangay Clearance / Permit',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                              ),
                              if (widget.isEditing && (widget.space?.hasBarangayClearance ?? false))
                                const Chip(
                                  label: Text('On File', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _barangayClearance != null
                                ? 'Selected: ${_barangayClearance!.name}'
                                : 'Upload clear document photo or scan',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () async {
                                    final picked = await _picker.pickImage(
                                      source: ImageSource.gallery,
                                      maxWidth: 1280,
                                      maxHeight: 1280,
                                      imageQuality: 78,
                                    );
                                    if (picked != null && mounted) {
                                      setState(() => _barangayClearance = picked);
                                    }
                                  },
                            icon: const Icon(Icons.upload_file_outlined, size: 16),
                            label: Text(_barangayClearance != null ? 'Change File' : 'Select Clearance'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    elevation: 0,
                    color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.landscape_outlined, size: 18),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Land Title / Tax Declaration',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                              ),
                              if (widget.isEditing && (widget.space?.hasTaxDeclaration ?? false))
                                const Chip(
                                  label: Text('On File', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _taxDeclaration != null
                                ? 'Selected: ${_taxDeclaration!.name}'
                                : 'Proof of ownership or legal tenancy',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () async {
                                    final picked = await _picker.pickImage(
                                      source: ImageSource.gallery,
                                      maxWidth: 1280,
                                      maxHeight: 1280,
                                      imageQuality: 78,
                                    );
                                    if (picked != null && mounted) {
                                      setState(() => _taxDeclaration = picked);
                                    }
                                  },
                            icon: const Icon(Icons.upload_file_outlined, size: 16),
                            label: Text(_taxDeclaration != null ? 'Change File' : 'Select Land Document'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              _Notice(
                icon: Icons.admin_panel_settings_outlined,
                color: colors.primary,
                title: 'Admin approval required',
                message: widget.isEditing
                    ? 'Saving changes returns this space to pending review. Existing reservations are kept.'
                    : 'The space becomes visible to drivers only after an administrator approves it and sets the rates.',
              ),
              if (_errorMessage != null)
                _Notice(
                  icon: Icons.error_outline,
                  color: colors.error,
                  title: 'Could not save',
                  message: _errorMessage!,
                ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: Text(
                    _saving
                        ? 'Saving...'
                        : widget.isEditing
                        ? 'Save Changes'
                        : 'Submit for Review',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _required(String? value) =>
      value?.trim().isNotEmpty == true ? null : 'This field is required.';

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static TimeOfDay? _parseTime(String? value) {
    if (value == null || value.isEmpty) return null;
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  static String _formatTime(TimeOfDay time) {
    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.children,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _TimeButton extends StatelessWidget {
  const _TimeButton({
    required this.label,
    required this.time,
    required this.onPressed,
  });

  final String label;
  final String time;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.schedule_outlined),
      label: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelSmall),
            Text(time, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

class _PhotoStrip extends StatelessWidget {
  const _PhotoStrip({
    this.files = const [],
    this.networkUrls = const [],
    this.onRemove,
  });

  final List<XFile> files;
  final List<String> networkUrls;
  final ValueChanged<int>? onRemove;

  @override
  Widget build(BuildContext context) {
    final count = files.isNotEmpty ? files.length : networkUrls.length;
    return SizedBox(
      height: 106,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: count,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final image = files.isNotEmpty
              ? FutureBuilder<Uint8List>(
                  future: files[index].readAsBytes(),
                  builder: (context, snapshot) {
                    if (snapshot.hasData) {
                      return Image.memory(snapshot.data!, fit: BoxFit.cover);
                    }
                    return const Center(child: CircularProgressIndicator());
                  },
                )
              : Image.network(
                  networkUrls[index],
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      const Center(child: Icon(Icons.broken_image_outlined)),
                );

          return SizedBox(
            width: 132,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh,
                    child: image,
                  ),
                  if (onRemove != null)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: IconButton.filled(
                        onPressed: () => onRemove!(index),
                        tooltip: 'Remove image',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: color, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(message),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
