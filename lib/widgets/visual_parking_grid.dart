import 'package:flutter/material.dart';

import '../models/parking_layout_config.dart';
import '../models/reservation_availability.dart';

enum ParkingGridLayout {
  floorPlan,
  compactGrid,
}

class VisualParkingGrid extends StatefulWidget {
  const VisualParkingGrid({
    super.key,
    required this.slots,
    required this.selectedSlot,
    required this.onSlotSelected,
    this.initialLayout = ParkingGridLayout.floorPlan,
    this.layoutConfig = const ParkingLayoutConfig(),
    this.slotCountsByVehicleType = const {},
    this.selectedVehicleType,
  });

  final List<ReservationSlot> slots;
  final ReservationSlot? selectedSlot;
  final ValueChanged<ReservationSlot> onSlotSelected;
  final ParkingGridLayout initialLayout;
  final ParkingLayoutConfig layoutConfig;
  final Map<String, int> slotCountsByVehicleType;
  final String? selectedVehicleType;

  @override
  State<VisualParkingGrid> createState() => _VisualParkingGridState();
}

class _VisualParkingGridState extends State<VisualParkingGrid> {
  late ParkingGridLayout _layout;

  @override
  void initState() {
    super.initState();
    _layout = widget.initialLayout;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (widget.slots.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: const Column(
          children: [
            Icon(Icons.local_parking_rounded, size: 36, color: Colors.grey),
            SizedBox(height: 8),
            Text(
              'No parking slots available for the selected schedule.',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header & Layout Switcher (Responsive Autofit for all phone widths)
        LayoutBuilder(
          builder: (context, constraints) {
            final isCompactPhone = constraints.maxWidth < 390;

            final switcher = SegmentedButton<ParkingGridLayout>(
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              segments: const [
                ButtonSegment(
                  value: ParkingGridLayout.floorPlan,
                  icon: Icon(Icons.layers_outlined, size: 16),
                  label: Text('Interactive Map', style: TextStyle(fontSize: 13)),
                ),
                ButtonSegment(
                  value: ParkingGridLayout.compactGrid,
                  icon: Icon(Icons.grid_view_rounded, size: 16),
                  label: Text('Grid', style: TextStyle(fontSize: 14)),
                ),
              ],
              selected: {_layout},
              onSelectionChanged: (selected) {
                if (selected.isNotEmpty) {
                  setState(() => _layout = selected.first);
                }
              },
            );

            if (isCompactPhone) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.dashboard_customize_outlined, size: 20, color: colors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Select Parking Bay',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: switcher,
                  ),
                ],
              );
            }

            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.dashboard_customize_outlined, size: 20, color: colors.primary),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Select Parking Bay',
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                switcher,
              ],
            );
          },
        ),
        const SizedBox(height: 10),

        // Vehicle-Type Capacity Breakdown + Auto-Assign Best Slot
        if (widget.slotCountsByVehicleType.isNotEmpty || widget.slots.any((s) => s.isAvailable)) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...widget.slotCountsByVehicleType.entries.map((entry) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    '${entry.key}: up to ${entry.value}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: colors.primary,
                    ),
                  ),
                );
              }),
              if (widget.slots.any((s) => s.isAvailable))
                ActionChip(
                  avatar: const Icon(Icons.auto_awesome_rounded, size: 15, color: Color(0xFF0891B2)),
                  label: const Text(
                    'Auto-Assign Best',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: _autoAssignBestSlot,
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],

        // Legend
        _buildLegend(context),
        const SizedBox(height: 14),

        // Selected Bay Banner
        if (widget.selectedSlot != null)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: widget.selectedSlot!.isPendingHold
                  ? const Color(0xFFD97706).withValues(alpha: 0.12)
                  : colors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: widget.selectedSlot!.isPendingHold
                    ? const Color(0xFFD97706).withValues(alpha: 0.5)
                    : colors.primary.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  widget.selectedSlot!.isPendingHold
                      ? Icons.hourglass_top_rounded
                      : Icons.check_circle_rounded,
                  color: widget.selectedSlot!.isPendingHold
                      ? const Color(0xFFD97706)
                      : colors.primary,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.selectedSlot!.isPendingHold
                        ? 'Selected: ${widget.selectedSlot!.label} (Held — Queue #${widget.selectedSlot!.pendingQueueCount + 1}; no payment until promoted)'
                        : 'Selected: ${widget.selectedSlot!.label} (Ready to reserve)',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: widget.selectedSlot!.isPendingHold
                          ? const Color(0xFFB45309)
                          : colors.primary,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => widget.onSlotSelected(widget.selectedSlot!),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  child: const Text('Change'),
                ),
              ],
            ),
          ),

        // Visual Viewport
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: _layout == ParkingGridLayout.floorPlan
              ? KeyedSubtree(
                  key: const ValueKey('interactive-map'),
                  child: _buildFloorPlanLayout(context),
                )
              : KeyedSubtree(
                  key: const ValueKey('compact-grid'),
                  child: _buildCompactGridLayout(context),
                ),
        ),
      ],
    );
  }

  void _autoAssignBestSlot() {
    final candidates = widget.slots.where((s) => s.isAvailable).toList();
    if (candidates.isEmpty) return;
    final isMoto = (widget.selectedVehicleType ?? '').toLowerCase().contains('motorcycle');
    candidates.sort((a, b) {
      if (isMoto) {
        final aShared = a.isSharedMotorcycleMode ? 0 : 1;
        final bShared = b.isSharedMotorcycleMode ? 0 : 1;
        if (aShared != bShared) return aShared.compareTo(bShared);
      }
      final pendCmp = a.pendingQueueCount.compareTo(b.pendingQueueCount);
      if (pendCmp != 0) return pendCmp;
      return a.id.compareTo(b.id);
    });
    widget.onSlotSelected(candidates.first);
  }

  Widget _buildLegend(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      children: [
        const _LegendItem(
          color: Color(0xFF16A34A),
          label: 'Available',
          icon: Icons.check_circle_outline,
        ),
        const _LegendItem(
          color: Color(0xFF06B6D4),
          label: 'Shared Moto',
          icon: Icons.two_wheeler_outlined,
        ),
        const _LegendItem(
          color: Color(0xFFD97706),
          label: 'In Queue',
          icon: Icons.hourglass_top_rounded,
        ),
        const _LegendItem(
          color: Color(0xFFDC2626),
          label: 'Occupied',
          icon: Icons.block_rounded,
        ),
        _LegendItem(
          color: Theme.of(context).colorScheme.primary,
          label: 'Selected',
          icon: Icons.check_circle,
        ),
        _LegendItem(
          color: Colors.grey.shade500,
          label: 'Unsupported',
          icon: Icons.remove_circle_outline,
        ),
      ],
    );
  }

  double _normalizeRot(double value, double fallback) {
    if (value == 0 || value == 45 || value == 90) return value;
    return fallback;
  }

  Widget _entranceGateBanner({bool vertical = false}) {
    final badge = Container(
      padding: EdgeInsets.symmetric(
        horizontal: vertical ? 8 : 16,
        vertical: vertical ? 10 : 6,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFFBBF24),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            widget.layoutConfig.entrance == 'bottom'
                ? Icons.arrow_upward_rounded
                : Icons.arrow_downward_rounded,
            size: 15,
            color: Colors.black,
          ),
          const SizedBox(width: 6),
          const Text(
            'DRIVEWAY ENTRY & AISLE',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.0,
              color: Colors.black,
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            widget.layoutConfig.entrance == 'bottom'
                ? Icons.arrow_upward_rounded
                : Icons.arrow_downward_rounded,
            size: 15,
            color: Colors.black,
          ),
        ],
      ),
    );
    if (vertical) {
      return RotatedBox(quarterTurns: 3, child: badge);
    }
    return Center(child: badge);
  }

  Widget _buildFloorPlanLayout(BuildContext context) {
    final cfg = widget.layoutConfig;
    final defaultRot = cfg.defaultRotation;

    Widget buildBody() {
      if (cfg.layout == 'single_row') {
        return Column(
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: widget.slots.map((slot) {
                final rot = _normalizeRot(slot.layoutRotation, defaultRot);
                return SizedBox(
                  width: rot == 90 ? 170 : 138,
                  child: _ParkingStallCard(
                    slot: slot,
                    isSelected: widget.selectedSlot?.id == slot.id,
                    onTap: () => widget.onSlotSelected(slot),
                    alignment: StallAlignment.left,
                    rotation: rot,
                  ),
                );
              }).toList(growable: false),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFFFDE047).withValues(alpha: 0.4),
                ),
              ),
              alignment: Alignment.center,
              child: const Text(
                'SINGLE-SIDE DRIVEWAY LANE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                  color: Color(0xFFFDE047),
                ),
              ),
            ),
          ],
        );
      }

      if (cfg.layout == 'grid') {
        final cols = cfg.columns.clamp(2, 4);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: widget.slots.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: cfg.orientation == 'horizontal' ? 1.85 : 1.35,
          ),
          itemBuilder: (ctx, i) {
            final slot = widget.slots[i];
            final rot = _normalizeRot(slot.layoutRotation, defaultRot);
            return _ParkingStallCard(
              slot: slot,
              isSelected: widget.selectedSlot?.id == slot.id,
              onTap: () => widget.onSlotSelected(slot),
              alignment: StallAlignment.left,
              rotation: rot,
            );
          },
        );
      }

      // Default: two_sided aisle
      final leftSlots = <ReservationSlot>[];
      final rightSlots = <ReservationSlot>[];
      for (var i = 0; i < widget.slots.length; i++) {
        if (i % 2 == 0) {
          leftSlots.add(widget.slots[i]);
        } else {
          rightSlots.add(widget.slots[i]);
        }
      }
      final rowCount =
          leftSlots.length > rightSlots.length ? leftSlots.length : rightSlots.length;

      return Column(
        children: [
          for (var r = 0; r < rowCount; r++) ...[
            Row(
              children: [
                Expanded(
                  child: r < leftSlots.length
                      ? _ParkingStallCard(
                          slot: leftSlots[r],
                          isSelected: widget.selectedSlot?.id == leftSlots[r].id,
                          onTap: () => widget.onSlotSelected(leftSlots[r]),
                          alignment: StallAlignment.left,
                          rotation: _normalizeRot(leftSlots[r].layoutRotation, defaultRot),
                        )
                      : const SizedBox.shrink(),
                ),
                Container(
                  width: 20,
                  height: 84,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 3,
                        height: 16,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDE047).withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: 3,
                        height: 16,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDE047).withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: r < rightSlots.length
                      ? _ParkingStallCard(
                          slot: rightSlots[r],
                          isSelected: widget.selectedSlot?.id == rightSlots[r].id,
                          onTap: () => widget.onSlotSelected(rightSlots[r]),
                          alignment: StallAlignment.right,
                          rotation: _normalizeRot(rightSlots[r].layoutRotation, defaultRot),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
            if (r < rowCount - 1) const SizedBox(height: 10),
          ],
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF334155), width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${cfg.layoutLabel} · ${cfg.orientationLabel}',
                style: const TextStyle(
                  color: Color(0xFFBAE6FD),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '${widget.slots.length} Bays',
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (cfg.entrance == 'top') ...[
            _entranceGateBanner(),
            const SizedBox(height: 12),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (cfg.entrance == 'left') ...[
                _entranceGateBanner(vertical: true),
                const SizedBox(width: 8),
              ],
              Expanded(child: buildBody()),
              if (cfg.entrance == 'right') ...[
                const SizedBox(width: 8),
                _entranceGateBanner(vertical: true),
              ],
            ],
          ),
          if (cfg.entrance == 'bottom') ...[
            const SizedBox(height: 12),
            _entranceGateBanner(),
          ],
          if (cfg.entrance == 'top') ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.arrow_downward_rounded, size: 14, color: Colors.white70),
                  SizedBox(width: 6),
                  Text(
                    'PARKING EXIT AISLE',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompactGridLayout(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: widget.slots.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: MediaQuery.sizeOf(context).width >= 700 ? 4 : 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.5,
      ),
      itemBuilder: (context, index) {
        final slot = widget.slots[index];
        final isSelected = widget.selectedSlot?.id == slot.id;
        return _CompactSlotCard(
          slot: slot,
          isSelected: isSelected,
          onTap: () => widget.onSlotSelected(slot),
        );
      },
    );
  }
}

