import '../models/vehicle.dart';
import '../models/vehicle_catalog.dart';
import 'api_client.dart';
import 'auth_service.dart';

class VehicleListResult {
  const VehicleListResult({
    required this.vehicles,
    required this.maximum,
    required this.remaining,
    this.canAddVehicle = true,
    this.accountVerified = true,
  });

  final List<Vehicle> vehicles;
  final int maximum;
  final int remaining;
  final bool canAddVehicle;
  final bool accountVerified;
}

class VehicleService {
  static VehicleCatalog? _catalog;
  static const vehicleTypes = [
    'Motorcycle',
    'Car',
    'SUV/MPV',
    'Pickup/Van',
  ];

  static Future<VehicleCatalog> fetchCatalog({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _catalog != null) return _catalog!;

    final response = await ApiClient.get('vehicle-catalog');
    ApiClient.requireStatus(response, const {200});
    _catalog = VehicleCatalog.fromJson(ApiClient.decodeObject(response));
    return _catalog!;
  }

  static Future<VehicleListResult> fetchVehicles() async {
    final token = await AuthService.requireToken();
    final response = await ApiClient.get(
      'vehicles',
      headers: AuthService.bearerHeaders(token),
    );
    ApiClient.requireStatus(response, const {200});

    final body = ApiClient.decodeObject(response);
    final data = body['data'];
    final meta = body['meta'];

    if (data is! List || meta is! Map) {
      throw const ApiException(
        'The vehicle list returned by the server is invalid.',
      );
    }

    final maximum = (meta['maximum'] as num?)?.toInt() ?? 3;
    final remaining = (meta['remaining'] as num?)?.toInt() ?? 0;
    final accountVerified = meta.containsKey('account_verified')
        ? meta['account_verified'] == true
        : true;
    final canAddVehicle = meta.containsKey('can_add_vehicle')
        ? meta['can_add_vehicle'] == true
        : (accountVerified && remaining > 0);

    await _syncMetaMap(Map<String, dynamic>.from(meta));

    return VehicleListResult(
      vehicles: data
          .whereType<Map>()
          .map((item) => Vehicle.fromJson(Map<String, dynamic>.from(item)))
          .toList(),
      maximum: maximum,
      remaining: remaining,
      canAddVehicle: canAddVehicle,
      accountVerified: accountVerified,
    );
  }

  static Future<String> addVehicle({
    required String plateNumber,
    required String vehicleType,
    required String vehicleMake,
    required String vehicleColor,
    required String vehicleModel,
    required UploadFileData vehiclePhoto,
    required UploadFileData vehiclePhotoBack,
    UploadFileData? orPhoto,
    UploadFileData? crPhoto,
    UploadFileData? authorizationLetter,
    DateTime? registrationExpiry,
    bool isOwnerDriving = true,
    String? registeredOwnerName,
  }) async {
    final token = await AuthService.requireToken();
    final response = await ApiClient.postMultipart(
      'vehicles',
      headers: AuthService.bearerHeaders(token),
      fields: {
        'plate_number': plateNumber,
        'vehicle_type': vehicleType,
        'vehicle_make': vehicleMake,
        'vehicle_color': vehicleColor,
        'vehicle_model': vehicleModel,
        'vehicle_photo_consent': '1',
        'is_owner_driving': isOwnerDriving ? '1' : '0',
        if (registrationExpiry != null)
          'registration_expiry': registrationExpiry.toIso8601String().substring(0, 10),
        if (registeredOwnerName != null && registeredOwnerName.isNotEmpty)
          'registered_owner_name': registeredOwnerName,
      },
      files: {
        'vehicle_photo': vehiclePhoto,
        'vehicle_photo_back': vehiclePhotoBack,
        'or_photo': ?orPhoto,
        'cr_photo': ?crPhoto,
        'authorization_letter': ?authorizationLetter,
      },
    );
    ApiClient.requireStatus(response, const {201});
    final body = ApiClient.decodeObject(response);
    await _syncMetaIfPresent(body);
    return body['message']?.toString() ?? 'Vehicle submitted for review.';
  }

  static Future<String> updateRejectedVehicle({
    required int vehicleId,
    required String plateNumber,
    required String vehicleType,
    required String vehicleMake,
    required String vehicleColor,
    required String vehicleModel,
    UploadFileData? vehiclePhoto,
    UploadFileData? vehiclePhotoBack,
    UploadFileData? orPhoto,
    UploadFileData? crPhoto,
    UploadFileData? authorizationLetter,
    DateTime? registrationExpiry,
    bool isOwnerDriving = true,
    String? registeredOwnerName,
  }) async {
    final token = await AuthService.requireToken();
    final response = await ApiClient.postMultipart(
      'vehicles/$vehicleId',
      headers: AuthService.bearerHeaders(token),
      fields: {
        'plate_number': plateNumber,
        'vehicle_type': vehicleType,
        'vehicle_make': vehicleMake,
        'vehicle_color': vehicleColor,
        'vehicle_model': vehicleModel,
        'vehicle_photo_consent': '1',
        'is_owner_driving': isOwnerDriving ? '1' : '0',
        if (registrationExpiry != null)
          'registration_expiry': registrationExpiry.toIso8601String().substring(0, 10),
        if (!isOwnerDriving && registeredOwnerName != null && registeredOwnerName.trim().isNotEmpty)
          'registered_owner_name': registeredOwnerName.trim(),
      },
      files: {
        'vehicle_photo': ?vehiclePhoto,
        'vehicle_photo_back': ?vehiclePhotoBack,
        'or_photo': ?orPhoto,
        'cr_photo': ?crPhoto,
        'authorization_letter': ?authorizationLetter,
      },
    );
    ApiClient.requireStatus(response, const {200});
    final body = ApiClient.decodeObject(response);
    await _syncMetaIfPresent(body);
    return body['message']?.toString() ??
        'Vehicle updated and resubmitted for admin review.';
  }

