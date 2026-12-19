import 'parking_layout_config.dart';

class ReservationSlot {
  const ReservationSlot({
    required this.id,
    required this.label,
    required this.supportedVehicleTypes,
    required this.supportsVehicle,
    required this.isOccupied,
    required this.isAvailable,
    this.pendingQueueCount = 0,
    this.isPendingHold = false,
    this.layoutRotation = 0,
    this.motorcycleCapacity = 1,
    this.approvedMotorcycleCount = 0,
    this.remainingMotorcycleSpots = 0,
    this.isSharedMotorcycleMode = false,
  });

  final int id;
  final String label;
  final List<String> supportedVehicleTypes;
  final bool supportsVehicle;
  final bool isOccupied;
  final bool isAvailable;
  final int pendingQueueCount;
  final bool isPendingHold;
  final double layoutRotation;
  final int motorcycleCapacity;
  final int approvedMotorcycleCount;
  final int remainingMotorcycleSpots;
  final bool isSharedMotorcycleMode;

  factory ReservationSlot.fromJson(Map<String, dynamic> json) {
    final pendingCount = (json['pending_queue_count'] as num?)?.toInt() ?? 0;
    final rotRaw = json['layout_rotation'];
    final rot = rotRaw is num
        ? rotRaw.toDouble()
        : (double.tryParse(rotRaw?.toString() ?? '') ?? 0);
    final motoCap = (json['motorcycle_capacity'] as num?)?.toInt() ?? 1;
    final motoUsed = (json['approved_motorcycle_count'] as num?)?.toInt() ?? 0;
    final motoLeft = (json['remaining_motorcycle_spots'] as num?)?.toInt() ??
        (motoCap - motoUsed).clamp(0, motoCap);
    return ReservationSlot(
      id: (json['id'] as num?)?.toInt() ?? 0,
      label: json['label']?.toString() ?? 'Slot',
      supportedVehicleTypes: (json['supported_vehicle_types'] as List? ?? [])
          .map((value) => value.toString())
          .toList(growable: false),
      supportsVehicle: json['supports_vehicle'] == true,
      isOccupied: json['is_occupied'] == true,
      isAvailable: json['is_available'] == true,
      pendingQueueCount: pendingCount,
      isPendingHold: json['is_pending_hold'] == true || pendingCount > 0,
      layoutRotation: rot,
      motorcycleCapacity: motoCap,
      approvedMotorcycleCount: motoUsed,
      remainingMotorcycleSpots: motoLeft,
      isSharedMotorcycleMode:
          json['is_shared_motorcycle_mode'] == true || (motoUsed > 0 && motoLeft > 0),
    );
  }
}

class ReservationAvailability {
  const ReservationAvailability({
    required this.operatingHours,
    required this.hourlyRate,
    required this.slots,
    this.motorcyclesPerCarSlot = 3,
    this.layoutConfig = const ParkingLayoutConfig(),
    this.slotCountsByVehicleType = const {},
    this.liveAvailableByVehicleType = const {},
  });

  final String operatingHours;
  final double? hourlyRate;
  final List<ReservationSlot> slots;
  final int motorcyclesPerCarSlot;
  final ParkingLayoutConfig layoutConfig;
  final Map<String, int> slotCountsByVehicleType;
  final Map<String, int> liveAvailableByVehicleType;

  factory ReservationAvailability.fromJson(Map<String, dynamic> json) {
    final parkingSpace = json['parking_space'] is Map
        ? Map<String, dynamic>.from(json['parking_space'] as Map)
        : <String, dynamic>{};
    final slotValues = json['slots'] as List? ?? const [];

    Map<String, int> parseCounts(dynamic raw) {
      final map = <String, int>{};
      if (raw is Map) {
        raw.forEach((k, v) {
          final parsed = v is int ? v : int.tryParse(v?.toString() ?? '');
          if (parsed != null && parsed >= 0) {
            map[k.toString()] = parsed;
          }
        });
      }
      return map;
    }

    return ReservationAvailability(
      operatingHours:
          parkingSpace['operating_hours']?.toString() ?? 'Hours unavailable',
      hourlyRate: _decimal(parkingSpace['hourly_rate']),
      motorcyclesPerCarSlot:
          ((parkingSpace['motorcycles_per_car_slot'] as num?)?.toInt() ?? 3)
              .clamp(1, 4),
      layoutConfig: ParkingLayoutConfig.fromJson(parkingSpace['layout_config']),
      slotCountsByVehicleType:
          parseCounts(parkingSpace['slot_counts_by_vehicle_type']),
      liveAvailableByVehicleType:
          parseCounts(parkingSpace['live_available_by_vehicle_type']),
      slots: slotValues
          .whereType<Map>()
          .map(
            (slot) => ReservationSlot.fromJson(Map<String, dynamic>.from(slot)),
          )
          .toList(growable: false),
    );
  }

  static double? _decimal(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }
}