enum StallAlignment { left, right }

class _ParkingStallCard extends StatelessWidget {
  const _ParkingStallCard({
    required this.slot,
    required this.isSelected,
    required this.onTap,
    required this.alignment,
    this.rotation = 0,
  });

  final ReservationSlot slot;
  final bool isSelected;
  final VoidCallback onTap;
  final StallAlignment alignment;
  final double rotation;

  @override
  Widget build(BuildContext context) {
    final isAvailable = slot.isAvailable;
    final isOccupied = slot.isOccupied;
    final isPendingHold = !isOccupied && slot.isPendingHold;
    final isSharedMoto = isAvailable && slot.isSharedMotorcycleMode;
    final isHorizontal = rotation == 90;
    final isAngled = rotation == 45;

    Color borderColor;
    Color backgroundColor;
    Color textColor;

    if (isSelected) {
      borderColor = const Color(0xFF38BDF8);
      backgroundColor = const Color(0xFF0284C7).withValues(alpha: 0.35);
      textColor = Colors.white;
    } else if (isOccupied) {
      borderColor = const Color(0xFFEF4444).withValues(alpha: 0.5);
      backgroundColor = const Color(0xFF7F1D1D).withValues(alpha: 0.4);
      textColor = const Color(0xFFFCA5A5);
    } else if (isSharedMoto) {
      borderColor = const Color(0xFF06B6D4);
      backgroundColor = const Color(0xFF164E63).withValues(alpha: 0.45);
      textColor = const Color(0xFF67E8F9);
    } else if (isAvailable && isPendingHold) {
      borderColor = const Color(0xFFF59E0B);
      backgroundColor = const Color(0xFF78350F).withValues(alpha: 0.4);
      textColor = const Color(0xFFFDE68A);
    } else if (isAvailable) {
      borderColor = const Color(0xFF22C55E);
      backgroundColor = const Color(0xFF14532D).withValues(alpha: 0.35);
      textColor = const Color(0xFF86EFAC);
    } else {
      borderColor = const Color(0xFF64748B);
      backgroundColor = const Color(0xFF334155).withValues(alpha: 0.3);
      textColor = const Color(0xFF94A3B8);
    }

    String statusLabel() {
      if (isSelected) {
        if (slot.isSharedMotorcycleMode) {
          return 'SELECTED (${slot.approvedMotorcycleCount}/${slot.motorcycleCapacity} MOTO)';
        }
        return 'SELECTED';
      }
      if (isOccupied) {
        if (slot.approvedMotorcycleCount > 0 && slot.motorcycleCapacity > 1) {
          return slot.remainingMotorcycleSpots > 0
              ? 'IN USE (${slot.approvedMotorcycleCount}/${slot.motorcycleCapacity} MOTO)'
              : 'FULL (${slot.motorcycleCapacity}/${slot.motorcycleCapacity} MOTO)';
        }
        return 'OCCUPIED';
      }
      if (isSharedMoto) {
        return 'SHARED ${slot.approvedMotorcycleCount}/${slot.motorcycleCapacity} (${slot.remainingMotorcycleSpots} LEFT)';
      }
      if (isAvailable) {
        if (isPendingHold) return 'QUEUE (${slot.pendingQueueCount})';
        return 'AVAILABLE';
      }
      return 'UNSUPPORTED';
    }

    Widget inner = Row(
      children: [
        Container(
          width: isHorizontal ? 5 : 3,
          height: double.infinity,
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF38BDF8)
                : const Color(0xFFFBBF24).withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      slot.label,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        color: textColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isSelected)
                    const Icon(Icons.check_circle_rounded, color: Color(0xFF38BDF8), size: 16)
                  else if (isOccupied)
                    const Icon(Icons.directions_car_filled_rounded, color: Color(0xFFF87171), size: 15)
                  else if (isAvailable && isPendingHold)
                    const Icon(Icons.hourglass_top_rounded, color: Color(0xFFFBBF24), size: 15)
                  else if (isAvailable)
                    const Icon(Icons.local_parking_rounded, color: Color(0xFF4ADE80), size: 15)
                  else
                    const Icon(Icons.not_interested_rounded, color: Color(0xFF94A3B8), size: 15),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                statusLabel(),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                  color: textColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (slot.supportedVehicleTypes.isNotEmpty) ...[
                const SizedBox(height: 3),
                Row(
                  children: [
                    if (slot.supportedVehicleTypes.any(
                      (v) => v.toLowerCase().contains('motor'),
                    )) ...[
                      Icon(
                        Icons.two_wheeler_rounded,
                        size: 12,
                        color: textColor.withValues(alpha: 0.9),
                      ),
                      const SizedBox(width: 3),
                    ],
                    if (slot.supportedVehicleTypes.any(
                      (v) => !v.toLowerCase().contains('motor'),
                    )) ...[
                      Icon(
                        Icons.directions_car_rounded,
                        size: 12,
                        color: textColor.withValues(alpha: 0.9),
                      ),
                      const SizedBox(width: 3),
                    ],
                    Expanded(
                      child: Text(
                        slot.motorcycleCapacity > 1 &&
                                slot.supportedVehicleTypes.any(
                                  (v) => v.toLowerCase().contains('motor'),
                                )
                            ? 'Fits ${slot.remainingMotorcycleSpots}/${slot.motorcycleCapacity} moto'
                            : slot.supportedVehicleTypes.join(', '),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: textColor.withValues(alpha: 0.9),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );

    if (isAngled) {
      inner = Transform(
        alignment: Alignment.center,
        transform: Matrix4.skewX(0.18),
        child: inner,
      );
    }

    Widget card = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isAvailable ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        splashColor: isAvailable ? Colors.white24 : Colors.transparent,
        child: Container(
          height: isHorizontal ? 72 : 90,
          clipBehavior: Clip.antiAlias,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: borderColor,
              width: isSelected ? 2.5 : 1.5,
            ),
          ),
          child: inner,
        ),
      ),
    );

    if (isAngled) {
      card = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.skewX(-0.18),
          child: card,
        ),
      );
    }

