import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../models/checkpoint_transaction.dart';
import '../models/owner_parking_space.dart';
import '../models/owner_reservation.dart';
import '../models/parking_layout_config.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'notification_service.dart';

class OwnerCheckpointData {
  const OwnerCheckpointData({
    required this.parkingSpaces,
    required this.transactions,
  });

  final List<OwnerParkingSpace> parkingSpaces;
  final List<CheckpointTransaction> transactions;
}

class CheckpointResult {
  const CheckpointResult({
    required this.message,
    required this.eventType,
    required this.reservation,
    required this.transactions,
  });

  final String message;
  final String eventType;
  final OwnerReservation reservation;
  final List<CheckpointTransaction> transactions;
}

class OwnerReservationActionResult {
  const OwnerReservationActionResult({
    required this.message,
    this.reservation,
  });

  final String message;
  final OwnerReservation? reservation;
}

class OwnerOperationsService {
  static const vehicleTypes = [
    'Motorcycle',
    'Car',
    'SUV/MPV',
    'Pickup/Van',
  ];

  static Future<List<OwnerParkingSpace>> fetchSpaces() async {
    final response = await ApiClient.get(
      'owner/parking-spaces',
      headers: await _headers(),
    );
    ApiClient.requireStatus(response, const {200});
    final body = ApiClient.decodeObject(response);
    return _list(
      body['parking_spaces'],
    ).map(OwnerParkingSpace.fromJson).toList(growable: false);
  }

  static Future<OwnerParkingSpace> fetchSpace(int parkingSpaceId) async {
    final response = await ApiClient.get(
      'owner/parking-spaces/$parkingSpaceId',
      headers: await _headers(),
    );
    ApiClient.requireStatus(response, const {200});
    final data = ApiClient.decodeObject(response)['parking_space'];
    if (data is! Map) {
      throw const ApiException('The parking-space details are incomplete.');
    }
    return OwnerParkingSpace.fromJson(Map<String, dynamic>.from(data));
  }

  static Future<String> saveSpace({
    int? parkingSpaceId,
    required String name,
    required String address,
    String? barangayName,
    required double latitude,
    required double longitude,
    required List<String> vehicleTypes,
    required double dimensionsSquareMeters,
    required String description,
    required bool isOpen24Hours,
    String? openingTime,
    String? closingTime,
    required int overstayGraceMinutes,
    required int abandonedAfterHours,
    required List<List<String>> slotVehicleTypes,
    int motorcyclesPerCarSlot = 3,
    ParkingLayoutConfig? layoutConfig,
    List<double>? slotRotations,
    List<String>? slotLabels,
    List<int>? slotMotorcycleCapacities,
    required List<UploadFileData> images,
    UploadFileData? barangayClearance,
    UploadFileData? taxDeclaration,
    bool isAvailable = true,
    String? unavailabilityReason,
  }) async {
    final fields = <String, String>{
      'space_name': name,
      'address': address,
      if (barangayName != null && barangayName.trim().isNotEmpty)
        'barangay_name': barangayName.trim(),
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'dimensions_sqm': dimensionsSquareMeters.toString(),
      'description': description,
      'is_open_24_hours': isOpen24Hours ? '1' : '0',
      if (!isOpen24Hours) 'opening_time': openingTime ?? '',
      if (!isOpen24Hours) 'closing_time': closingTime ?? '',
      'overstay_grace_minutes': overstayGraceMinutes.toString(),
      'abandoned_after_hours': abandonedAfterHours.toString(),
      'total_slots': slotVehicleTypes.length.toString(),
      'motorcycles_per_car_slot': motorcyclesPerCarSlot.clamp(1, 4).toString(),
      if (layoutConfig != null) 'layout_config': jsonEncode(layoutConfig.toJson()),
      'is_available': isAvailable ? '1' : '0',
      if (!isAvailable && unavailabilityReason != null && unavailabilityReason.trim().isNotEmpty)
        'unavailability_reason': unavailabilityReason.trim(),
    };

    for (var index = 0; index < vehicleTypes.length; index++) {
      fields['vehicle_types[$index]'] = vehicleTypes[index];
    }
    for (var slot = 0; slot < slotVehicleTypes.length; slot++) {
      for (var type = 0; type < slotVehicleTypes[slot].length; type++) {
        fields['slot_vehicle_types[$slot][$type]'] =
            slotVehicleTypes[slot][type];
      }
      if (slotRotations != null && slot < slotRotations.length) {
        fields['slot_rotations[$slot]'] = slotRotations[slot].toInt().toString();
      }
      if (slotLabels != null && slot < slotLabels.length && slotLabels[slot].trim().isNotEmpty) {
        fields['slot_labels[$slot]'] = slotLabels[slot].trim();
      }
      if (slotMotorcycleCapacities != null && slot < slotMotorcycleCapacities.length) {
        fields['slot_motorcycle_capacities[$slot]'] =
            slotMotorcycleCapacities[slot].clamp(1, 6).toString();
      }
    }

    final fileParts = <UploadFilePart>[
      ...images.map((image) => UploadFilePart(field: 'images[]', file: image)),
      if (barangayClearance != null)
        UploadFilePart(field: 'barangay_clearance', file: barangayClearance),
      if (taxDeclaration != null)
        UploadFilePart(field: 'tax_declaration', file: taxDeclaration),
    ];

    final response = await ApiClient.postMultipart(
      parkingSpaceId == null
          ? 'owner/parking-spaces'
          : 'owner/parking-spaces/$parkingSpaceId',
      headers: await _headers(),
      fields: fields,
      fileParts: fileParts,
    );
    ApiClient.requireStatus(
      response,
      parkingSpaceId == null ? const {201} : const {200},
    );
    return ApiClient.decodeObject(response)['message']?.toString() ??
        'Parking space saved.';
  }

