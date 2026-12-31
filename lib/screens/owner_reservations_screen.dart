import 'package:flutter/material.dart';

import '../models/owner_reservation.dart';
import '../services/owner_operations_service.dart';
import '../utils/validators.dart';
import '../widgets/app_error_dialog.dart';
import '../widgets/digital_receipt_dialog.dart';
import '../widgets/export_records_sheet.dart';
import '../widgets/reservation_credential_dialog.dart';
import 'incident_reports_list_screen.dart';
import 'reservation_conversation_screen.dart';

class OwnerReservationsScreen extends StatefulWidget {
  const OwnerReservationsScreen({super.key});

  @override
  State<OwnerReservationsScreen> createState() =>
      _OwnerReservationsScreenState();
}

class _OwnerReservationsScreenState extends State<OwnerReservationsScreen> {
  String _status = '';
  bool _acting = false;
  List<OwnerReservation>? _reservations;
  bool _loading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final items = await OwnerOperationsService.fetchReservations(
        status: _status.isEmpty ? null : _status,
      );
      if (!mounted) return;
      setState(() {
        _reservations = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    try {
      final items = await OwnerOperationsService.fetchReservations(
        status: _status.isEmpty ? null : _status,
      );
      if (!mounted) return;
      setState(() {
        _reservations = items;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.toString();
      });
    }
  }

  void _setStatus(String status) {
    if (_status == status) return;
    _status = status;
    _fetch();
  }

  void _applyUpdatedReservation(OwnerReservation updated) {
    if (_reservations == null) return;
    final list = List<OwnerReservation>.from(_reservations!);
    final idx = list.indexWhere((r) => r.id == updated.id);
    final matchesFilter = _status.isEmpty || updated.status == _status;
    if (idx != -1) {
      if (matchesFilter) {
        list[idx] = updated;
      } else {
        list.removeAt(idx);
      }
    } else if (matchesFilter) {
      list.insert(0, updated);
    }
    setState(() {
      _reservations = list;
      _errorMessage = null;
    });
  }

  Future<void> _perform(
    Future<OwnerReservationActionResult> Function() action, {
    VoidCallback? onOptimistic,
  }) async {
    if (_acting) return;
    setState(() {
      _acting = true;
    });

    onOptimistic?.call();

    try {
      final result = await action();
      if (!mounted) return;
      if (result.reservation != null) {
        _applyUpdatedReservation(result.reservation!);
      } else {
        await _refresh();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      await AppErrorDialog.show(
        context,
        title: 'Reservation Action Failed',
        message: error.toString(),
      );
      await _refresh();
    } finally {
      if (mounted) {
        setState(() {
          _acting = false;
        });
      }
    }
  }

  Future<void> _approve(OwnerReservation reservation) async {
    final notes = await _textDialog(
      title: 'Approve ${reservation.backupReference}',
      label: 'Optional arrival instructions',
      confirmLabel: 'Approve',
    );
    if (notes == null) return;
    await _perform(
      () => OwnerOperationsService.approveReservationWithResult(
        reservation.id,
        notes: notes,
      ),
      onOptimistic: () {
        setState(() {
          final idx =
              _reservations?.indexWhere((r) => r.id == reservation.id) ?? -1;
          if (idx != -1 && _reservations != null) {
            _reservations![idx] = _reservations![idx].copyWith(
              status: 'approved',
              ownerNotes: notes,
            );
          }
        });
      },
    );
  }

  Future<void> _reject(OwnerReservation reservation) async {
    final notes = await _textDialog(
      title: 'Reject ${reservation.backupReference}',
      label: 'Reason for rejection',
      confirmLabel: 'Reject',
      requireText: true,
    );
    if (notes == null) return;
    await _perform(
      () => OwnerOperationsService.rejectReservationWithResult(
        reservation.id,
        notes: notes,
      ),
      onOptimistic: () {
        setState(() {
          final idx =
              _reservations?.indexWhere((r) => r.id == reservation.id) ?? -1;
          if (idx != -1 && _reservations != null) {
            _reservations![idx] = _reservations![idx].copyWith(
              status: 'rejected',
              ownerNotes: notes,
            );
          }
        });
      },
    );
  }

  Future<void> _cancel(OwnerReservation reservation) async {
    final reason = await _textDialog(
      title: 'Cancel ${reservation.backupReference}',
      label: 'Optional cancellation reason',
      confirmLabel: 'Cancel reservation',
    );
    if (reason == null) return;
    await _perform(
      () => OwnerOperationsService.cancelReservationWithResult(
        reservation.id,
        reason: reason,
      ),
    );
  }

  Future<void> _markPaid(OwnerReservation reservation) async {
    final isCashSubmission = reservation.paymentMethod.toLowerCase() == 'cash';
    final amountDue =
        reservation.remainingBalance ?? reservation.totalAmount ?? 0.0;
    final method = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          isCashSubmission
              ? 'Confirm Cash Payment (${reservation.backupReference})'
              : 'Verify ${reservation.backupReference} payment',
        ),
        content: Text(
          isCashSubmission
              ? '${reservation.driverName} chose Cash settlement (PHP ${amountDue.toStringAsFixed(2)}). Confirm only after you have physically received the cash.'
              : 'Only confirm payment after checking the submitted proof or cash received.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back'),
          ),
          if (isCashSubmission) ...[
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(context, 'gcash'),
              icon: const Icon(Icons.phone_android_outlined),
              label: const Text('GCash Instead'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context, 'cash'),
              icon: const Icon(Icons.payments_outlined),
              label: const Text('Confirm Cash Received'),
            ),
          ] else ...[
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(context, 'cash'),
              icon: const Icon(Icons.payments_outlined),
              label: const Text('Cash'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, 'gcash'),
              icon: const Icon(Icons.phone_android_outlined),
              label: const Text('GCash'),
            ),
          ],
        ],
      ),
    );
    if (method == null) return;
    await _perform(
      () => OwnerOperationsService.markPaidWithResult(
        reservation.id,
        paymentMethod: method,
      ),
    );
  }

  Future<void> _approveExtension(OwnerReservation reservation) async {
    final notes = await _textDialog(
      title: 'Approve extension for ${reservation.backupReference}',
      label: 'Optional instructions for the driver',
      confirmLabel: 'Approve extension',
    );
    if (notes == null) return;
    await _perform(
      () => OwnerOperationsService.approveExtensionWithResult(
        reservation.id,
        notes: notes,
      ),
    );
  }

  Future<void> _rejectExtension(OwnerReservation reservation) async {
    final notes = await _textDialog(
      title: 'Reject extension for ${reservation.backupReference}',
      label: 'Reason for rejecting the extension',
      confirmLabel: 'Reject extension',
      requireText: true,
    );
    if (notes == null) return;
    await _perform(
      () => OwnerOperationsService.rejectExtensionWithResult(
        reservation.id,
        notes: notes,
      ),
    );
  }

  Future<void> _viewPaymentProof(OwnerReservation reservation) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      final bytes = await OwnerOperationsService.fetchPaymentProof(
        reservation.id,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('${reservation.backupReference} payment proof'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 620),
            child: InteractiveViewer(child: Image.memory(bytes)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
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

  Future<String?> _textDialog({
    required String title,
    required String label,
    required String confirmLabel,
    bool requireText = false,
  }) async {
    final controller = TextEditingController();
    String? validationMessage;

    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            minLines: 2,
            maxLines: 4,
            maxLength: 1000,
            decoration: InputDecoration(
              labelText: label,
              errorText: validationMessage,
              border: const OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (requireText && value.isEmpty) {
                  setDialogState(() {
                    validationMessage = 'Please provide a reason.';
                  });
                  return;
                }
                Navigator.pop(context, value);
              },
              child: Text(confirmLabel),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reservation Requests'),
        actions: [
          IconButton(
            tooltip: 'Download Owner Reports (CSV / PDF)',
            icon: const Icon(Icons.download_rounded),
            onPressed: () => ExportRecordsSheet.show(
              context,
              role: 'parking_owner',
            ),
          ),
          IconButton(
            tooltip: 'Space Damage & Incident Reports',
            icon: const Icon(Icons.report_problem_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      const IncidentReportsListScreen(isOwnerView: true),
                ),
              );
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(58),
          child: SizedBox(
            height: 58,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              children: [
                _FilterChip(
                  label: 'All',
                  selected: _status.isEmpty,
                  onSelected: () => _setStatus(''),
                ),
                for (final status in const [
                  'pending',
                  'approved',
                  'completed',
                  'rejected',
                  'cancelled',
                ]) ...[
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: _title(status),
                    selected: _status == status,
                    onSelected: () => _setStatus(status),
                  ),
                ],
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
            _ReservationMessage(
              message: _errorMessage!,
              onRetry: _fetch,
            )
          else if (_reservations == null || _reservations!.isEmpty)
            _ReservationMessage(
              message:
                  'No ${_status.isEmpty ? '' : '$_status '}reservations found.',
              onRetry: _fetch,
            )
          else
            RefreshIndicator(
              onRefresh: _refresh,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: _reservations!.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 12),
                    itemBuilder: (context, index) => _ReservationCard(
                      reservation: _reservations![index],
                      disabled: _acting,
                      onApprove: () => _approve(_reservations![index]),
                      onReject: () => _reject(_reservations![index]),
                      onCancel: () => _cancel(_reservations![index]),
                      onMarkPaid: () => _markPaid(_reservations![index]),
                      onApproveExtension: () =>
                          _approveExtension(_reservations![index]),
                      onRejectExtension: () =>
                          _rejectExtension(_reservations![index]),
                      onViewPaymentProof: () =>
                          _viewPaymentProof(_reservations![index]),
                      onReceipt: () => DigitalReceiptDialog.showForOwner(
                        context,
                        _reservations![index],
                      ),
                      onContact: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ReservationConversationScreen(
                            reservationId: _reservations![index].id,
                            otherPartyName: _reservations![index].driverName,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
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

  static String _title(String value) {
    if (value.isEmpty) return value;
    return '${value[0].toUpperCase()}${value.substring(1)}';
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
    );
  }
}

class _ReservationCard extends StatefulWidget {
  const _ReservationCard({
    required this.reservation,
    required this.disabled,
    required this.onApprove,
    required this.onReject,
    required this.onCancel,
    required this.onMarkPaid,
    required this.onApproveExtension,
    required this.onRejectExtension,
    required this.onViewPaymentProof,
    required this.onReceipt,
    required this.onContact,
  });

  final OwnerReservation reservation;
  final bool disabled;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onCancel;
  final VoidCallback onMarkPaid;
  final VoidCallback onApproveExtension;
  final VoidCallback onRejectExtension;
  final VoidCallback onViewPaymentProof;
  final VoidCallback onReceipt;
  final VoidCallback onContact;

  static String _title(String value) {
    if (value.isEmpty) return value;
    return value
        .split('_')
        .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }

  @override
  State<_ReservationCard> createState() => _ReservationCardState();
}

class _ReservationCardState extends State<_ReservationCard> {
  bool _expanded = false;

  static IconData _vehicleIconFor(String label) {
    final lower = label.toLowerCase();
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
    final onApprove = widget.onApprove;
    final onReject = widget.onReject;
    final onCancel = widget.onCancel;
    final onMarkPaid = widget.onMarkPaid;
    final onApproveExtension = widget.onApproveExtension;
    final onRejectExtension = widget.onRejectExtension;
    final onViewPaymentProof = widget.onViewPaymentProof;
    final onReceipt = widget.onReceipt;
    final onContact = widget.onContact;

    final colors = Theme.of(context).colorScheme;
    final statusColor = _statusColor(reservation.status, colors);
    final vehicleIcon = _vehicleIconFor(reservation.vehicleLabel);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Collapsible Summary Header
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
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(vehicleIcon, size: 19, color: statusColor),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${reservation.driverName} · ${reservation.parkingSpaceName}',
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
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        _Badge(label: reservation.status, color: statusColor),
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
                            '${reservation.scheduleLabel} • ${reservation.vehicleLabel}',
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

            // Quick Primary CTA stays visible on Pending / Payment-To-Confirm even while collapsed
            if (!_expanded && (reservation.isPending || reservation.canMarkPaid)) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (reservation.isPending)
                    FilledButton.icon(
                      onPressed: disabled ? null : onApprove,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.check_circle_outline, size: 17),
                      label: const Text('Approve'),
                    ),
                  if (reservation.isPending)
                    OutlinedButton.icon(
                      onPressed: disabled ? null : onReject,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                        side: const BorderSide(color: Color(0xFFDC2626)),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.block_outlined, size: 17),
                      label: const Text('Reject'),
                    ),
                  if (reservation.canMarkPaid)
                    FilledButton.icon(
                      onPressed: disabled ? null : onMarkPaid,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.verified_outlined, size: 17),
                      label: Text(
                        reservation.paymentMethod.toLowerCase() == 'cash'
                            ? 'Confirm Cash Payment'
                            : 'Verify Payment',
                      ),
                    ),
                ],
              ),
            ],

            if (_expanded) ...[
            const Divider(height: 24),
            ReservationProgressTracker(
              status: reservation.status,
              paymentStatus: reservation.paymentStatus,
              timeIn: reservation.timeIn,
              timeOut: reservation.timeOut,
              isDownpaymentPaid: reservation.isDownpaymentPaid,
            ),
            const SizedBox(height: 14),
            _DetailRow(
              icon: Icons.person_outline,
              title: reservation.driverName,
              subtitle: reservation.backupReference,
            ),
            _DetailRow(
              icon: vehicleIcon,
              title: reservation.vehicleLabel,
              subtitle: 'Verify this vehicle when it arrives.',
            ),
            _DetailRow(
              icon: Icons.schedule_outlined,
              title: reservation.scheduleLabel,
              subtitle: 'Reserved schedule',
            ),
            _DetailRow(
              icon: Icons.payments_outlined,
              title: reservation.totalAmount == null
                  ? 'Amount not yet computed'
                  : 'PHP ${reservation.totalAmount!.toStringAsFixed(2)}',
              subtitle: reservation.paymentStatus == 'paid'
                  ? 'Paid in full${reservation.paymentMethod.isEmpty ? '' : ' via ${reservation.paymentMethod.toUpperCase()}'}'
                  : (reservation.paymentStatus == 'pending_verification'
                        ? (reservation.paymentMethod.toLowerCase() == 'cash'
                              ? 'Cash payment pending your confirmation • Due: PHP ${(reservation.remainingBalance ?? reservation.totalAmount ?? 0.0).toStringAsFixed(2)}'
                              : 'Pending verification${reservation.paymentMethod.isEmpty ? '' : ' via ${reservation.paymentMethod.toUpperCase()}'}')
                        : (reservation.isDownpaymentPaid
                              ? '1-hr downpayment (PHP ${(reservation.downpaymentAmount ?? 0.0).toStringAsFixed(2)}) paid • Balance: PHP ${(reservation.remainingBalance ?? 0.0).toStringAsFixed(2)}'
                              : (reservation.status == 'approved'
                                    ? 'Awaiting mandatory 1-hr downpayment (PHP ${(reservation.downpaymentAmount ?? 0.0).toStringAsFixed(2)})'
                                    : '${_title(reservation.paymentStatus)}${reservation.paymentMethod.isEmpty ? '' : ' via ${reservation.paymentMethod.toUpperCase()}'}'))),
            ),
            if (reservation.canMarkPaid) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: 0.65),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      reservation.paymentMethod.toLowerCase() == 'cash'
                          ? Icons.payments_rounded
                          : Icons.verified_user_outlined,
                      color: Colors.amber.shade900,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            reservation.paymentMethod.toLowerCase() == 'cash'
                                ? 'Action Required: Confirm Cash Payment'
                                : 'Action Required: Verify Payment',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: Colors.amber.shade900,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            reservation.paymentMethod.toLowerCase() == 'cash'
                                ? '${reservation.driverName} chose Cash (PHP ${(reservation.remainingBalance ?? reservation.totalAmount ?? 0.0).toStringAsFixed(2)}). Tap "Confirm Cash Payment" once you receive the cash.'
                                : '${reservation.driverName} submitted payment proof. Review and confirm payment receipt.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (reservation.ownerNotes.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Owner notes: ${reservation.ownerNotes}',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ],
            if (reservation.extensionStatus.isNotEmpty) ...[
              const SizedBox(height: 8),
              _DetailRow(
                icon: Icons.more_time_outlined,
                title:
                    'Extension ${_title(reservation.extensionStatus)}${reservation.extensionEndDate.isEmpty ? '' : ' to ${reservation.extensionEndDate} ${reservation.extensionEndTime}'}',
                subtitle: reservation.extensionReason.isEmpty
                    ? 'No reason provided'
                    : reservation.extensionReason,
              ),
            ],
            if (reservation.status == 'cancelled' &&
                reservation.cancellationReason.isNotEmpty) ...[
              const SizedBox(height: 8),
              _DetailRow(
                icon: Icons.cancel_outlined,
                title: 'Reservation Voided / Cancelled',
                subtitle: reservation.cancellationReason,
              ),
            ],
            if (reservation.isNoShowCancelled) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.6)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.cancel_schedule_send_rounded, color: Colors.red, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Auto-Cancelled: 60-Minute No-Show',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.red),
                          ),
                          Text(
                            'Driver did not arrive within 60 mins. The 1-hr downpayment (PHP ${reservation.downpaymentAmount?.toStringAsFixed(2) ?? '0.00'}) is forfeited to you.',
                            style: const TextStyle(fontSize: 12, color: Colors.red),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (reservation.isPending ||
                reservation.canCancel ||
                reservation.canMarkPaid ||
                reservation.hasPendingExtension ||
                reservation.hasPaymentProof ||
                reservation.status == 'approved' ||
                reservation.status == 'completed') ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (reservation.isPending)
                    FilledButton.icon(
                      onPressed: disabled ? null : onApprove,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Approve'),
                    ),
                  if (reservation.isPending)
                    OutlinedButton.icon(
                      onPressed: disabled ? null : onReject,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFEF4444),
                        side: const BorderSide(color: Color(0xFFEF4444)),
                      ),
                      icon: const Icon(Icons.block_outlined),
                      label: const Text('Reject'),
                    ),
                  if (reservation.canMarkPaid)
                    FilledButton.icon(
                      onPressed: disabled ? null : onMarkPaid,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.verified_outlined),
                      label: Text(
                        reservation.paymentMethod.toLowerCase() == 'cash'
                            ? 'Confirm Cash Payment'
                            : 'Verify payment',
                      ),
                    ),
                  if (reservation.hasPaymentProof)
                    OutlinedButton.icon(
                      onPressed: disabled ? null : onViewPaymentProof,
                      icon: const Icon(Icons.receipt_long_outlined),
                      label: const Text('View proof'),
                    ),
                  if (reservation.paymentStatus == 'paid')
                    FilledButton.tonalIcon(
                      onPressed: disabled ? null : onReceipt,
                      icon: const Icon(Icons.receipt_long_rounded),
                      label: const Text('View E-Receipt'),
                    ),
                  if (reservation.status == 'approved' &&
                      reservation.timeOut == null)
                    FilledButton.icon(
                      onPressed: disabled ? null : onContact,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB), // Solid Blue
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.forum_outlined),
                      label: const Text('Message driver'),
                    ),
                  if (reservation.hasPendingExtension)
                    FilledButton.icon(
                      onPressed: disabled ? null : onApproveExtension,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFF59E0B),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.more_time_outlined),
                      label: const Text('Approve extension'),
                    ),
                  if (reservation.hasPendingExtension)
                    OutlinedButton.icon(
                      onPressed: disabled ? null : onRejectExtension,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFEF4444),
                        side: const BorderSide(color: Color(0xFFEF4444)),
                      ),
                      icon: const Icon(Icons.timer_off_outlined),
                      label: const Text('Reject extension'),
                    ),
                  if (reservation.canCancel && !reservation.isPending)
                    TextButton.icon(
                      onPressed: disabled ? null : onCancel,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                      ),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Cancel'),
                    ),
                ],
              ),
            ],
            ],
          ],
        ),
      ),
    );
  }

  static String _title(String value) => _ReservationCard._title(value);

  static Color _statusColor(String status, ColorScheme colors) {
    return switch (status.toLowerCase()) {
      'approved' || 'completed' => const Color(0xFF16A34A), // Common Green
      'rejected' || 'cancelled' || 'no_show' => const Color(0xFFDC2626), // Common Red
      _ => const Color(0xFFD97706), // Common Yellow/Amber
    };
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        _ReservationCard._title(label),
        style: TextStyle(color: color, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _ReservationMessage extends StatelessWidget {
  const _ReservationMessage({required this.message, required this.onRetry});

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
