import 'dart:async';
import 'package:flutter/material.dart';

import '../models/driver_reservation.dart';
import '../models/rebook_alternative.dart';
import '../services/api_client.dart';
import '../services/offline_parking_pass_service.dart';
import '../services/reservation_service.dart';
import '../utils/validators.dart';
import '../widgets/app_error_dialog.dart';
import '../widgets/digital_receipt_dialog.dart';
import '../widgets/export_records_sheet.dart';
import '../widgets/extend_parking_dialog.dart';
import '../widgets/live_overstay_tracker_card.dart';
import '../widgets/rebook_selection_dialog.dart';
import '../widgets/reservation_action_dialogs.dart';
import '../widgets/reservation_credential_dialog.dart';
import 'find_screen.dart';
import 'incident_report_screen.dart';
import 'map_screen.dart';
import 'reservation_conversation_screen.dart';

class ReservationsScreen extends StatefulWidget {
  const ReservationsScreen({
    super.key,
    this.initialTabIndex = 0,
    this.isActive = true,
  });

  final int initialTabIndex;
  final bool isActive;

  @override
  State<ReservationsScreen> createState() => _ReservationsScreenState();
}

class _ReservationsScreenState extends State<ReservationsScreen>
    with SingleTickerProviderStateMixin {
  List<DriverReservation>? _reservations;
  bool _loading = true;
  String? _errorMessage;
  bool _acting = false;
  bool _refreshing = false;
  bool _shouldPollStatus = false;
  bool _disposed = false;
  Timer? _statusPollTimer;
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
    _fetch();
  }

  @override
  void didUpdateWidget(covariant ReservationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive && !widget.isActive) {
      _stopStatusPoll();
    } else if (!oldWidget.isActive && widget.isActive) {
      unawaited(_refresh());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stopStatusPoll();
    _tabController.dispose();
    super.dispose();
  }

  List<DriverReservation> get _activeBookings =>
      _reservations
          ?.where((r) => r.status.trim().toLowerCase() == 'approved')
          .toList() ??
      [];

  List<DriverReservation> get _pendingBookings =>
      _reservations
          ?.where((r) {
            final s = r.status.trim().toLowerCase();
            return s == 'pending' || s == 'queued';
          })
          .toList() ??
      [];

  List<DriverReservation> get _historyBookings =>
      _reservations
          ?.where((r) {
            final s = r.status.trim().toLowerCase();
            return s == 'completed' ||
                s == 'cancelled' ||
                s == 'rejected' ||
                (s != 'approved' && s != 'pending' && s != 'queued');
          })
          .toList() ??
      [];

  void _stopStatusPoll() {
    _statusPollTimer?.cancel();
    _statusPollTimer = null;
  }

  void _scheduleNextStatusPoll() {
    if (_disposed || !mounted || !_shouldPollStatus || !widget.isActive) return;
    _stopStatusPoll();
    _statusPollTimer = Timer(const Duration(seconds: 8), () {
      if (_disposed || !mounted || !_shouldPollStatus || !widget.isActive || _refreshing) {
        return;
      }
      unawaited(_refresh());
    });
  }

  void _checkPendingPoll(List<DriverReservation>? items) {
    final shouldPoll = items?.any((r) {
          final status = r.status.toLowerCase();
          if (status == 'pending') return true;
          if (status == 'approved' &&
              !r.isDownpaymentPaid &&
              r.paymentStatus != 'paid') {
            return true;
          }
          return false;
        }) ??
        false;
    _shouldPollStatus = shouldPoll;
    if (shouldPoll) {
      if (_statusPollTimer == null || !_statusPollTimer!.isActive) {
        _scheduleNextStatusPoll();
      }
    } else {
      _stopStatusPoll();
    }
  }

  Future<void> _fetch() async {
    _stopStatusPoll();
    _refreshing = true;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final items = await ReservationService.fetchReservations();
      await OfflineParkingPassService.cacheReservations(items);
      if (!mounted || _disposed) return;
      setState(() {
        _reservations = items;
        _loading = false;
      });
      _checkPendingPoll(items);
    } catch (error) {
      if (!mounted || _disposed) return;
      setState(() {
        _errorMessage = error.toString();
        _loading = false;
      });
    } finally {
      _refreshing = false;
      if (mounted && !_disposed && _shouldPollStatus) {
        _scheduleNextStatusPoll();
      }
    }
  }

  Future<void> _refresh() async {
    if (_disposed || _refreshing) return;
    _refreshing = true;
    _stopStatusPoll();
    try {
      final items = await ReservationService.fetchReservations();
      await OfflineParkingPassService.cacheReservations(items);
      if (!mounted || _disposed) return;
      setState(() {
        _reservations = items;
        _errorMessage = null;
      });
      _checkPendingPoll(items);
    } catch (error) {
      if (!mounted || _disposed) return;
      setState(() {
        _errorMessage = error.toString();
      });
    } finally {
      _refreshing = false;
      if (mounted && !_disposed && _shouldPollStatus) {
        _scheduleNextStatusPoll();
      }
    }
  }

  Future<void> _applyUpdatedReservation(DriverReservation updated) async {
    if (_reservations == null) {
      await _refresh();
      return;
    }
    final list = List<DriverReservation>.from(_reservations!);
    final idx = list.indexWhere((r) => r.id == updated.id);
    if (idx != -1) {
      list[idx] = updated;
    } else {
      list.insert(0, updated);
    }
    await OfflineParkingPassService.cacheReservations(list);
    if (!mounted || _disposed) return;
    setState(() {
      _reservations = list;
      _errorMessage = null;
    });
    _checkPendingPoll(list);
  }

  Future<ReservationActionResult?> _performWithResult(
    Future<ReservationActionResult> Function() action,
  ) async {
    if (_acting) return null;
    setState(() {
      _acting = true;
    });
    try {
      final result = await action();
      if (!mounted) return result;
      if (result.reservation != null) {
        await _applyUpdatedReservation(result.reservation!);
      } else {
        await _refresh();
      }
      if (!mounted) return result;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return result;
    } catch (error) {
      if (!mounted) return null;
      await AppErrorDialog.show(
        context,
        title: 'Unable to Update Reservation',
        message: error.toString(),
      );
      return null;
    } finally {
      if (mounted) {
        setState(() {
          _acting = false;
        });
      }
    }
  }

  Future<void> _perform(Future<String> Function() action) async {
    await _performWithResult(
      () async => ReservationActionResult(message: await action()),
    );
  }

  Future<void> _cancel(DriverReservation reservation) async {
    final controller = TextEditingController();
    final ref = Validators.formatReservationNumber(
      reservation.backupReference,
      id: reservation.id,
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Cancel $ref?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              maxLength: 1000,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Optional reason',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm Cancellation'),
          ),
        ],
      ),
    );
    final reason = controller.text.trim();
    controller.dispose();
    if (confirmed != true) return;
    await _performWithResult(
      () => ReservationService.cancelWithResult(reservation.id, reason: reason),
    );
  }

  Future<void> _rebook(DriverReservation reservation) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    RebookAlternativesResponse? data;
    try {
      data = await ReservationService.fetchRebookAlternatives(reservation.id);
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Unable to load alternatives'),
            content: Text(e.toString()),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      }
      return;
    }

    if (!mounted) return;
    Navigator.pop(context);

    if (data.alternatives.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.search_off_rounded, size: 40, color: Colors.amber),
          title: const Text('No Nearby Spaces Available'),
          content: const Text(
            'We could not find any other nearby parking spaces with available slots for your vehicle type at this time.\n\nYou can cancel your reservation without penalty.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Keep Reservation'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                Navigator.pop(ctx);
                _cancel(reservation);
              },
              child: const Text('Cancel Reservation'),
            ),
          ],
        ),
      );
      return;
    }

    final selection = await RebookSelectionDialog.show(
      context,
      reservation: reservation,
      alternativesResponse: data,
    );

    if (selection == null) return;

    await _performWithResult(
      () => ReservationService.rebookReservationWithResult(
        reservationId: reservation.id,
        targetParkingSpaceId: selection.targetParkingSpaceId,
        targetParkingSlotId: selection.targetParkingSlotId,
      ),
    );
  }

  Future<void> _reschedule(DriverReservation reservation) async {
    if (reservation.vehicleId <= 0) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Vehicle unavailable'),
          content: const Text(
            'This reservation is missing its vehicle record and cannot be rescheduled.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }

    final selection = await showRescheduleDialog(context, reservation);
    if (selection == null) return;
    await _performWithResult(
      () => ReservationService.rescheduleWithResult(
        reservationId: reservation.id,
        vehicleId: reservation.vehicleId,
        reservationDate: selection.reservationDate,
        endDate: selection.endDate,
        startTime: selection.startTime,
        endTime: selection.endTime,
        reason: selection.reason,
      ),
    );
  }

  Future<void> _feedback(DriverReservation reservation) async {
    final selection = await showFeedbackDialog(context, reservation);
    if (selection == null) return;
    await _perform(
      () => ReservationService.submitFeedback(
        reservationId: reservation.id,
        rating: selection.rating,
        comment: selection.comment,
      ),
    );
  }

  Future<void> _extend(DriverReservation reservation) async {
    final refreshed = await ExtendParkingDialog.show(context, reservation);
    if (refreshed == true) {
      await _refresh();
    }
  }

  Future<void> _pay(DriverReservation reservation) async {
    final isPayingDownpayment =
        !reservation.isDownpaymentPaid && reservation.paymentStatus != 'paid';
    final selection = await showBillingPaymentDialog(context, reservation);
    if (selection == null) return;
    final file = selection.proof;
    final result = await _performWithResult(
      () async => ReservationService.submitPaymentWithResult(
        reservationId: reservation.id,
        paymentMethod: selection.method,
        referenceNumber: selection.gcashReference,
        paymentProof: file == null
            ? null
            : UploadFileData(
                bytes: await file.readAsBytes(),
                filename: file.name,
              ),
      ),
    );

    if (!mounted || result == null) return;

    final updated = result.reservation ?? reservation;
    final isNowPaid = updated.paymentStatus == 'paid';

    if (isPayingDownpayment && reservation.status != 'completed') {
      final hasInstantVerification =
          isNowPaid ||
          (selection.gcashReference != null &&
              selection.gcashReference!.isNotEmpty);
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: Text(
            hasInstantVerification
                ? '1-Hour Downpayment Confirmed'
                : 'Downpayment Proof Submitted',
          ),
          content: Text(
            hasInstantVerification
                ? 'Your mandatory 1-hour downpayment for ${reservation.parkingSpaceName} has been confirmed! Your QR Gate Pass is now unlocked and ready for checkpoint entry.'
                : 'Your downpayment receipt for ${reservation.parkingSpaceName} has been submitted and is awaiting owner verification to unlock your QR Gate Pass.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Got it'),
            ),
          ],
        ),
      );
      return;
    }

    if (reservation.status == 'completed') {
      if (!isNowPaid) {
        final isCash = selection.method == 'cash';
        await showDialog<void>(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            icon: const Icon(
              Icons.hourglass_top_rounded,
              color: Color(0xFFD97706),
              size: 32,
            ),
            title: Text(
              isCash
                  ? 'Awaiting Provider Cash Confirmation'
                  : 'Awaiting Provider Verification',
            ),
            content: Text(
              isCash
                  ? 'Your cash payment for ${reservation.parkingSpaceName} has been submitted. Please hand the cash to the parking space provider so they can confirm receipt in their app. Your E-Receipt and rating will unlock once confirmed.'
                  : 'Your payment proof for ${reservation.parkingSpaceName} has been submitted and is awaiting confirmation from the parking space provider.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Got it'),
              ),
            ],
          ),
        );
        return;
      }

      final shouldRate = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: const Text('Payment Verified'),
          content: Text(
            'Your payment for ${reservation.parkingSpaceName} has been confirmed.\n\nWould you like to rate and review this parking space now?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Maybe Later'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogCtx, true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFEA580C),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.star_rounded, size: 18),
              label: const Text('Rate Parking Space'),
            ),
          ],
        ),
      );

      if (shouldRate == true && mounted) {
        await _feedback(updated);
      }
    }
  }

  Future<void> _showCredential(DriverReservation reservation) {
    return showReservationCredentialDialog(
      context: context,
      qrCode: reservation.qrCode,
      backupReference: reservation.backupReference,
      parkingSpaceName: reservation.parkingSpaceName,
    );
  }

  Widget _buildTab({
    required String title,
    required int count,
    required Color badgeColor,
    required IconData icon,
  }) {
    return Tab(
      height: 48,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 6),
          Text(title),
          if (count > 0) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: badgeColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBookingList({
    required List<DriverReservation> items,
    required IconData emptyIcon,
    required String emptyTitle,
    required String emptySubtitle,
    bool showFindButton = false,
  }) {
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primaryContainer
                            .withValues(alpha: 0.35),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        emptyIcon,
                        size: 40,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      emptyTitle,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      emptySubtitle,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.4,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (showFindButton) ...[
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF173B64),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          if (Navigator.of(context).canPop()) {
                            Navigator.of(context).pop();
                          } else {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const FindScreen(),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.search_rounded, size: 18),
                        label: const Text(
                          'Find Parking Spaces',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final reservation = items[index];
              return _ReservationCard(
                reservation: reservation,
                disabled: _acting,
                onCredential: () => _showCredential(reservation),
                onReschedule: () => _reschedule(reservation),
                onFeedback: () => _feedback(reservation),
                onCancel: () => _cancel(reservation),
                onExtend: () => _extend(reservation),
                onRebook: () => _rebook(reservation),
                onPay: () => _pay(reservation),
                onReceipt: () =>
                    DigitalReceiptDialog.showForDriver(context, reservation),
                onContact: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ReservationConversationScreen(
                      reservationId: reservation.id,
                      otherPartyName: reservation.ownerName,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Bookings'),
        actions: [
          IconButton(
            tooltip: 'Download My Bookings (CSV)',
            icon: const Icon(Icons.download_rounded),
            onPressed: () => ExportRecordsSheet.show(context, role: 'driver'),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: Theme.of(context).appBarTheme.backgroundColor,
            child: TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFFFACC15),
              indicatorWeight: 3.5,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white.withValues(alpha: 0.65),
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              tabs: [
                _buildTab(
                  title: 'Active',
                  count: _activeBookings.length,
                  badgeColor: const Color(0xFF10B981),
                  icon: Icons.local_parking_rounded,
                ),
                _buildTab(
                  title: 'Pending',
                  count: _pendingBookings.length,
                  badgeColor: const Color(0xFFF59E0B),
                  icon: Icons.hourglass_top_rounded,
                ),
                _buildTab(
                  title: 'History',
                  count: _historyBookings.length,
                  badgeColor: const Color(0xFF64748B),
                  icon: Icons.history_rounded,
                ),
              ],
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          if (_loading && _reservations == null)
            const Center(child: CircularProgressIndicator())
          else if (_errorMessage != null && _reservations == null)
            _Message(
              message: _errorMessage!,
              onRetry: _fetch,
            )
          else
            TabBarView(
              controller: _tabController,
              children: [
                _buildBookingList(
                  items: _activeBookings,
                  emptyIcon: Icons.local_parking_rounded,
                  emptyTitle: 'No Active Bookings',
                  emptySubtitle:
                      'You do not have any ongoing or confirmed parking reservations.',
                  showFindButton: true,
                ),
                _buildBookingList(
                  items: _pendingBookings,
                  emptyIcon: Icons.hourglass_empty_rounded,
                  emptyTitle: 'No Pending Requests',
                  emptySubtitle:
                      'All your parking reservation requests have been processed.',
                  showFindButton: false,
                ),
                _buildBookingList(
                  items: _historyBookings,
                  emptyIcon: Icons.history_rounded,
                  emptyTitle: 'No Past Transactions',
                  emptySubtitle:
                      'Completed, cancelled, and rejected parking transactions will appear here.',
                  showFindButton: false,
                ),
              ],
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

class _ReservationCard extends StatefulWidget {
  const _ReservationCard({
    required this.reservation,
    required this.disabled,
    required this.onCredential,
    required this.onReschedule,
    required this.onFeedback,
    required this.onCancel,
    required this.onExtend,
    required this.onRebook,
    required this.onPay,
    required this.onReceipt,
    required this.onContact,
  });

  final DriverReservation reservation;
  final bool disabled;
  final VoidCallback onCredential;
  final VoidCallback onReschedule;
  final VoidCallback onFeedback;
  final VoidCallback onCancel;
  final VoidCallback onExtend;
  final VoidCallback onRebook;
  final VoidCallback onPay;
  final VoidCallback onReceipt;
  final VoidCallback onContact;

  @override
  State<_ReservationCard> createState() => _ReservationCardState();
}

class _ReservationCardState extends State<_ReservationCard> {
  bool _expanded = false;

  static IconData _vehicleIconFor(String type) {
    final lower = type.toLowerCase();
    if (lower.contains('motor')) return Icons.two_wheeler_rounded;
    if (lower.contains('van') || lower.contains('pickup') || lower.contains('truck')) {
      return Icons.airport_shuttle_rounded;
    }
    return Icons.directions_car_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final reservation = widget.reservation;
    final disabled = widget.disabled;
    final onCredential = widget.onCredential;
    final onReschedule = widget.onReschedule;
    final onFeedback = widget.onFeedback;
    final onCancel = widget.onCancel;
    final onExtend = widget.onExtend;
    final onRebook = widget.onRebook;
    final onPay = widget.onPay;
    final onReceipt = widget.onReceipt;
    final onContact = widget.onContact;

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colors = theme.colorScheme;
    final isHistory = reservation.status == 'completed' ||
        reservation.status == 'cancelled' ||
        reservation.status == 'rejected' ||
        reservation.isNoShowCancelled;
    final needsDownpayment = reservation.status == 'approved' &&
        !reservation.isDownpaymentPaid &&
        reservation.paymentStatus != 'paid' &&
        reservation.timeIn == null;
    final badgeColor = needsDownpayment
        ? const Color(0xFFD97706)
        : _statusColor(reservation.status);
    final badgeLabel = needsDownpayment
        ? 'Approved • Downpayment Due'
        : _title(reservation.status);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Collapsible Summary Header (Low Cognitive Load)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            _vehicleIconFor(reservation.vehicleType),
                            size: 19,
                            color: badgeColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                reservation.parkingSpaceName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${Validators.formatReservationNumber(reservation.backupReference, id: reservation.id)} | ${reservation.slotLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: colors.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: badgeColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          _expanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: colors.onSurfaceVariant,
                          size: 24,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_outlined,
                          size: 14,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            '${reservation.scheduleLabel} • ${reservation.plateNumber} (${reservation.vehicleType})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _expanded ? 'Hide details' : 'Details',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: colors.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Quick Primary CTA stays visible on Active / Pending even while collapsed
            if (!_expanded && !isHistory) ...[
              if (reservation.needsRebook ||
                  (reservation.status == 'approved' &&
                      reservation.timeOut == null &&
                      (reservation.isDownpaymentPaid ||
                          reservation.paymentStatus == 'paid') &&
                      reservation.hasCredential) ||
                  (reservation.canSubmitPayment &&
                      reservation.paymentStatus == 'unpaid')) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (reservation.needsRebook)
                      FilledButton.icon(
                        onPressed: disabled ? null : onRebook,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.near_me_rounded, size: 16),
                        label: const Text('Rebook Nearest Space'),
                      ),
                    if (reservation.status == 'approved' &&
                        reservation.timeOut == null &&
                        (reservation.isDownpaymentPaid ||
                            reservation.paymentStatus == 'paid') &&
                        reservation.hasCredential)
                      FilledButton.icon(
                        onPressed: disabled ? null : onCredential,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFFACC15),
                          foregroundColor: const Color(0xFF0F172A),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.qr_code_2, size: 16),
                        label: const Text(
                          'QR Code',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    if (reservation.canSubmitPayment &&
                        reservation.paymentStatus == 'unpaid')
                      FilledButton.icon(
                        onPressed: disabled ? null : onPay,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.payment_outlined, size: 16),
                        label: Text(
                          reservation.isDownpaymentPaid
                              ? 'Pay Balance'
                              : 'Pay 1-Hr Downpayment',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                  ],
                ),
              ],
            ],

            if (_expanded) ...[
            if (reservation.isNoShowCancelled) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.15 : 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.4 : 0.5),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.timer_off_outlined, color: Color(0xFFEF4444), size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Auto-Cancelled (60-Minute No-Show)',
                            style: TextStyle(
                              color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626),
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'This booking was automatically cancelled because arrival was not recorded within 60 minutes after scheduled start (${reservation.startTime}). Per policy, the 1-hour downpayment (PHP ${(reservation.downpaymentAmount ?? 0.0).toStringAsFixed(2)}) has been forfeited to compensate the space owner.',
                            style: TextStyle(
                              color: isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B),
                              fontSize: 14,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (reservation.needsRebook) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: isDark ? 0.15 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: isDark ? 0.5 : 0.6),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.amber,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Action Required: Space Unavailable',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: isDark ? const Color(0xFFFDE68A) : Colors.amber.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      reservation.rebookReason.isNotEmpty
                          ? reservation.rebookReason
                          : 'The space provider reported this location unavailable. Please choose an option below:',
                      style: TextStyle(
                        fontSize: 14,
                        color: isDark ? const Color(0xFFFEF3C7) : Colors.amber.shade900,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: disabled ? null : onRebook,
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.amber.shade800,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                          icon: const Icon(Icons.near_me_rounded, size: 16),
                          label: const Text('Rebook Nearest Space'),
                        ),
                        OutlinedButton.icon(
                          onPressed: disabled ? null : onCancel,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.error,
                            side: BorderSide(
                              color: colors.error.withValues(alpha: 0.5),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                          icon: const Icon(Icons.cancel_outlined, size: 16),
                          label: const Text('Cancel Reservation'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const Divider(height: 26),
            ReservationProgressTracker(
              status: reservation.status,
              paymentStatus: reservation.paymentStatus,
              timeIn: reservation.timeIn,
              timeOut: reservation.timeOut,
              isDownpaymentPaid: reservation.isDownpaymentPaid,
            ),
            if (reservation.status == 'approved' &&
                !reservation.isDownpaymentPaid &&
                reservation.paymentStatus != 'paid' &&
                reservation.timeOut == null &&
                !reservation.isNoShowCancelled) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: isDark ? 0.15 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: isDark ? 0.5 : 0.6),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.lock_clock_rounded,
                          color: isDark ? const Color(0xFFFDE68A) : Colors.amber.shade900,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            reservation.paymentStatus == 'pending_verification'
                                ? 'Downpayment Proof Submitted'
                                : 'Action Required: Mandatory 1-Hour Downpayment',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: isDark ? const Color(0xFFFDE68A) : Colors.amber.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      reservation.paymentStatus == 'pending_verification'
                          ? 'Your downpayment receipt is awaiting provider verification. Your QR Gate Pass will unlock as soon as it is verified.'
                          : 'The parking provider has approved your reservation! Please pay the mandatory 1-hour downpayment (PHP ${(reservation.downpaymentAmount ?? reservation.totalAmount ?? 0.0).toStringAsFixed(2)}) via GCash to unlock your QR Gate Pass for entry.',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: isDark ? const Color(0xFFFEF3C7) : Colors.amber.shade900,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (reservation.paymentStatus == 'unpaid') ...[
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: disabled ? null : onPay,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                        icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                        label: Text(
                          'Pay 1-Hr Downpayment (PHP ${(reservation.downpaymentAmount ?? reservation.totalAmount ?? 0.0).toStringAsFixed(2)})',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (reservation.isQueued) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: isDark ? 0.15 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: isDark ? 0.5 : 0.65),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.hourglass_top_rounded,
                      color: isDark ? const Color(0xFFFDE68A) : Colors.amber.shade900,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'In Queue${reservation.queuePosition != null ? ' (#${reservation.queuePosition})' : ''} — Waiting for Slot Hold',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: isDark ? const Color(0xFFFDE68A) : Colors.amber.shade900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Another driver submitted an earlier request for this slot. No downpayment is required while queued—you will be automatically promoted if their request is cancelled or declined.',
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? const Color(0xFFFEF3C7) : Colors.amber.shade900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (reservation.status == 'completed' &&
                reservation.paymentStatus == 'pending_verification') ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: isDark ? 0.15 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: isDark ? 0.5 : 0.6),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.hourglass_top_rounded,
                          color: isDark
                              ? const Color(0xFFFDE68A)
                              : Colors.amber.shade900,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            reservation.paymentMethod.toLowerCase() == 'cash'
                                ? 'Awaiting Provider Cash Confirmation'
                                : 'Awaiting Provider Payment Verification',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: isDark
                                      ? const Color(0xFFFDE68A)
                                      : Colors.amber.shade900,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      reservation.paymentMethod.toLowerCase() == 'cash'
                          ? 'Please hand the cash directly to the parking space provider. Your payment will be marked paid once they confirm receipt.'
                          : 'Your payment proof has been submitted and is waiting for the parking space provider to verify.',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: isDark
                            ? const Color(0xFFFEF3C7)
                            : Colors.amber.shade900,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (reservation.status == 'approved' && reservation.timeOut == null && !reservation.isNoShowCancelled) ...[
              const SizedBox(height: 10),
              LiveOverstayTrackerCard(
                reservation: reservation,
                onExtensionRequested: onExtend,
              ),
            ],
            const SizedBox(height: 14),
            _line(Icons.schedule_outlined, reservation.scheduleLabel),
            _line(
              _vehicleIconFor(reservation.vehicleType),
              '${reservation.plateNumber} | ${reservation.vehicleType}',
            ),
            _line(Icons.payments_outlined, _paymentLabel(reservation)),
            if (reservation.ownerNotes.isNotEmpty)
              _line(Icons.notes_outlined, 'Owner: ${reservation.ownerNotes}'),
            if (reservation.extensionStatus.isNotEmpty)
              _line(
                Icons.more_time_outlined,
                'Extension ${_title(reservation.extensionStatus)}'
                '${reservation.extensionEndDate.isEmpty ? '' : ' to ${reservation.extensionEndDate} ${reservation.extensionEndTime}'}',
              ),
            if (reservation.feedbackRating != null)
              _line(
                Icons.star_outline_rounded,
                'Your feedback: ${reservation.feedbackRating}/5',
              ),
            if (reservation.status == 'approved' && reservation.timeIn != null && reservation.overstayStatus != 'normal')
              _line(
                Icons.warning_amber_outlined,
                '${_title(reservation.overstayStatus)} | ${reservation.overstayMinutes} minutes | PHP ${reservation.overstayAmount.toStringAsFixed(2)}',
              ),
            if (reservation.status == 'cancelled' &&
                reservation.cancellationReason.isNotEmpty)
              _line(
                Icons.cancel_outlined,
                'Cancellation: ${reservation.cancellationReason}',
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (reservation.canRebook || reservation.needsRebook)
                  FilledButton.icon(
                    onPressed: disabled ? null : onRebook,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFEA580C),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.near_me_outlined, size: 18),
                    label: const Text('Rebook Space', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                if (reservation.status == 'approved' &&
                    reservation.timeOut == null &&
                    (reservation.isDownpaymentPaid ||
                        reservation.paymentStatus == 'paid') &&
                    reservation.hasCredential)
                  FilledButton.icon(
                    onPressed: disabled ? null : onCredential,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFACC15), // Solid Yellow
                      foregroundColor: const Color(0xFF0F172A), // Dark Slate for high contrast & readability
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.qr_code_2, size: 18),
                    label: const Text('QR Code', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                if (reservation.status == 'approved' && reservation.timeOut == null)
                  FilledButton.icon(
                    onPressed: disabled
                        ? null
                        : () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => MapScreen(
                                  focusedParkingSpaceId: reservation.parkingSpaceId,
                                  startNavigationMode: true,
                                ),
                              ),
                            );
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488), // Deep Teal
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.directions_rounded, size: 18),
                    label: const Text('Directions', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                if (reservation.canReschedule)
                  FilledButton.icon(
                    onPressed: disabled ? null : onReschedule,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706), // Warm Amber
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                    label: const Text('Reschedule', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                if (reservation.canSubmitPayment &&
                    reservation.paymentStatus == 'unpaid')
                  FilledButton.icon(
                    onPressed: disabled ? null : onPay,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF059669), // Emerald Green
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.payment_outlined, size: 18),
                    label: Text(
                      reservation.isDownpaymentPaid
                          ? 'Pay Balance'
                          : 'Pay 1-Hr Downpayment',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                if (reservation.canExtend)
                  FilledButton.icon(
                    onPressed: disabled ? null : onExtend,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFEA580C), // Solid Orange
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.more_time_outlined, size: 18),
                    label: const Text('Extend Time', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                if (reservation.status == 'approved' &&
                    reservation.timeOut == null)
                  FilledButton.icon(
                    onPressed: disabled ? null : onContact,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB), // Solid Blue
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.forum_outlined, size: 18),
                    label: const Text('Message Provider', style: TextStyle(fontWeight: FontWeight.w700)),
                  )
                else if (reservation.status == 'completed')
                  FilledButton.icon(
                    onPressed: disabled ? null : onContact,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB), // Solid Blue
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.chat_bubble_outline, size: 18),
                    label: const Text('Messages (Read-Only)', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                if (reservation.canSubmitFeedback)
                  FilledButton.icon(
                    onPressed: disabled ? null : onFeedback,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFEA580C), // Solid Orange
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.star_rounded, size: 18),
                    label: const Text('Rate Parking', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                if (reservation.paymentStatus == 'paid')
                  FilledButton.icon(
                    onPressed: disabled ? null : onReceipt,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF334155), // Slate
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.receipt_long_rounded, size: 18),
                    label: const Text('E-Receipt', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                OutlinedButton.icon(
                  onPressed: disabled
                      ? null
                      : () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => IncidentReportScreen(
                                initialReservationId: reservation.id,
                                initialParkingSpaceId: reservation.parkingSpaceId,
                                initialReference: reservation.backupReference,
                                initialSpaceName: reservation.parkingSpaceName,
                                initialPlateNumber: reservation.plateNumber,
                              ),
                            ),
                          );
                        },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.report_problem_outlined, size: 18),
                  label: const Text('Report Incident', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                if (reservation.canCancel)
                  FilledButton.icon(
                    onPressed: disabled ? null : onCancel,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626), // Crimson Red
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
            ],
          ],
        ),
      ),
    );
  }

  static Widget _line(IconData icon, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19),
          const SizedBox(width: 9),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  static Color _statusColor(String status) => switch (status.toLowerCase()) {
    'approved' || 'completed' => const Color(0xFF16A34A), // Common Green
    'rejected' || 'cancelled' || 'no_show' => const Color(0xFFDC2626), // Common Red
    _ => const Color(0xFFD97706), // Common Yellow/Amber for Pending / Incomplete
  };

  static String _paymentLabel(DriverReservation reservation) {
    final dpAmount = reservation.downpaymentAmount ?? 0.0;
    if (reservation.isNoShowCancelled) {
      return '1-Hour Downpayment (PHP ${dpAmount.toStringAsFixed(2)}) forfeited (No-show)';
    }

    final totalStr = reservation.totalAmount != null
        ? 'PHP ${reservation.totalAmount!.toStringAsFixed(2)}'
        : null;

    final downpaymentNote = reservation.isDownpaymentPaid
        ? '1-hr downpayment (PHP ${dpAmount.toStringAsFixed(2)}) paid'
        : (dpAmount > 0
            ? '1-hr downpayment (PHP ${dpAmount.toStringAsFixed(2)}) pending'
            : null);

    return switch (reservation.paymentStatus) {
      'paid' => '${totalStr ?? ''}${totalStr != null ? ' | ' : ''}Payment verified',
      'pending_verification' =>
        '${totalStr ?? ''}${totalStr != null ? ' | ' : ''}Payment sent, awaiting owner verification',
      _ when reservation.status == 'completed' =>
        '${reservation.remainingBalance != null ? 'Balance Due: PHP ${reservation.remainingBalance!.toStringAsFixed(2)}' : (totalStr ?? '')} | Exit payment due',
      _ when reservation.isDownpaymentPaid =>
        '${downpaymentNote ?? ''} | Balance payable upon exit',
      _ when reservation.status == 'approved' =>
        '${downpaymentNote ?? 'Downpayment due'} | Balance payable upon exit',
      _ => 'Payable upon booking approval and exit',
    };
  }

  static String _title(String value) => value
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');
}

class _Message extends StatelessWidget {
  const _Message({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.event_note_outlined, size: 52),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
      ),
    );
  }
}