  static Future<String> deleteSpace(int parkingSpaceId) async {
    final response = await ApiClient.delete(
      'owner/parking-spaces/$parkingSpaceId',
      headers: await _headers(),
    );
    ApiClient.requireStatus(response, const {200});
    return ApiClient.decodeObject(response)['message']?.toString() ??
        'Parking space deleted.';
  }

  static Future<List<OwnerReservation>> fetchReservations({
    String? status,
  }) async {
    final suffix = status == null || status.isEmpty ? '' : '?status=$status';
    final response = await ApiClient.get(
      'owner/reservations$suffix',
      headers: await _headers(),
    );
    ApiClient.requireStatus(response, const {200});
    final body = ApiClient.decodeObject(response);
    return _list(
      body['reservations'],
    ).map(OwnerReservation.fromJson).toList(growable: false);
  }

  static Future<String> approveReservation(int reservationId, {String? notes}) async {
    return (await approveReservationWithResult(reservationId, notes: notes)).message;
  }

  static Future<OwnerReservationActionResult> approveReservationWithResult(
    int reservationId, {
    String? notes,
  }) {
    return _reservationActionWithResult(
      '$reservationId/approve',
      body: {'owner_response_notes': notes ?? ''},
    );
  }

  static Future<String> rejectReservation(
    int reservationId, {
    required String notes,
  }) async {
    return (await rejectReservationWithResult(reservationId, notes: notes)).message;
  }

  static Future<OwnerReservationActionResult> rejectReservationWithResult(
    int reservationId, {
    required String notes,
  }) {
    return _reservationActionWithResult(
      '$reservationId/reject',
      body: {'owner_response_notes': notes},
    );
  }

  static Future<String> cancelReservation(int reservationId, {String? reason}) async {
    return (await cancelReservationWithResult(reservationId, reason: reason)).message;
  }

  static Future<OwnerReservationActionResult> cancelReservationWithResult(
    int reservationId, {
    String? reason,
  }) {
    return _reservationActionWithResult(
      '$reservationId/cancel',
      body: {'cancellation_reason': reason ?? ''},
    );
  }

  static Future<String> markPaid(
    int reservationId, {
    required String paymentMethod,
  }) async {
    return (await markPaidWithResult(
      reservationId,
      paymentMethod: paymentMethod,
    ))
        .message;
  }

  static Future<OwnerReservationActionResult> markPaidWithResult(
    int reservationId, {
    required String paymentMethod,
  }) {
    return _reservationActionWithResult(
      '$reservationId/mark-paid',
      body: {'payment_method': paymentMethod},
    );
  }

  static Future<String> approveExtension(int reservationId, {String? notes}) async {
    return (await approveExtensionWithResult(reservationId, notes: notes)).message;
  }

