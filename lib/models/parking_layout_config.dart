class ParkingLayoutConfig {
  const ParkingLayoutConfig({
    this.layout = 'two_sided',
    this.orientation = 'vertical',
    this.entrance = 'top',
    this.columns = 4,
  });

  final String layout; // 'single_row' | 'two_sided' | 'grid'
  final String orientation; // 'vertical' | 'horizontal' | 'angled'
  final String entrance; // 'top' | 'bottom' | 'left' | 'right'
  final int columns; // 2..6

  double get defaultRotation {
    switch (orientation) {
      case 'horizontal':
        return 90;
      case 'angled':
        return 45;
      default:
        return 0;
    }
  }

  String get layoutLabel {
    switch (layout) {
      case 'single_row':
        return 'Single Row';
      case 'grid':
        return 'Grid ($columns cols)';
      default:
        return 'Two-Sided Aisle';
    }
  }

  String get orientationLabel {
    switch (orientation) {
      case 'horizontal':
        return 'Horizontal';
      case 'angled':
        return 'Angled 45°';
      default:
        return 'Vertical';
    }
  }

  ParkingLayoutConfig copyWith({
    String? layout,
    String? orientation,
    String? entrance,
    int? columns,
  }) {
    return ParkingLayoutConfig(
      layout: layout ?? this.layout,
      orientation: orientation ?? this.orientation,
      entrance: entrance ?? this.entrance,
      columns: (columns ?? this.columns).clamp(2, 6),
    );
  }

  Map<String, dynamic> toJson() => {
        'layout': layout,
        'orientation': orientation,
        'entrance': entrance,
        'columns': columns,
      };

  factory ParkingLayoutConfig.fromJson(dynamic raw) {
    if (raw is! Map) return const ParkingLayoutConfig();
    final map = Map<String, dynamic>.from(raw);
    final rawLayout = map['layout']?.toString() ?? 'two_sided';
    final rawOrientation = map['orientation']?.toString() ?? 'vertical';
    final rawEntrance = map['entrance']?.toString() ?? 'top';
    final rawCols = (map['columns'] as num?)?.toInt() ??
        int.tryParse(map['columns']?.toString() ?? '') ??
        4;

    return ParkingLayoutConfig(
      layout: const {'single_row', 'two_sided', 'grid'}.contains(rawLayout)
          ? rawLayout
          : 'two_sided',
      orientation:
          const {'vertical', 'horizontal', 'angled'}.contains(rawOrientation)
              ? rawOrientation
              : 'vertical',
      entrance:
          const {'top', 'bottom', 'left', 'right'}.contains(rawEntrance)
              ? rawEntrance
              : 'top',
      columns: rawCols.clamp(2, 6),
    );
  }
}
