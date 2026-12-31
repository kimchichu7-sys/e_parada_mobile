class DashboardMetric {
  const DashboardMetric({
    required this.key,
    required this.label,
    required this.value,
  });

  final String key;
  final String label;
  final int value;

  factory DashboardMetric.fromJson(Map<String, dynamic> json) {
    final rawVal = json['value'];
    int parsedVal = 0;
    if (rawVal is num) {
      parsedVal = rawVal.toInt();
    } else if (rawVal != null) {
      parsedVal =
          int.tryParse(rawVal.toString().replaceAll(RegExp(r'[^0-9]'), '')) ??
          0;
    }

    return DashboardMetric(
      key: json['key']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      value: parsedVal,
    );
  }
}

class DashboardDayPoint {
  const DashboardDayPoint({
    required this.date,
    required this.label,
    required this.revenue,
    required this.bookings,
  });

  final String date;
  final String label;
  final double revenue;
  final int bookings;

  factory DashboardDayPoint.fromJson(Map<String, dynamic> json) {
    return DashboardDayPoint(
      date: json['date']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      revenue: (json['revenue'] as num?)?.toDouble() ?? 0.0,
      bookings: (json['bookings'] as num?)?.toInt() ?? 0,
    );
  }
}

class DashboardVehicleBreakdown {
  const DashboardVehicleBreakdown({
    this.total = 0,
    this.carsCount = 0,
    this.motorcyclesCount = 0,
    this.vansCount = 0,
    this.carsPct = 0,
    this.motorcyclesPct = 0,
    this.vansPct = 0,
  });

  final int total;
  final int carsCount;
  final int motorcyclesCount;
  final int vansCount;
  final int carsPct;
  final int motorcyclesPct;
  final int vansPct;

  factory DashboardVehicleBreakdown.fromJson(Map<String, dynamic> json) {
    return DashboardVehicleBreakdown(
      total: (json['total'] as num?)?.toInt() ?? 0,
      carsCount: (json['cars_count'] as num?)?.toInt() ?? 0,
      motorcyclesCount: (json['motorcycles_count'] as num?)?.toInt() ?? 0,
      vansCount: (json['vans_count'] as num?)?.toInt() ?? 0,
      carsPct: (json['cars_pct'] as num?)?.toInt() ?? 0,
      motorcyclesPct: (json['motorcycles_pct'] as num?)?.toInt() ?? 0,
      vansPct: (json['vans_pct'] as num?)?.toInt() ?? 0,
    );
  }
}

class DashboardAnalytics {
  const DashboardAnalytics({
    this.dailySeries = const [],
    this.weekTotalRevenue = 0.0,
    this.weekGrowthPercent = 0.0,
    this.vehicleBreakdown = const DashboardVehicleBreakdown(),
  });

  final List<DashboardDayPoint> dailySeries;
  final double weekTotalRevenue;
  final double weekGrowthPercent;
  final DashboardVehicleBreakdown vehicleBreakdown;

  factory DashboardAnalytics.fromJson(Map<String, dynamic> json) {
    final rawSeries = json['daily_series'];
    final rawVehicles = json['vehicle_breakdown'];

    return DashboardAnalytics(
      dailySeries: rawSeries is List
          ? rawSeries
                .whereType<Map>()
                .map(
                  (item) => DashboardDayPoint.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList()
          : const [],
      weekTotalRevenue: (json['week_total_revenue'] as num?)?.toDouble() ?? 0.0,
      weekGrowthPercent:
          (json['week_growth_percent'] as num?)?.toDouble() ?? 0.0,
      vehicleBreakdown: rawVehicles is Map
          ? DashboardVehicleBreakdown.fromJson(
              Map<String, dynamic>.from(rawVehicles),
            )
          : const DashboardVehicleBreakdown(),
    );
  }
}

class DashboardPendingRequest {
  const DashboardPendingRequest({
    required this.id,
    required this.backupReference,
    required this.driverName,
    required this.parkingSpaceName,
    required this.slotLabel,
    required this.vehicleType,
    required this.plateNumber,
    required this.schedule,
    required this.totalAmount,
  });

  final int id;
  final String backupReference;
  final String driverName;
  final String parkingSpaceName;
  final String slotLabel;
  final String vehicleType;
  final String plateNumber;
  final String schedule;
  final double totalAmount;

  factory DashboardPendingRequest.fromJson(Map<String, dynamic> json) {
    return DashboardPendingRequest(
      id: (json['id'] as num?)?.toInt() ?? 0,
      backupReference: json['backup_reference']?.toString() ?? '',
      driverName: json['driver_name']?.toString() ?? 'Driver',
      parkingSpaceName:
          json['parking_space_name']?.toString() ?? 'Parking Space',
      slotLabel: json['slot_label']?.toString() ?? 'Slot',
      vehicleType: json['vehicle_type']?.toString() ?? 'Vehicle',
      plateNumber: json['plate_number']?.toString() ?? '',
      schedule: json['schedule']?.toString() ?? '',
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class DashboardSummary {
  const DashboardSummary({
    required this.role,
    required this.title,
    required this.subtitle,
    required this.metrics,
    this.pendingRequests = const [],
    this.analytics,
  });

  final String role;
  final String title;
  final String subtitle;
  final List<DashboardMetric> metrics;
  final List<DashboardPendingRequest> pendingRequests;
  final DashboardAnalytics? analytics;

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    final rawMetrics = json['metrics'];
    final rawPending = json['pending_requests'];
    final rawAnalytics = json['analytics'];

    return DashboardSummary(
      role: json['role']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Dashboard',
      subtitle: json['subtitle']?.toString() ?? '',
      metrics: rawMetrics is List
          ? rawMetrics
                .whereType<Map>()
                .map(
                  (item) =>
                      DashboardMetric.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList()
          : const [],
      pendingRequests: rawPending is List
          ? rawPending
                .whereType<Map>()
                .map(
                  (item) => DashboardPendingRequest.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList()
          : const [],
      analytics: rawAnalytics is Map
          ? DashboardAnalytics.fromJson(Map<String, dynamic>.from(rawAnalytics))
          : null,
    );
  }
}