  static Future<String> uploadVehicleDocuments({
    required int vehicleId,
    UploadFileData? orPhoto,
    UploadFileData? crPhoto,
    UploadFileData? authorizationLetter,
    DateTime? registrationExpiry,
    bool? isOwnerDriving,
    String? registeredOwnerName,
  }) async {
    final token = await AuthService.requireToken();
    final response = await ApiClient.postMultipart(
      'vehicles/$vehicleId/documents',
      headers: AuthService.bearerHeaders(token),
      fields: {
        if (isOwnerDriving != null)
          'is_owner_driving': isOwnerDriving ? '1' : '0',
        if (registrationExpiry != null)
          'registration_expiry': registrationExpiry.toIso8601String().substring(0, 10),
        if (registeredOwnerName != null && registeredOwnerName.trim().isNotEmpty)
          'registered_owner_name': registeredOwnerName.trim(),
      },
      files: {
        'or_photo': ?orPhoto,
        'cr_photo': ?crPhoto,
        'authorization_letter': ?authorizationLetter,
      },
    );
    ApiClient.requireStatus(response, const {200});
    return ApiClient.decodeObject(response)['message']?.toString() ??
        'LTO registration documents uploaded.';
  }

  static Future<String?> scanPlateFromPhoto({
    required UploadFileData photo,
    required String vehicleType,
    String side = 'front',
  }) async {
    try {
      final token = await AuthService.requireToken();
      final response = await ApiClient.postMultipart(
        'ocr/scan-plate',
        headers: AuthService.bearerHeaders(token),
        fields: {
          'vehicle_type': vehicleType,
          'side': side == 'back' ? 'back' : 'front',
        },
        files: {
          'image': photo,
        },
        timeout: const Duration(seconds: 20),
      );
      if (response.statusCode != 200) {
        return null;
      }
      final body = ApiClient.decodeObject(response);
      if (body['success'] == true) {
        final raw = body['plate_number']?.toString().trim();
        if (raw != null && raw.isNotEmpty) {
          return raw;
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<String> deleteRejectedVehicle(int vehicleId) async {
    final token = await AuthService.requireToken();
    final response = await ApiClient.delete(
      'vehicles/$vehicleId',
      headers: AuthService.bearerHeaders(token),
    );
    ApiClient.requireStatus(response, const {200});
    final body = ApiClient.decodeObject(response);
    await _syncMetaIfPresent(body);
    return body['message']?.toString() ?? 'Vehicle removed.';
  }

  static Future<String> addCoDriver({
    required int vehicleId,
    required String email,
  }) async {
    final token = await AuthService.requireToken();
    final response = await ApiClient.postJson(
      'vehicles/$vehicleId/co-drivers',
      headers: AuthService.bearerHeaders(token),
      body: {'email': email.trim()},
    );
    ApiClient.requireStatus(response, const {200, 201});
    final body = ApiClient.decodeObject(response);
    return body['message']?.toString() ?? 'Co-driver authorized.';
  }

  static Future<String> removeCoDriver({
    required int vehicleId,
    required int coDriverId,
  }) async {
    final token = await AuthService.requireToken();
    final response = await ApiClient.delete(
      'vehicles/$vehicleId/co-drivers/$coDriverId',
      headers: AuthService.bearerHeaders(token),
    );
    ApiClient.requireStatus(response, const {200});
    final body = ApiClient.decodeObject(response);
    return body['message']?.toString() ?? 'Co-driver access removed.';
  }

  static Future<void> _syncMetaIfPresent(Map<String, dynamic> body) async {
    final meta = body['meta'];
    if (meta is Map) {
      await _syncMetaMap(Map<String, dynamic>.from(meta));
    }
  }

  static Future<void> _syncMetaMap(Map<String, dynamic> meta) async {
    if (!meta.containsKey('remaining')) return;
    final remaining = (meta['remaining'] as num?)?.toInt() ?? 0;
    final accountVerified = meta.containsKey('account_verified')
        ? meta['account_verified'] == true
        : true;
    final canAddVehicle = meta.containsKey('can_add_vehicle')
        ? meta['can_add_vehicle'] == true
        : (accountVerified && remaining > 0);

    await AuthService.syncGarageMeta(
      remainingVehicleSlots: remaining,
      canAddVehicle: canAddVehicle,
      hasApprovedVehicle: meta.containsKey('has_approved_vehicle')
          ? meta['has_approved_vehicle'] == true
          : null,
      canReserve: meta.containsKey('can_reserve')
          ? meta['can_reserve'] == true
          : null,
    );
  }

  static Future<Map<String, String>> photoHeaders() async {
    final token = await AuthService.requireToken();
    return AuthService.bearerHeaders(token);
  }
}
