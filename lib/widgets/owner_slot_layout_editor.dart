import 'package:flutter/material.dart';

import '../models/parking_layout_config.dart';

class EditableSlotItem {
  EditableSlotItem({
    required this.label,
    required this.types,
    required this.rotation,
    this.motorcycleCapacity = 3,
  });

  String label;
  List<String> types;
  double rotation;
  int motorcycleCapacity;
}

class OwnerSlotLayoutEditor extends StatelessWidget {
  const OwnerSlotLayoutEditor({
    super.key,
    required this.vehicleTypes,
    required this.slots,
    required this.layoutConfig,
    required this.onChanged,
    this.motorcyclesPerCarSlot = 3,
    this.onMotorcyclesPerCarSlotChanged,
  });

  final List<String> vehicleTypes;
  final List<EditableSlotItem> slots;
  final ParkingLayoutConfig layoutConfig;
  final int motorcyclesPerCarSlot;
  final ValueChanged<int>? onMotorcyclesPerCarSlotChanged;
  final void Function(List<EditableSlotItem> nextSlots, ParkingLayoutConfig nextConfig) onChanged;

  static bool _isMoto(String type) => type.toLowerCase().contains('motorcycle');

  static bool _hasFourWheel(List<String> types) =>
      types.any((t) => !_isMoto(t));

  static bool _supportsMoto(List<String> types) =>
      types.any(_isMoto);

  bool get _lotSupportsBoth =>
      _hasFourWheel(vehicleTypes) && _supportsMoto(vehicleTypes);

  void _relabelDefaults(List<EditableSlotItem> list) {
    final defaultRegex = RegExp(r'^Slot \d+$', caseSensitive: false);
    for (var i = 0; i < list.length; i++) {
      if (defaultRegex.hasMatch(list[i].label.trim())) {
        list[i].label = 'Slot ${i + 1}';
      }
    }
  }

  List<EditableSlotItem> _cloneSlots() {
    return slots
        .map(
          (s) => EditableSlotItem(
            label: s.label,
            types: List<String>.from(s.types),
            rotation: s.rotation,
            motorcycleCapacity: s.motorcycleCapacity,
          ),
        )
        .toList();
  }

  void _setTotalSlots(int targetCount) {
    final clamped = targetCount.clamp(1, 100);
    final next = _cloneSlots();
    if (clamped > next.length) {
      final defaultTypes = vehicleTypes.isNotEmpty ? List<String>.from(vehicleTypes) : ['Car'];
      final cap = _hasFourWheel(defaultTypes) ? motorcyclesPerCarSlot.clamp(1, 4) : 1;
      for (var i = next.length; i < clamped; i++) {
        next.add(
          EditableSlotItem(
            label: 'Slot ${i + 1}',
            types: List<String>.from(defaultTypes),
            rotation: layoutConfig.defaultRotation,
            motorcycleCapacity: cap,
          ),
        );
      }
    } else if (clamped < next.length) {
      next.removeRange(clamped, next.length);
      _relabelDefaults(next);
    }
    onChanged(next, layoutConfig);
  }

  void _setMotorcyclesPerCarSlot(int value) {
    final clamped = value.clamp(1, 4);
    onMotorcyclesPerCarSlotChanged?.call(clamped);
    final next = _cloneSlots();
    for (final s in next) {
      if (_hasFourWheel(s.types)) {
        s.motorcycleCapacity = clamped;
      }
    }
    onChanged(next, layoutConfig);
  }

  void _addDedicatedMotoBay() {
    if (slots.length >= 100 || !_supportsMoto(vehicleTypes)) return;
    final motoType = vehicleTypes.firstWhere(_isMoto);
    final next = _cloneSlots()
      ..add(
        EditableSlotItem(
          label: 'Slot ${slots.length + 1}',
          types: [motoType],
          rotation: layoutConfig.defaultRotation,
          motorcycleCapacity: 1,
        ),
      );
    onChanged(next, layoutConfig);
  }

