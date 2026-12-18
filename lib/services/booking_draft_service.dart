import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class BookingDraft {
  const BookingDraft({
    required this.parkingSpaceId,
    required this.startDate,
    required this.endDate,
    required this.startTime,
    required this.endTime,
    required this.savedAt,
    this.vehicleId,
    this.slotId,
    this.authorizedDriverName,
  });

  final int parkingSpaceId;
  final int? vehicleId;
  final String startDate;
  final String endDate;
  final String startTime;
  final String endTime;
  final int? slotId;
  final String? authorizedDriverName;
  final DateTime savedAt;

  Map<String, dynamic> toJson() => {
        'parking_space_id': parkingSpaceId,
        'vehicle_id': vehicleId,
        'start_date': startDate,
        'end_date': endDate,
        'start_time': startTime,
        'end_time': endTime,
        'slot_id': slotId,
        'authorized_driver_name': authorizedDriverName,
        'saved_at': savedAt.toIso8601String(),
      };

  static BookingDraft? fromJson(Map<String, dynamic> json) {
    final parkingSpaceId = (json['parking_space_id'] as num?)?.toInt();
    final startDate = json['start_date']?.toString();
    final endDate = json['end_date']?.toString();
    final startTime = json['start_time']?.toString();
    final endTime = json['end_time']?.toString();
    final savedAt = DateTime.tryParse(json['saved_at']?.toString() ?? '');

    if (parkingSpaceId == null ||
        startDate == null ||
        endDate == null ||
        startTime == null ||
        endTime == null ||
        savedAt == null) {
      return null;
    }

    return BookingDraft(
      parkingSpaceId: parkingSpaceId,
      vehicleId: (json['vehicle_id'] as num?)?.toInt(),
      startDate: startDate,
      endDate: endDate,
      startTime: startTime,
      endTime: endTime,
      slotId: (json['slot_id'] as num?)?.toInt(),
      authorizedDriverName: json['authorized_driver_name']?.toString(),
      savedAt: savedAt,
    );
  }
}

class BookingDraftService {
  static const _keyPrefix = 'eparada_booking_draft_';
  static const _maxAge = Duration(hours: 24);

  static String _key(int parkingSpaceId) => '$_keyPrefix$parkingSpaceId';

  static Future<void> saveDraft(BookingDraft draft) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(draft.parkingSpaceId), jsonEncode(draft.toJson()));
  }

  static Future<BookingDraft?> loadDraft(int parkingSpaceId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(parkingSpaceId));
    if (raw == null || raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        await clearDraft(parkingSpaceId);
        return null;
      }
      final draft = BookingDraft.fromJson(Map<String, dynamic>.from(decoded));
      if (draft == null ||
          DateTime.now().difference(draft.savedAt) > _maxAge) {
        await clearDraft(parkingSpaceId);
        return null;
      }
      return draft;
    } catch (_) {
      await clearDraft(parkingSpaceId);
      return null;
    }
  }

  static Future<void> clearDraft(int parkingSpaceId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(parkingSpaceId));
  }
}
