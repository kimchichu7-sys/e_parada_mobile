import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/dashboard_summary.dart';

class DashboardAnalyticsCharts extends StatefulWidget {
  const DashboardAnalyticsCharts({
    super.key,
    required this.summary,
    required this.isOwnerOrAdmin,
  });

  final DashboardSummary summary;
  final bool isOwnerOrAdmin;

  @override
  State<DashboardAnalyticsCharts> createState() =>
      _DashboardAnalyticsChartsState();
}

class _DashboardAnalyticsChartsState extends State<DashboardAnalyticsCharts> {
  int _selectedDayIndex = 6;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    if (!widget.isOwnerOrAdmin) {
      return const SizedBox.shrink();
    }

    final analytics = widget.summary.analytics;
    final series = (analytics != null && analytics.dailySeries.isNotEmpty)
        ? analytics.dailySeries
        : const [
            DashboardDayPoint(date: '', label: 'Mon', revenue: 0, bookings: 0),
            DashboardDayPoint(date: '', label: 'Tue', revenue: 0, bookings: 0),
            DashboardDayPoint(date: '', label: 'Wed', revenue: 0, bookings: 0),
            DashboardDayPoint(date: '', label: 'Thu', revenue: 0, bookings: 0),
            DashboardDayPoint(date: '', label: 'Fri', revenue: 0, bookings: 0),
            DashboardDayPoint(date: '', label: 'Sat', revenue: 0, bookings: 0),
            DashboardDayPoint(date: '', label: 'Sun', revenue: 0, bookings: 0),
          ];

    final selectedIndex = _selectedDayIndex.clamp(0, series.length - 1);
    final selectedDay = series[selectedIndex];
    final maxRevenue = series.fold<double>(
      1.0,
      (prev, item) => math.max(prev, item.revenue),
    );
    final growth = analytics?.weekGrowthPercent ?? 0.0;
    final growthPositive = growth >= 0;
    final growthLabel =
        '${growthPositive ? '+' : ''}${growth.toStringAsFixed(1)}% vs prev 7d';
    final breakdown =
        analytics?.vehicleBreakdown ?? const DashboardVehicleBreakdown();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 7-Day Live Revenue & Demand Trend Card
        Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF09261B) : const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? const Color(0xFF065F46) : const Color(0xFFA7F3D0),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final badgeColor = growthPositive
                        ? (isDark
                              ? const Color(0xFF6EE7B7)
                              : const Color(0xFF166534))
                        : (isDark
                              ? const Color(0xFFFCA5A5)
                              : const Color(0xFF991B1B));
                    final badgeBg = growthPositive
                        ? (isDark
                              ? const Color(0xFF064E3B)
                              : const Color(0xFFDCFCE7))
                        : (isDark
                              ? const Color(0xFF450A0A)
                              : const Color(0xFFFEE2E2));
                    final badge = Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: badgeColor.withValues(alpha: 0.4),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            growthPositive
                                ? Icons.trending_up_rounded
                                : Icons.trending_down_rounded,
                            size: 14,
                            color: badgeColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            growthLabel,
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    );

                    final titleRow = Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF10B981,
                            ).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.bar_chart_rounded,
                            color: Color(0xFF10B981),
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '7-Day Live Revenue & Demand',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                'Live paid revenue · Tap any day bar',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );

                    if (constraints.maxWidth < 430) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [titleRow, const SizedBox(height: 10), badge],
                      );
                    }
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: titleRow),
                        const SizedBox(width: 8),
                        badge,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),

                // Selected Day Live Banner
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: 0.6,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        '${selectedDay.label} Insights',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          Text(
                            '₱${selectedDay.revenue.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: colors.primary,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            '(${selectedDay.bookings} booking${selectedDay.bookings == 1 ? '' : 's'})',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Interactive Bar Chart
                SizedBox(
                  height: 148,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(series.length, (i) {
                      final point = series[i];
                      final isSelected = i == selectedIndex;
                      final ratio = maxRevenue > 0
                          ? (point.revenue / maxRevenue).clamp(0.0, 1.0)
                          : 0.0;
                      final barHeight = point.revenue > 0
                          ? (ratio * 92).clamp(14.0, 92.0)
                          : 8.0;

                      final shortRev = point.revenue >= 1000
                          ? '₱${(point.revenue / 1000).toStringAsFixed(1)}k'
                          : '₱${point.revenue.toStringAsFixed(0)}';

                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedDayIndex = i),
                          behavior: HitTestBehavior.opaque,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                shortRev,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w900
                                      : FontWeight.w600,
                                  color: isSelected
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 5),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                width: isSelected ? 26 : 20,
                                height: barHeight,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? colors.primary
                                      : (point.revenue > 0
                                            ? const Color(0xFF10B981)
                                                  .withValues(alpha: 0.55)
                                            : colors.outlineVariant.withValues(
                                                alpha: 0.45,
                                              )),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                point.label,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w900
                                      : FontWeight.w600,
                                  color: isSelected
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Live Vehicle Type Breakdown Card (Peak Parking Hours Removed per Evaluator Feedback)
        Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF07242B) : const Color(0xFFF0FDFA),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? const Color(0xFF115E59) : const Color(0xFF99F6E4),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF06B6D4).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.pie_chart_outline_rounded,
                        color: Color(0xFF0891B2),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Vehicle Type Breakdown',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            breakdown.total > 0
                                ? 'Live distribution across ${breakdown.total} active/completed booking${breakdown.total == 1 ? '' : 's'}'
                                : 'Updates automatically as drivers book',
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _VehicleSegmentBox(
                        icon: Icons.directions_car_rounded,
                        label: 'Cars / SUV',
                        percentage: '${breakdown.carsPct}%',
                        countLabel: '${breakdown.carsCount} booked',
                        color: const Color(0xFF2563EB),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _VehicleSegmentBox(
                        icon: Icons.two_wheeler_rounded,
                        label: 'Motorcycles',
                        percentage: '${breakdown.motorcyclesPct}%',
                        countLabel: '${breakdown.motorcyclesCount} booked',
                        color: const Color(0xFF16A34A),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _VehicleSegmentBox(
                        icon: Icons.airport_shuttle_rounded,
                        label: 'Vans / Trucks',
                        percentage: '${breakdown.vansPct}%',
                        countLabel: '${breakdown.vansCount} booked',
                        color: const Color(0xFFD97706),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _VehicleSegmentBox extends StatelessWidget {
  const _VehicleSegmentBox({
    required this.icon,
    required this.label,
    required this.percentage,
    required this.countLabel,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String percentage;
  final String countLabel;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(
            percentage,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 18,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          Text(
            countLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