    return card;
  }
}

class _CompactSlotCard extends StatelessWidget {
  const _CompactSlotCard({
    required this.slot,
    required this.isSelected,
    required this.onTap,
  });

  final ReservationSlot slot;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isAvailable = slot.isAvailable;

    return InkWell(
      onTap: isAvailable ? onTap : null,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? colors.primaryContainer
              : isAvailable
                  ? colors.surfaceContainerHighest.withValues(alpha: 0.5)
                  : colors.errorContainer.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? colors.primary
                : isAvailable
                    ? colors.outlineVariant
                    : colors.error.withValues(alpha: 0.5),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (slot.supportedVehicleTypes.any(
                      (v) => v.toLowerCase().contains('motor'),
                    ))
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          Icons.two_wheeler_rounded,
                          color: isSelected
                              ? colors.primary
                              : isAvailable
                                  ? const Color(0xFF16A34A)
                                  : colors.error,
                          size: 18,
                        ),
                      ),
                    if (slot.supportedVehicleTypes.any(
                          (v) => !v.toLowerCase().contains('motor'),
                        ) ||
                        slot.supportedVehicleTypes.isEmpty)
                      Icon(
                        Icons.directions_car_rounded,
                        color: isSelected
                            ? colors.primary
                            : isAvailable
                                ? const Color(0xFF16A34A)
                                : colors.error,
                        size: 18,
                      ),
                  ],
                ),
                if (isSelected)
                  Icon(Icons.check_circle, color: colors.primary, size: 18),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              slot.label,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              isSelected
                  ? 'Selected'
                  : slot.isOccupied
                      ? (slot.approvedMotorcycleCount > 0 && slot.motorcycleCapacity > 1
                          ? 'In Use (${slot.approvedMotorcycleCount}/${slot.motorcycleCapacity} Moto)'
                          : 'Occupied')
                      : isAvailable
                          ? (slot.isSharedMotorcycleMode
                              ? 'Shared ${slot.approvedMotorcycleCount}/${slot.motorcycleCapacity} (${slot.remainingMotorcycleSpots} left)'
                              : 'Available')
                          : 'Unsupported',
              style: TextStyle(
                fontSize: 12,
                color: isSelected
                    ? colors.primary
                    : isAvailable
                        ? Colors.green.shade800
                        : colors.error,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    required this.icon,
  });

  final Color color;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