  static Future<OwnerReservationActionResult> approveExtensionWithResult(
    int reservationId, {
    String? notes,
  }) {
    return _reservationActionWithResult(
      '$reservationId/extension/approve',
      body: {'extension_owner_notes': notes ?? ''},
    );
  }

  static Future<String> rejectExtension(
    int reservationId, {
    required String notes,
  }) async {
    return (await rejectExtensionWithResult(reservationId, notes: notes)).message;
  }

  static Future<OwnerReservationActionResult> rejectExtensionWithResult(
    int reservationId, {
    required String notes,
  }) {
    return _reservationActionWithResult(
      '$reservationId/extension/reject',
      body: {'extension_owner_notes': notes},
    );
  }

  static Future<Uint8List> fetchPaymentProof(int reservationId) async {
    final response = await ApiClient.get(
      'owner/reservations/$reservationId/payment-proof',
      headers: await _headers(),
    );
    ApiClient.requireStatus(response, const {200});
    return response.bodyBytes;
  }

  static Future<OwnerCheckpointData> fetchCheckpointData() async {
    final response = await ApiClient.get(
      'owner/checkpoints',
      headers: await _headers(),
    );
    ApiClient.requireStatus(response, const {200});
    final body = ApiClient.decodeObject(response);

    return OwnerCheckpointData(
      parkingSpaces: _list(
        body['parking_spaces'],
      ).map(OwnerParkingSpace.fromJson).toList(growable: false),
      transactions: _list(
        body['transaction_logs'],
      ).map(CheckpointTransaction.fromJson).toList(growable: false),
    );
  }

  static Future<CheckpointResult> validateCheckpoint({
    required int parkingSpaceId,
    required String credential,
  }) async {
    final response = await ApiClient.postJson(
      'owner/checkpoints/validate',
      headers: await _headers(),
      body: {'parking_space_id': parkingSpaceId, 'credential': credential},
    );
    ApiClient.requireStatus(response, const {200});
    final body = ApiClient.decodeObject(response);
    final reservationData = body['reservation'];

    if (reservationData is! Map) {
      throw const ApiException('The checkpoint result is incomplete.');
    }

    unawaited(NotificationService.refreshUnreadCount());
    return CheckpointResult(
      message: body['message']?.toString() ?? 'Checkpoint validated.',
      eventType: body['event_type']?.toString() ?? 'validated',
      reservation: OwnerReservation.fromJson(
        Map<String, dynamic>.from(reservationData),
      ),
      transactions: _list(
        body['transaction_logs'],
      ).map(CheckpointTransaction.fromJson).toList(growable: false),
    );
  }

  static Future<String> reportUnavailable(
    int parkingSpaceId, {
    required String reason,
  }) async {
    final response = await ApiClient.postJson(
      'owner/parking-spaces/$parkingSpaceId/report-unavailable',
      headers: await _headers(),
      body: {'reason': reason},
    );
    ApiClient.requireStatus(response, const {200});
    return ApiClient.decodeObject(response)['message']?.toString() ??
        'Parking space reported as unavailable.';
  }

  static Future<String> restoreAvailable(int parkingSpaceId) async {
    final response = await ApiClient.postJson(
      'owner/parking-spaces/$parkingSpaceId/restore-available',
      headers: await _headers(),
      body: const {},
    );
    ApiClient.requireStatus(response, const {200});
    return ApiClient.decodeObject(response)['message']?.toString() ??
        'Parking space marked as available.';
  }

  static Future<OwnerReservationActionResult> _reservationActionWithResult(
    String action, {
    required Map<String, dynamic> body,
  }) async {
    final response = await ApiClient.patchJson(
      'owner/reservations/$action',
      headers: await _headers(),
      body: body,
    );
    ApiClient.requireStatus(response, const {200});
    unawaited(NotificationService.refreshUnreadCount());
    final decoded = ApiClient.decodeObject(response);
    final rawReservation = decoded['reservation'];
    final updated = rawReservation is Map
        ? OwnerReservation.fromJson(Map<String, dynamic>.from(rawReservation))
        : null;
    return OwnerReservationActionResult(
      message: decoded['message']?.toString() ?? 'Reservation updated.',
      reservation: updated,
    );
  }

  static Future<Map<String, String>> _headers() async {
    final token = await AuthService.requireToken();
    return AuthService.bearerHeaders(token);
  }

  static List<Map<String, dynamic>> _list(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }
}
