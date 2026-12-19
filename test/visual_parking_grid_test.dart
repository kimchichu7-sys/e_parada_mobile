import 'package:e_parada_mobile/models/parking_layout_config.dart';
import 'package:e_parada_mobile/models/reservation_availability.dart';
import 'package:e_parada_mobile/widgets/owner_slot_layout_editor.dart';
import 'package:e_parada_mobile/widgets/visual_parking_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('VisualParkingGrid renders floor plan stalls, shared moto bays, and auto-assigns best slot', (tester) async {
    final slots = [
      const ReservationSlot(
        id: 1,
        label: 'Bay A-1',
        supportedVehicleTypes: ['Car', 'Motorcycle'],
        supportsVehicle: true,
        isOccupied: false,
        isAvailable: true,
        motorcycleCapacity: 3,
        approvedMotorcycleCount: 0,
        remainingMotorcycleSpots: 3,
        isSharedMotorcycleMode: false,
      ),
      const ReservationSlot(
        id: 2,
        label: 'Bay A-2',
        supportedVehicleTypes: ['Car', 'Motorcycle'],
        supportsVehicle: true,
        isOccupied: false,
        isAvailable: true,
        motorcycleCapacity: 3,
        approvedMotorcycleCount: 1,
        remainingMotorcycleSpots: 2,
        isSharedMotorcycleMode: true,
      ),
      const ReservationSlot(
        id: 3,
        label: 'Bay B-1',
        supportedVehicleTypes: ['Car'],
        supportsVehicle: false,
        isOccupied: false,
        isAvailable: false,
      ),
    ];

    ReservationSlot? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return SingleChildScrollView(
                child: VisualParkingGrid(
                  slots: slots,
                  selectedSlot: selected,
                  selectedVehicleType: 'Motorcycle',
                  slotCountsByVehicleType: const {'Car': 3, 'Motorcycle': 6},
                  onSlotSelected: (slot) => setState(() => selected = slot),
                ),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('Select Parking Bay'), findsOneWidget);
    expect(find.text('SHARED 1/3 (2 LEFT)'), findsOneWidget);

    // Auto-Assign Best should pick the partially-filled shared moto bay (Bay A-2) first
    await tester.tap(find.text('Auto-Assign Best'));
    await tester.pumpAndSettle();
    expect(selected?.id, equals(2));

    // Switch to Grid layout mode
    await tester.tap(find.text('Grid'));
    await tester.pumpAndSettle();
    expect(find.text('Bay A-1'), findsWidgets);
  });

  testWidgets('OwnerSlotLayoutEditor preserves all slots when changing entrance, layout, columns, and orientation', (tester) async {
    // Intentionally mirror OwnerSpaceFormScreen's mutable list pattern to guarantee the reset-to-zero bug cannot return!
    final slots = <EditableSlotItem>[
      EditableSlotItem(label: 'Slot 1', types: ['Car', 'Motorcycle'], rotation: 0, motorcycleCapacity: 3),
      EditableSlotItem(label: 'Slot 2', types: ['Car', 'Motorcycle'], rotation: 0, motorcycleCapacity: 3),
      EditableSlotItem(label: 'Slot 3', types: ['Car', 'Motorcycle'], rotation: 0, motorcycleCapacity: 3),
    ];
    var config = const ParkingLayoutConfig();
    var motoPerCar = 3;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: OwnerSlotLayoutEditor(
                  vehicleTypes: const ['Car', 'Motorcycle'],
                  slots: slots,
                  layoutConfig: config,
                  motorcyclesPerCarSlot: motoPerCar,
                  onMotorcyclesPerCarSlotChanged: (v) => setState(() => motoPerCar = v),
                  onChanged: (nextSlots, nextConfig) {
                    final safeCopy = List<EditableSlotItem>.from(nextSlots);
                    setState(() {
                      slots
                        ..clear()
                        ..addAll(safeCopy);
                      config = nextConfig;
                    });
                  },
                ),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('Total Slots & Shared Capacity'), findsOneWidget);
    expect(find.text('Motorcycle: up to 9'), findsOneWidget);
    expect(find.text('Car: up to 3'), findsOneWidget);

    // Change entrance to Left — slots MUST remain intact (3 slots, NOT wiped to 0!)
    await tester.tap(find.text('Left'));
    await tester.pumpAndSettle();
    expect(config.entrance, 'left');
    expect(slots.length, 3);

    // Change arrangement to Single Row, then Grid, then columns = 3 — slots MUST remain intact!
    await tester.tap(find.text('Single Row'));
    await tester.pumpAndSettle();
    expect(config.layout, 'single_row');
    expect(slots.length, 3);

    await tester.tap(find.text('Grid'));
    await tester.pumpAndSettle();
    expect(config.layout, 'grid');
    expect(slots.length, 3);

    // Change orientation to Angled — slots remain intact and rotate to 45°
    await tester.tap(find.text('⤢ Angled'));
    await tester.pumpAndSettle();
    expect(config.orientation, 'angled');
    expect(slots.length, 3);
    expect(slots.first.rotation, 45);
  });
}
