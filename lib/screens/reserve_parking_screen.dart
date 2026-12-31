import 'dart:async';

import 'package:flutter/material.dart';

import '../models/auth_user.dart';
import '../models/reservation_availability.dart';
import '../models/vehicle.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/booking_draft_service.dart';
import '../services/reservation_service.dart';
import '../services/vehicle_service.dart';
import '../widgets/app_error_dialog.dart';
import '../widgets/visual_parking_grid.dart';

class ReserveParkingScreen extends StatefulWidget {
  const ReserveParkingScreen({
    super.key,
    required this.parkingSpaceId,
    required this.parkingName,
    required this.address,
    required this.price,
    this.initialStartDate,
    this.initialEndDate,
    this.initialStartTime,
    this.initialEndTime,
    this.initialVehicleType,
  });

  final int parkingSpaceId;
  final String parkingName;
  final String address;
  final String price;
  final DateTime? initialStartDate;
  final DateTime? initialEndDate;
  final TimeOfDay? initialStartTime;
  final TimeOfDay? initialEndTime;
  final String? initialVehicleType;

  @override
  State<ReserveParkingScreen> createState() => _ReserveParkingScreenState();
}

class _ReserveParkingScreenState extends State<ReserveParkingScreen> {
  final _authorizedDriverController = TextEditingController();
  AuthUser? _currentUser;
  String? _accountBlockerTitle;
  String? _accountBlockerMessage;
  List<Vehicle> _vehicles = const [];
  Vehicle? _vehicle;
  ReservationAvailability? _availability;
  ReservationSlot? _slot;
  int? _pendingDraftSlotId;
  bool _draftRestored = false;
  late DateTime _startDate;
  late DateTime _endDate;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  bool _loading = true;
  bool _checking = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _applyDefaultSchedule();
    _loadVehicles();
  }

  @override
  void dispose() {
    _authorizedDriverController.dispose();
    super.dispose();
  }

  void _applyDefaultSchedule() {
    final initial = DateTime.now().add(const Duration(hours: 1));
    _startDate = widget.initialStartDate ?? DateTime(initial.year, initial.month, initial.day);
    _endDate = widget.initialEndDate ?? _startDate;
    _startTime = widget.initialStartTime ?? TimeOfDay(hour: initial.hour, minute: 0);
    _endTime = widget.initialEndTime ?? TimeOfDay(hour: (initial.hour + 1) % 24, minute: 0);
    if (widget.initialStartDate == null && initial.hour == 23) {
      _endDate = _startDate.add(const Duration(days: 1));
    }
  }

  static TimeOfDay? _parseTime(String value) {
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  void _persistDraft() {
    unawaited(
      BookingDraftService.saveDraft(
        BookingDraft(
          parkingSpaceId: widget.parkingSpaceId,
          vehicleId: _vehicle?.id,
          startDate: _date(_startDate),
          endDate: _date(_endDate),
          startTime: _time(_startTime),
          endTime: _time(_endTime),
          slotId: _slot?.id,
          authorizedDriverName: _authorizedDriverController.text.trim(),
          savedAt: DateTime.now(),
        ),
      ),
    );
  }

  Future<void> _discardDraft() async {
    await BookingDraftService.clearDraft(widget.parkingSpaceId);
    if (!mounted) return;
    setState(() {
      _draftRestored = false;
      _pendingDraftSlotId = null;
      _authorizedDriverController.clear();
      _applyDefaultSchedule();
      _availability = null;
      _slot = null;
    });
    if (_vehicle != null) {
      await _checkAvailability();
    }
  }

  Future<void> _loadVehicles() async {
    BookingDraft? draft;
    try {
      draft = await BookingDraftService.loadDraft(widget.parkingSpaceId);
    } catch (_) {}

    try {
      AuthUser? me;
      try {
        me = await AuthService.fetchMe();
      } catch (_) {}

      if (me != null) {
        if (me.hasUnpaidBalance) {
          if (!mounted) return;
          setState(() {
            _currentUser = me;
            _accountBlockerTitle = 'Unpaid Balance Must Be Settled First';
            _accountBlockerMessage =
                'You have an unpaid completed parking balance of PHP ${me!.unpaidBalanceAmount.toStringAsFixed(2)}. Please open My Bookings to settle it before creating a new reservation.';
            _loading = false;
          });
          return;
        }
        if (!me.isAccountVerified) {
          if (!mounted) return;
          setState(() {
            _currentUser = me;
            _accountBlockerTitle = 'Account Verification Required';
            _accountBlockerMessage = !me!.emailVerified
                ? 'Please verify your email address from your Profile screen before booking.'
                : 'Your account is currently awaiting administrator approval before you can reserve parking.';
            _loading = false;
          });
          return;
        }
      }

      final result = await VehicleService.fetchVehicles();
      final approved = result.vehicles
          .where((vehicle) => vehicle.isApproved)
          .toList();
      if (!mounted) return;

      Vehicle? matchingVehicle;
      bool restored = false;

      if (draft != null) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final parsedStart = DateTime.tryParse(draft.startDate);
        final parsedEnd = DateTime.tryParse(draft.endDate);
        final parsedStartTime = _parseTime(draft.startTime);
        final parsedEndTime = _parseTime(draft.endTime);

        if (parsedStart != null &&
            !parsedStart.isBefore(today) &&
            parsedEnd != null &&
            parsedStartTime != null &&
            parsedEndTime != null) {
          final startDt = DateTime(
            parsedStart.year,
            parsedStart.month,
            parsedStart.day,
            parsedStartTime.hour,
            parsedStartTime.minute,
          );
          final endDt = DateTime(
            parsedEnd.year,
            parsedEnd.month,
            parsedEnd.day,
            parsedEndTime.hour,
            parsedEndTime.minute,
          );
          if (startDt.isBefore(now)) {
            final bumped = now.add(const Duration(hours: 1));
            _startDate = DateTime(bumped.year, bumped.month, bumped.day);
            _startTime = TimeOfDay(hour: bumped.hour, minute: 0);
            final bumpedEnd = bumped.add(const Duration(hours: 1));
            _endDate = DateTime(bumpedEnd.year, bumpedEnd.month, bumpedEnd.day);
            _endTime = TimeOfDay(hour: bumpedEnd.hour, minute: 0);
          } else {
            _startDate = parsedStart;
            _endDate = endDt.isAfter(startDt) ? parsedEnd : parsedStart;
            _startTime = parsedStartTime;
            _endTime = endDt.isAfter(startDt)
                ? parsedEndTime
                : TimeOfDay(hour: (parsedStartTime.hour + 1) % 24, minute: parsedStartTime.minute);
          }
          _pendingDraftSlotId = draft.slotId;
          if (draft.authorizedDriverName != null &&
              draft.authorizedDriverName!.isNotEmpty) {
            _authorizedDriverController.text = draft.authorizedDriverName!;
          }
          if (draft.vehicleId != null) {
            for (final v in approved) {
              if (v.id == draft.vehicleId) {
                matchingVehicle = v;
                break;
              }
            }
          }
          restored = true;
        }
      }

      if (matchingVehicle == null &&
          widget.initialVehicleType != null &&
          widget.initialVehicleType!.isNotEmpty) {
        try {
          matchingVehicle = approved.firstWhere(
            (v) => v.vehicleType.toLowerCase() == widget.initialVehicleType!.toLowerCase(),
          );
        } catch (_) {}
      }

      setState(() {
        _vehicles = approved;
        _vehicle = matchingVehicle ?? (approved.isEmpty ? null : approved.first);
        _draftRestored = restored;
        _loading = false;
      });
      if (approved.isNotEmpty) await _checkAvailability(showPopup: false);
    } catch (error) {
      if (!mounted) return;
      final hasOfflineDraft = draft != null;
      final msg = hasOfflineDraft
          ? '${error.toString()} (Your unfinished booking draft is saved locally and will restore once you reconnect.)'
          : error.toString();
      setState(() {
        _draftRestored = hasOfflineDraft;
        _error = msg;
        _loading = false;
      });
      AppErrorDialog.showWarning(
        context,
        title: 'Unable to Load Booking Details',
        message: msg,
      );
    }
  }

  String? _validateScheduleLocally() {
    final now = DateTime.now();
    final startDt = DateTime(
      _startDate.year,
      _startDate.month,
      _startDate.day,
      _startTime.hour,
      _startTime.minute,
    );
    final endDt = DateTime(
      _endDate.year,
      _endDate.month,
      _endDate.day,
      _endTime.hour,
      _endTime.minute,
    );
    if (startDt.isBefore(now.subtract(const Duration(minutes: 2)))) {
      return 'Choose a future schedule with an end later than its start.';
    }
    if (!endDt.isAfter(startDt)) {
      return 'End date and time must be later than the start date and time.';
    }
    final maxDate = DateTime(now.year, now.month, now.day).add(const Duration(days: 7));
    final startOnly = DateTime(_startDate.year, _startDate.month, _startDate.day);
    final endOnly = DateTime(_endDate.year, _endDate.month, _endDate.day);
    if (startOnly.isAfter(maxDate) || endOnly.isAfter(maxDate)) {
      return 'Advance reservations can only be booked up to 7 days ahead.';
    }
    return null;
  }

  Future<void> _checkAvailability({bool showPopup = true}) async {
    final vehicle = _vehicle;
    if (vehicle == null || _checking) return;

    final scheduleWarning = _validateScheduleLocally();
    if (scheduleWarning != null) {
      _persistDraft();
      final fullMsg = '$scheduleWarning (Your booking progress has been saved as a draft.)';
      setState(() {
        _availability = null;
        _slot = null;
        _error = fullMsg;
      });
      if (showPopup && mounted) {
        await AppErrorDialog.showWarning(
          context,
          title: 'Schedule Warning',
          message: fullMsg,
        );
      }
      return;
    }

    setState(() {
      _checking = true;
      _error = null;
      _slot = null;
    });

    try {
      final availability = await ReservationService.checkAvailability(
        parkingSpaceId: widget.parkingSpaceId,
        vehicleId: vehicle.id,
        reservationDate: _date(_startDate),
        endDate: _date(_endDate),
        startTime: _time(_startTime),
        endTime: _time(_endTime),
      );
      if (!mounted) return;
      ReservationSlot? restoredSlot;
      if (_pendingDraftSlotId != null) {
        for (final s in availability.slots) {
          if (s.id == _pendingDraftSlotId && s.isAvailable) {
            restoredSlot = s;
            break;
          }
        }
        _pendingDraftSlotId = null;
      }
      setState(() {
        _availability = availability;
        _slot = restoredSlot;
      });
    } catch (error) {
      if (!mounted) return;
      _persistDraft();
      final msg =
          '${error.toString()} (Your booking progress has been saved as a draft.)';
      setState(() {
        _availability = null;
        _error = msg;
      });
      if (showPopup) {
        await AppErrorDialog.showWarning(
          context,
          title: 'Availability Warning',
          message: msg,
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _submit() async {
    final vehicle = _vehicle;
    final slot = _slot;
    if (vehicle == null || slot == null || _submitting) return;
    setState(() => _submitting = true);

    try {
      final message = await ReservationService.createReservation(
        parkingSpaceId: widget.parkingSpaceId,
        vehicleId: vehicle.id,
        vehicleType: vehicle.vehicleType,
        parkingSlotId: slot.id,
        reservationDate: _date(_startDate),
        endDate: _date(_endDate),
        startTime: _time(_startTime),
        endTime: _time(_endTime),
        authorizedDriverName: _authorizedDriverController.text.trim(),
      );
      await BookingDraftService.clearDraft(widget.parkingSpaceId);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.check_circle_outline),
          title: const Text('Reservation sent'),
          content: Text(message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      _persistDraft();
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _pickDate(bool start) async {
    final current = start ? _startDate : _endDate;
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final maxDate = todayDate.add(const Duration(days: 7));
    final initial = current.isBefore(todayDate)
        ? todayDate
        : (current.isAfter(maxDate) ? maxDate : current);
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: start ? todayDate : _startDate,
      lastDate: maxDate,
    );
    if (selected == null) return;
    setState(() {
      if (start) {
        _startDate = selected;
        if (_endDate.isBefore(selected)) _endDate = selected;
        if (_endDate.isAfter(maxDate)) _endDate = maxDate;
      } else {
        _endDate = selected;
      }
      _availability = null;
      _slot = null;
    });
    _persistDraft();
    final warning = _validateScheduleLocally();
    if (warning != null && mounted) {
      await AppErrorDialog.showWarning(
        context,
        title: 'Schedule Warning',
        message: warning,
      );
    }
  }

  Future<void> _pickTime(bool start) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: start ? _startTime : _endTime,
    );
    if (selected == null) return;
    setState(() {
      if (start) {
        _startTime = selected;
      } else {
        _endTime = selected;
      }
      _availability = null;
      _slot = null;
    });
    _persistDraft();
    final warning = _validateScheduleLocally();
    if (warning != null && mounted) {
      await AppErrorDialog.showWarning(
        context,
        title: 'Schedule Warning',
        message: warning,
      );
    }
  }

  void _showError(Object error) {
    final message = error is ApiException ? error.message : error.toString();
    final isConflict = error is ApiException &&
        (error.statusCode == 409 ||
            message.toLowerCase().contains('conflict') ||
            message.toLowerCase().contains('already booked') ||
            message.toLowerCase().contains('collision') ||
            message.toLowerCase().contains('overlapping'));

    if (isConflict) {
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: Icon(
            Icons.event_busy_rounded,
            color: Colors.orange.shade800,
            size: 32,
          ),
          title: const Text('Slot Booking Collision Detected'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.shield_outlined, color: Colors.orange, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Database concurrency locking protected against double-booking for this time slot.',
                        style: TextStyle(fontSize: 14, color: Colors.brown),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _checkAvailability();
              },
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Choose Another Slot'),
            ),
          ],
        ),
      );
      return;
    }

    AppErrorDialog.show(
      context,
      title: 'Unable to Continue',
      message: message,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (!_loading && _accountBlockerMessage != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Reserve Parking')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: (_currentUser?.hasUnpaidBalance ?? false)
                        ? const Color(0xFFDC2626)
                        : const Color(0xFFD97706),
                    width: 1.5,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        (_currentUser?.hasUnpaidBalance ?? false)
                            ? Icons.account_balance_wallet_outlined
                            : Icons.verified_user_outlined,
                        size: 46,
                        color: (_currentUser?.hasUnpaidBalance ?? false)
                            ? const Color(0xFFDC2626)
                            : const Color(0xFFD97706),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _accountBlockerTitle ?? 'Booking Unavailable',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _accountBlockerMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 14, height: 1.45),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: const Text('Go Back'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Reserve Parking')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.parkingName,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 6),
                        Text(widget.address),
                        const SizedBox(height: 8),
                        Text(
                          widget.price,
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFF34D399)
                                : const Color(0xFF059669),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _buildPolicyCard(isDark),
                const SizedBox(height: 16),
                if (_vehicles.isEmpty)
                  _MessageCard(
                    icon: Icons.no_crash_outlined,
                    message:
                        'No approved vehicle is available. Submit a vehicle in Profile and wait for admin approval.',
                  )
                else ...[
                  if (_draftRestored) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.indigo.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.indigo.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.restore_rounded,
                            color: Colors.indigo.shade700,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Unfinished booking draft restored so you can continue where you left off.',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.indigo.shade200
                                    : Colors.indigo.shade900,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _discardDraft,
                            child: const Text('Discard'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  _MultiVehicleSwitcher(
                    vehicles: _vehicles,
                    selectedVehicle: _vehicle,
                    onVehicleChanged: (vehicle) {
                      setState(() {
                        _vehicle = vehicle;
                        _availability = null;
                        _slot = null;
                      });
                      _persistDraft();
                      _checkAvailability();
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _authorizedDriverController,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => _persistDraft(),
                    decoration: const InputDecoration(
                      labelText: 'Authorized Driver / Companion Name (Optional)',
                      hintText: 'e.g., Maria Santos — leave blank if you are driving',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 14,
                        color: theme.textTheme.bodySmall?.color,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Advance booking allowed up to 7 days ahead',
                        style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: MediaQuery.sizeOf(context).width >= 600
                        ? 4
                        : 2,
                    childAspectRatio: MediaQuery.sizeOf(context).width >= 600
                        ? 3.0
                        : 2.2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    children: [
                      _PickerTile(
                        label: 'Start date',
                        value: _date(_startDate),
                        icon: Icons.calendar_today_outlined,
                        onTap: () => _pickDate(true),
                      ),
                      _PickerTile(
                        label: 'End date',
                        value: _date(_endDate),
                        icon: Icons.event_outlined,
                        onTap: () => _pickDate(false),
                      ),
                      _PickerTile(
                        label: 'Start time',
                        value: _startTime.format(context),
                        icon: Icons.schedule_outlined,
                        onTap: () => _pickTime(true),
                      ),
                      _PickerTile(
                        label: 'End time',
                        value: _endTime.format(context),
                        icon: Icons.more_time_outlined,
                        onTap: () => _pickTime(false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _checking ? null : _checkAvailability,
                    icon: _checking
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                    label: Text(
                      _checking ? 'Checking...' : 'Check availability',
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _MessageCard(
                      icon: Icons.warning_amber_rounded,
                      message: _error!,
                      isWarning: true,
                    ),
                  ],
                  if (_availability != null) ...[
                    const SizedBox(height: 16),
                    VisualParkingGrid(
                      slots: _availability!.slots,
                      selectedSlot: _slot,
                      layoutConfig: _availability!.layoutConfig,
                      slotCountsByVehicleType:
                          _availability!.slotCountsByVehicleType,
                      selectedVehicleType: _vehicle?.vehicleType,
                      onSlotSelected: (slot) {
                        setState(() => _slot = slot);
                        _persistDraft();
                      },
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: _slot == null || _submitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: _submitting
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_outlined),
                      label: Text(
                        _submitting ? 'Submitting...' : 'Submit reservation',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      );
  }

  Widget _buildPolicyCard(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF064E3B).withValues(alpha: 0.25)
            : const Color(0xFF10B981).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? const Color(0xFF059669).withValues(alpha: 0.45)
              : const Color(0xFF10B981).withValues(alpha: 0.35),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.shield_outlined,
                color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '1-Hour Downpayment & 60-Minute Grace Policy',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: isDark ? const Color(0xFF34D399) : const Color(0xFF065F46),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '• A 1-hour downpayment will be required upon owner approval to lock your slot.\n'
            '• Your slot is reserved for up to 60 minutes after scheduled arrival.\n'
            '• If you do not arrive within 60 minutes, the booking is auto-cancelled and the 1-hour downpayment is forfeited to compensate the space owner.\n'
            '• Remaining balance is payable upon exit.',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? const Color(0xFFA7F3D0) : const Color(0xFF047857),
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  static String _time(TimeOfDay value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: Icon(icon),
        ),
        child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.icon,
    required this.message,
    this.isWarning = false,
  });

  final IconData icon;
  final String message;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = const Color(0xFFD97706);

    return Card(
      color: isWarning
          ? (isDark
              ? accent.withValues(alpha: 0.16)
              : const Color(0xFFFFFBEB))
          : null,
      shape: isWarning
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: accent.withValues(alpha: 0.45)),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: isWarning ? accent : null),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontWeight: isWarning ? FontWeight.w600 : FontWeight.normal,
                  color: isWarning
                      ? (isDark
                          ? const Color(0xFFFDE68A)
                          : const Color(0xFF92400E))
                      : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MultiVehicleSwitcher extends StatelessWidget {
  const _MultiVehicleSwitcher({
    required this.vehicles,
    required this.selectedVehicle,
    required this.onVehicleChanged,
  });

  final List<Vehicle> vehicles;
  final Vehicle? selectedVehicle;
  final ValueChanged<Vehicle> onVehicleChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(Icons.directions_car_rounded, size: 18, color: colors.primary),
                const SizedBox(width: 6),
                const Text(
                  'Select Vehicle for Reservation',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
              ],
            ),
            Text(
              '${vehicles.length} Available',
              style: TextStyle(fontSize: 14, color: colors.onSurfaceVariant, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 86,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: vehicles.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final vehicle = vehicles[index];
              final isSelected = selectedVehicle?.id == vehicle.id;

              return InkWell(
                onTap: () => onVehicleChanged(vehicle),
                borderRadius: BorderRadius.circular(12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 220,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colors.primaryContainer.withValues(alpha: 0.7)
                        : colors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected ? colors.primary : colors.outlineVariant,
                      width: isSelected ? 2 : 1,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: colors.primary.withValues(alpha: 0.15),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? colors.primary
                              : colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          vehicle.vehicleType.toLowerCase().contains('motor')
                              ? Icons.two_wheeler_rounded
                              : Icons.directions_car_filled_rounded,
                          color: isSelected ? colors.onPrimary : colors.primary,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    vehicle.plateNumber,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14,
                                      letterSpacing: 0.5,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (isSelected) ...[
                                  const SizedBox(width: 4),
                                  Icon(Icons.check_circle_rounded, size: 14, color: colors.primary),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${vehicle.vehicleType} • ${vehicle.isShared ? 'Shared by ${vehicle.ownerName ?? 'Owner'}' : (vehicle.make.isNotEmpty ? vehicle.make : 'Default')}',
                              style: TextStyle(
                                fontSize: 12,
                                color: vehicle.isShared
                                    ? Colors.blue.shade700
                                    : colors.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

