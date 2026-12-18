import 'package:flutter/material.dart';

import '../models/parking_layout_config.dart';

class EditableSlotItem {
  EditableSlotItem({
    required this.label,
    required this.types,
    required this.rotation,
  });

  String label;
  List<String> types;
  double rotation;
}

class OwnerSlotLayoutEditor extends StatelessWidget {
  const OwnerSlotLayoutEditor({
    super.key,
    required this.vehicleTypes,
    required this.slots,
    required this.layoutConfig,
    required this.onChanged,
  });

  final List<String> vehicleTypes;
  final List<EditableSlotItem> slots;
  final ParkingLayoutConfig layoutConfig;
  final void Function(List<EditableSlotItem> nextSlots, ParkingLayoutConfig nextConfig) onChanged;

  int _countForType(String type) {
    return slots.where((s) => s.types.length == 1 && s.types.first == type).length;
  }

  int get _mixedCount => slots.where((s) => s.types.length > 1).length;

  void _relabelDefaults(List<EditableSlotItem> list) {
    final defaultRegex = RegExp(r'^Slot \d+$', caseSensitive: false);
    for (var i = 0; i < list.length; i++) {
      if (defaultRegex.hasMatch(list[i].label.trim())) {
        list[i].label = 'Slot ${i + 1}';
      }
    }
  }

  void _addSlotOfType(String type) {
    if (slots.length >= 100) return;
    final next = _cloneSlots()
      ..add(
        EditableSlotItem(
          label: 'Slot ${slots.length + 1}',
          types: [type],
          rotation: layoutConfig.defaultRotation,
        ),
      );
    onChanged(next, layoutConfig);
  }

  void _removeSlotOfType(String type) {
    if (slots.length <= 1) return;
    final next = _cloneSlots();
    for (var i = next.length - 1; i >= 0; i--) {
      if (next[i].types.length == 1 && next[i].types.first == type) {
        next.removeAt(i);
        _relabelDefaults(next);
        onChanged(next, layoutConfig);
        return;
      }
    }
  }

  void _addMixedSlot() {
    if (slots.length >= 100 || vehicleTypes.isEmpty) return;
    final next = _cloneSlots()
      ..add(
        EditableSlotItem(
          label: 'Slot ${slots.length + 1}',
          types: List<String>.from(vehicleTypes),
          rotation: layoutConfig.defaultRotation,
        ),
      );
    onChanged(next, layoutConfig);
  }

  void _makeAllAnyType() {
    if (vehicleTypes.isEmpty) return;
    final next = _cloneSlots();
    for (final s in next) {
      s.types = List<String>.from(vehicleTypes);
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

  List<EditableSlotItem> _cloneSlots() {
    return slots
        .map(
          (s) => EditableSlotItem(
            label: s.label,
            types: List<String>.from(s.types),
            rotation: s.rotation,
          ),
        )
        .toList();
  }

  Future<void> _openSlotEditor(BuildContext context, int index) async {
    final current = slots[index];
    final labelCtrl = TextEditingController(text: current.label);
    var selectedTypes = List<String>.from(current.types);
    var rotation = current.rotation;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final theme = Theme.of(ctx);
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
                          });
                        },
                      );
                    }).toList(growable: false),
                  ),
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

  Widget _buildBayTile(BuildContext context, int index, {bool fillGrid = false}) {
    final slot = slots[index];
    final accent = _bayColor(slot);
    final isHorizontal = slot.rotation == 90;
    final isAngled = slot.rotation == 45;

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
        if (slot.rotation != layoutConfig.defaultRotation) ...[
          const SizedBox(height: 2),
          Text(
            '${slot.rotation.toInt()}°',
            style: const TextStyle(
              color: Color(0xFFFBBF24),
              fontSize: 9,
              fontWeight: FontWeight.w800,
            ),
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
        width: fillGrid ? null : (isHorizontal ? 132 : 92),
        height: isHorizontal ? 62 : 80,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Step 1: Simple live per-vehicle-type slot counters
        Row(
          children: [
            Expanded(
              child: Text(
                'Slots by Vehicle Type',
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
        ...vehicleTypes.map((type) {
          final count = _countForType(type);
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    type,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                ),
                IconButton.outlined(
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  onPressed: count > 0 && slots.length > 1 ? () => _removeSlotOfType(type) : null,
                  icon: const Icon(Icons.remove),
                ),
                SizedBox(
                  width: 34,
                  child: Text(
                    '$count',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                ),
                IconButton.filled(
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  onPressed: slots.length < 100 ? () => _addSlotOfType(type) : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          );
        }),
        if (vehicleTypes.length > 1) ...[
          Row(
            children: [
              if (_mixedCount > 0)
                Expanded(
                  child: Text(
                    '+ $_mixedCount multi-type bay(s)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                )
              else
                const Spacer(),
              TextButton.icon(
                onPressed: _addMixedSlot,
                icon: const Icon(Icons.add_circle_outline, size: 15),
                label: const Text('Add Multi-Type Bay', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),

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
                onChanged(slots, layoutConfig.copyWith(layout: sel.first));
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
                    onSelected: (_) => onChanged(slots, layoutConfig.copyWith(columns: c)),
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
                    onChanged(slots, layoutConfig.copyWith(entrance: sel.first));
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
              Row(
                children: [
                  const Icon(Icons.touch_app_outlined, size: 15, color: Color(0xFF38BDF8)),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'Tap any bay to edit label, type, angle, or order',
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
                              childAspectRatio: layoutConfig.orientation == 'horizontal' ? 1.8 : 1.15,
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