  void _makeAllAnyType() {
    if (vehicleTypes.isEmpty) return;
    final cap = _hasFourWheel(vehicleTypes) ? motorcyclesPerCarSlot.clamp(1, 4) : 1;
    final next = _cloneSlots();
    for (final s in next) {
      s.types = List<String>.from(vehicleTypes);
      s.motorcycleCapacity = cap;
    }
    onChanged(next, layoutConfig);
  }

  void _setOrientation(String orientation) {
    final nextConfig = layoutConfig.copyWith(orientation: orientation);
    final rot = nextConfig.defaultRotation;
    final next = _cloneSlots();
    for (final s in next) {
      s.rotation = rot;
    }
    onChanged(next, nextConfig);
  }

  Map<String, int> _effectiveCapacityByType() {
    final totals = <String, int>{};
    for (final t in vehicleTypes) {
      totals[t] = 0;
    }
    for (final s in slots) {
      for (final t in s.types) {
        totals[t] = (totals[t] ?? 0) + (_isMoto(t) ? s.motorcycleCapacity.clamp(1, 6) : 1);
      }
    }
    return totals;
  }

  Future<void> _openSlotEditor(BuildContext context, int index) async {
    final current = slots[index];
    final labelCtrl = TextEditingController(text: current.label);
    var selectedTypes = List<String>.from(current.types);
    var rotation = current.rotation;
    var motoCap = current.motorcycleCapacity.clamp(1, 6);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final theme = Theme.of(ctx);
            final supportsMoto = _supportsMoto(selectedTypes);
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                MediaQuery.viewInsetsOf(ctx).bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Edit Bay #${index + 1}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const Spacer(),
                      if (slots.length > 1)
                        TextButton.icon(
                          onPressed: () {
                            final next = _cloneSlots()..removeAt(index);
                            _relabelDefaults(next);
                            onChanged(next, layoutConfig);
                            Navigator.pop(ctx);
                          },
                          icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                          label: const Text('Remove', style: TextStyle(color: Colors.red)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: labelCtrl,
                    maxLength: 40,
                    decoration: const InputDecoration(
                      labelText: 'Bay Label',
                      hintText: 'e.g. Slot 1, A1, Moto 1',
                      counterText: '',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Allowed Vehicle Type(s)',
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: vehicleTypes.map((type) {
                      final active = selectedTypes.contains(type);
                      return FilterChip(
                        label: Text(type),
                        selected: active,
                        onSelected: (checked) {
                          setSheetState(() {
                            if (checked) {
                              if (!selectedTypes.contains(type)) selectedTypes.add(type);
                            } else if (selectedTypes.length > 1) {
                              selectedTypes.remove(type);
                            }
                            if (!_hasFourWheel(selectedTypes) && motoCap == motorcyclesPerCarSlot) {
                              motoCap = 1;
                            } else if (_hasFourWheel(selectedTypes) && motoCap < motorcyclesPerCarSlot) {
                              motoCap = motorcyclesPerCarSlot;
                            }
                          });
                        },
                      );
                    }).toList(growable: false),
                  ),
                  if (supportsMoto) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Motorcycles in This Bay',
                                style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              Text(
                                _hasFourWheel(selectedTypes)
                                    ? 'Fits 1 4-wheeler OR up to $motoCap motorcycle(s)'
                                    : 'Dedicated bay fitting $motoCap motorcycle(s)',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton.outlined(
                          visualDensity: VisualDensity.compact,
                          iconSize: 16,
                          onPressed: motoCap > 1 ? () => setSheetState(() => motoCap--) : null,
                          icon: const Icon(Icons.remove),
                        ),
                        SizedBox(
                          width: 30,
                          child: Text(
                            '$motoCap',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                          ),
                        ),
                        IconButton.filled(
                          visualDensity: VisualDensity.compact,
                          iconSize: 16,
                          onPressed: motoCap < 6 ? () => setSheetState(() => motoCap++) : null,
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    'Bay Orientation',
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<double>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Vertical 0°')),
                      ButtonSegment(value: 45, label: Text('Angled 45°')),
                      ButtonSegment(value: 90, label: Text('Horiz 90°')),
                    ],
                    selected: {
                      [0.0, 45.0, 90.0].contains(rotation) ? rotation : 0.0,
                    },
                    onSelectionChanged: (sel) {
                      if (sel.isNotEmpty) {
                        setSheetState(() => rotation = sel.first);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: index > 0
                              ? () {
                                  final next = _cloneSlots();
                                  final item = next.removeAt(index);
                                  item.label = labelCtrl.text.trim().isEmpty
                                      ? item.label
                                      : labelCtrl.text.trim();
                                  item.types = selectedTypes;
                                  item.rotation = rotation;
                                  item.motorcycleCapacity = motoCap;
                                  next.insert(index - 1, item);
                                  _relabelDefaults(next);
                                  onChanged(next, layoutConfig);
                                  Navigator.pop(ctx);
                                }
                              : null,
                          icon: const Icon(Icons.arrow_back_rounded, size: 16),
                          label: const Text('Move Earlier'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: index < slots.length - 1
                              ? () {
                                  final next = _cloneSlots();
                                  final item = next.removeAt(index);
                                  item.label = labelCtrl.text.trim().isEmpty
                                      ? item.label
                                      : labelCtrl.text.trim();
                                  item.types = selectedTypes;
                                  item.rotation = rotation;
                                  item.motorcycleCapacity = motoCap;
                                  next.insert(index + 1, item);
                                  _relabelDefaults(next);
                                  onChanged(next, layoutConfig);
                                  Navigator.pop(ctx);
                                }
                              : null,
                          icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                          label: const Text('Move Later'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        final next = _cloneSlots();
                        next[index].label = labelCtrl.text.trim().isEmpty
                            ? 'Slot ${index + 1}'
                            : labelCtrl.text.trim();
                        next[index].types = selectedTypes;
                        next[index].rotation = rotation;
                        next[index].motorcycleCapacity = motoCap;
                        onChanged(next, layoutConfig);
                        Navigator.pop(ctx);
                      },
                      child: const Text('Save Bay'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    labelCtrl.dispose();
  }

  Color _bayColor(EditableSlotItem slot) {
    if (slot.types.length > 1) return const Color(0xFF818CF8);
    final t = slot.types.isNotEmpty ? slot.types.first : '';
    if (t == 'Motorcycle') return const Color(0xFF22D3EE);
    if (t == 'Car') return const Color(0xFF34D399);
    if (t == 'SUV/MPV') return const Color(0xFFA78BFA);
    return const Color(0xFFFBBF24);
  }

  String _baySubtitle(EditableSlotItem slot) {
    if (slot.types.length > 1) {
      return slot.types.length == vehicleTypes.length
          ? 'All Types'
          : '${slot.types.length} Types';
    }
    return slot.types.isNotEmpty ? slot.types.first : 'Any';
  }

  String _motoCapLabel(EditableSlotItem slot) {
    if (!_supportsMoto(slot.types)) return '';
    final cap = slot.motorcycleCapacity.clamp(1, 6);
    if (_hasFourWheel(slot.types)) {
      return '1 4W or $cap Moto';
    }
    return cap > 1 ? 'Fits $cap Moto' : '1 Moto';
  }

  Widget _buildBayTile(BuildContext context, int index, {bool fillGrid = false}) {
    final slot = slots[index];
    final accent = _bayColor(slot);
    final isHorizontal = slot.rotation == 90;
    final isAngled = slot.rotation == 45;
    final motoLabel = _motoCapLabel(slot);

    Widget content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          slot.label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 12,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            _baySubtitle(slot),
            style: TextStyle(
              color: accent,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (motoLabel.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            motoLabel,
            style: const TextStyle(
              color: Color(0xFF67E8F9),
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );

    if (isAngled) {
      content = Transform(
        alignment: Alignment.center,
        transform: Matrix4.skewX(0.22),
        child: content,
      );
    }

    Widget box = InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _openSlotEditor(context, index),
      child: Container(
        width: fillGrid ? null : (isHorizontal ? 140 : 102),
        height: isHorizontal ? 68 : 84,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: accent, width: 1.6),
        ),
        child: content,
      ),
    );

    if (isAngled) {
      box = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.skewX(-0.22),
          child: box,
        ),
      );
    }

    return box;
  }

  Widget _entranceBadge(String text, {bool vertical = false}) {
    final badge = Container(
      padding: EdgeInsets.symmetric(
        horizontal: vertical ? 6 : 12,
        vertical: vertical ? 10 : 5,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFFBBF24),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF0F172A),
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.9,
        ),
      ),
    );

    if (vertical) {
      return RotatedBox(quarterTurns: 3, child: badge);
    }
    return Center(child: badge);
  }

  Widget _aisleBar(String label) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: const Color(0xFFFBBF24).withValues(alpha: 0.35),
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFFFDE047),
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final half = (slots.length / 2).ceil();
    final capacities = _effectiveCapacityByType();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Step 1: Total Physical Slots & Motorcycle Equivalency per 4-Wheel Bay
        Row(
          children: [
            Expanded(
              child: Text(
                'Total Slots & Shared Capacity',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            if (vehicleTypes.length > 1)
              TextButton(
                onPressed: _makeAllAnyType,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('All = Any Type', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
          ],
        ),
        const SizedBox(height: 6),

        // Total Physical Bays Counter
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total Physical Slots (Bays)',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                    Text(
                      'Full-size parking bays in your space',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              IconButton.outlined(
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                onPressed: slots.length > 1 ? () => _setTotalSlots(slots.length - 1) : null,
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 36,
                child: Text(
                  '${slots.length}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
              ),
              IconButton.filled(
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                onPressed: slots.length < 100 ? () => _setTotalSlots(slots.length + 1) : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),

        // Motorcycles per 4-Wheel Bay Counter
        if (_lotSupportsBoth)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF06B6D4).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF06B6D4).withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Motorcycles per Car / SUV / Van Bay',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                      Text(
                        'How many motorcycles share 1 empty 4-wheel bay',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                IconButton.outlined(
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  onPressed: motorcyclesPerCarSlot > 1
                      ? () => _setMotorcyclesPerCarSlot(motorcyclesPerCarSlot - 1)
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                SizedBox(
                  width: 34,
                  child: Text(
                    '$motorcyclesPerCarSlot',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: Color(0xFF0891B2),
                    ),
                  ),
                ),
                IconButton.filled(
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  onPressed: motorcyclesPerCarSlot < 4
                      ? () => _setMotorcyclesPerCarSlot(motorcyclesPerCarSlot + 1)
                      : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ),

        // Live Effective Capacity Banner
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF10B981).withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Effective Capacity',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF047857),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: capacities.entries.map((entry) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      '${entry.key}: up to ${entry.value}',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  );
                }).toList(growable: false),
              ),
              if (_lotSupportsBoth) ...[
                const SizedBox(height: 6),
                Text(
                  '1 empty bay fits either 1 four-wheeler OR up to $motorcyclesPerCarSlot motorcycles simultaneously.',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),

        if (_lotSupportsBoth)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _addDedicatedMotoBay,
              icon: const Icon(Icons.two_wheeler_outlined, size: 16),
              label: const Text('Add Dedicated Moto-Only Bay', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            ),
          ),

        const SizedBox(height: 8),

        // Step 2: Layout, Orientation & Entrance Controls
        Text(
          'Layout & Orientation (Shown to Drivers)',
          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),

        // Arrangement
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: 'single_row', label: Text('Single Row', style: TextStyle(fontSize: 12))),
              ButtonSegment(value: 'two_sided', label: Text('Two-Sided', style: TextStyle(fontSize: 12))),
              ButtonSegment(value: 'grid', label: Text('Grid', style: TextStyle(fontSize: 12))),
            ],
            selected: {layoutConfig.layout},
            onSelectionChanged: (sel) {
              if (sel.isNotEmpty) {
                onChanged(_cloneSlots(), layoutConfig.copyWith(layout: sel.first));
              }
            },
          ),
        ),
        if (layoutConfig.layout == 'grid') ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Columns:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              ...[2, 3, 4].map((c) {
                final active = layoutConfig.columns == c;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('$c'),
                    selected: active,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => onChanged(_cloneSlots(), layoutConfig.copyWith(columns: c)),
                  ),
                );
              }),
            ],
          ),
        ],
        const SizedBox(height: 8),

        // Orientation
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: 'vertical', label: Text('↕ Vertical', style: TextStyle(fontSize: 12))),
              ButtonSegment(value: 'horizontal', label: Text('↔ Horiz', style: TextStyle(fontSize: 12))),
              ButtonSegment(value: 'angled', label: Text('⤢ Angled', style: TextStyle(fontSize: 12))),
            ],
            selected: {layoutConfig.orientation},
            onSelectionChanged: (sel) {
              if (sel.isNotEmpty) _setOrientation(sel.first);
            },
          ),
        ),
        const SizedBox(height: 8),

        // Entrance
        Row(
          children: [
            const Text('Entrance:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            Expanded(
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: 'top', label: Text('Top', style: TextStyle(fontSize: 11))),
                  ButtonSegment(value: 'bottom', label: Text('Bot', style: TextStyle(fontSize: 11))),
                  ButtonSegment(value: 'left', label: Text('Left', style: TextStyle(fontSize: 11))),
                  ButtonSegment(value: 'right', label: Text('Right', style: TextStyle(fontSize: 11))),
                ],
                selected: {layoutConfig.entrance},
                onSelectionChanged: (sel) {
                  if (sel.isNotEmpty) {
                    onChanged(_cloneSlots(), layoutConfig.copyWith(entrance: sel.first));
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Interactive Dark Asphalt Lot Preview
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF334155), width: 1.8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.touch_app_outlined, size: 15, color: Color(0xFF38BDF8)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Tap any bay to edit label, types, moto capacity, angle, or order',
                      style: TextStyle(
                        color: Color(0xFFBAE6FD),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (layoutConfig.entrance == 'top') ...[
                _entranceBadge('↓ ENTRANCE GATE ↓'),
                const SizedBox(height: 10),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (layoutConfig.entrance == 'left') ...[
                    _entranceBadge('ENTRANCE', vertical: true),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: layoutConfig.layout == 'grid'
                        ? GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: slots.length,
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: layoutConfig.columns.clamp(2, 4),
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              childAspectRatio: layoutConfig.orientation == 'horizontal' ? 1.7 : 1.1,
                            ),
                            itemBuilder: (ctx, i) => _buildBayTile(ctx, i, fillGrid: true),
                          )
                        : layoutConfig.layout == 'single_row'
                            ? Column(
                                children: [
                                  Wrap(
                                    alignment: WrapAlignment.center,
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: List.generate(
                                      slots.length,
                                      (i) => _buildBayTile(context, i),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  _aisleBar('DRIVEWAY LANE'),
                                ],
                              )
                            : Column(
                                children: [
                                  Wrap(
                                    alignment: WrapAlignment.center,
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: List.generate(
                                      half,
                                      (i) => _buildBayTile(context, i),
                                    ),
                                  ),
                                  if (slots.length > half) ...[
                                    const SizedBox(height: 10),
                                    _aisleBar('DRIVEWAY AISLE'),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      alignment: WrapAlignment.center,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: List.generate(
                                        slots.length - half,
                                        (offset) => _buildBayTile(context, half + offset),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                  ),
                  if (layoutConfig.entrance == 'right') ...[
                    const SizedBox(width: 8),
                    _entranceBadge('ENTRANCE', vertical: true),
                  ],
                ],
              ),
              if (layoutConfig.entrance == 'bottom') ...[
                const SizedBox(height: 10),
                _entranceBadge('↑ ENTRANCE GATE ↑'),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
