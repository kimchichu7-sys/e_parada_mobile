import 'dart:typed_data';

import 'package:e_parada_mobile/services/booking_draft_service.dart';
import 'package:e_parada_mobile/utils/photo_quality_checker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _solidRgba(int width, int height, int r, int g, int b) {
  final bytes = Uint8List(width * height * 4);
  for (var i = 0; i < bytes.length; i += 4) {
    bytes[i] = r;
    bytes[i + 1] = g;
    bytes[i + 2] = b;
    bytes[i + 3] = 255;
  }
  return bytes;
}

Uint8List _sharpCheckerboardRgba(int width, int height) {
  final bytes = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final offset = (y * width + x) * 4;
      final isLight = ((x ~/ 8) + (y ~/ 8)).isEven;
      final v = isLight ? 190 : 75;
      bytes[offset] = v;
      bytes[offset + 1] = v;
      bytes[offset + 2] = v;
      bytes[offset + 3] = 255;
    }
  }
  return bytes;
}

void main() {
  group('BookingDraftService', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('saves, restores, and clears a booking draft', () async {
      final draft = BookingDraft(
        parkingSpaceId: 42,
        vehicleId: 7,
        startDate: '2026-12-20',
        endDate: '2026-12-20',
        startTime: '09:00',
        endTime: '11:00',
        slotId: 12,
        authorizedDriverName: 'Maria Santos',
        savedAt: DateTime.now(),
      );

      await BookingDraftService.saveDraft(draft);
      final loaded = await BookingDraftService.loadDraft(42);

      expect(loaded, isNotNull);
      expect(loaded!.vehicleId, 7);
      expect(loaded.slotId, 12);
      expect(loaded.authorizedDriverName, 'Maria Santos');
      expect(loaded.startDate, '2026-12-20');

      await BookingDraftService.clearDraft(42);
      expect(await BookingDraftService.loadDraft(42), isNull);
    });

    test('auto-expires drafts older than 24 hours', () async {
      final staleDraft = BookingDraft(
        parkingSpaceId: 99,
        vehicleId: 3,
        startDate: '2026-12-10',
        endDate: '2026-12-10',
        startTime: '08:00',
        endTime: '10:00',
        savedAt: DateTime.now().subtract(const Duration(hours: 30)),
      );

      await BookingDraftService.saveDraft(staleDraft);
      final loaded = await BookingDraftService.loadDraft(99);
      expect(loaded, isNull);
    });
  });

  group('PhotoQualityChecker', () {
    test('accepts well-lit high-contrast photo at adequate resolution', () {
      final rgba = _sharpCheckerboardRgba(400, 300);
      final result = PhotoQualityChecker.analyzeRgba(
        rgba: rgba,
        width: 400,
        height: 300,
      );

      expect(result.isGood, isTrue);
      expect(result.warnings, isEmpty);
    });

    test('flags low resolution, darkness, glare, and blur', () {
      final darkSmall = PhotoQualityChecker.analyzeRgba(
        rgba: _solidRgba(160, 120, 10, 10, 10),
        width: 160,
        height: 120,
      );
      expect(darkSmall.isGood, isFalse);
      expect(darkSmall.warnings.any((w) => w.contains('Low resolution')), isTrue);
      expect(darkSmall.warnings.any((w) => w.contains('too dark')), isTrue);
      expect(darkSmall.warnings.any((w) => w.contains('blurry')), isTrue);

      final glare = PhotoQualityChecker.analyzeRgba(
        rgba: _solidRgba(400, 300, 250, 250, 250),
        width: 400,
        height: 300,
      );
      expect(glare.isGood, isFalse);
      expect(glare.warnings.any((w) => w.contains('glare')), isTrue);
    });
  });
}
