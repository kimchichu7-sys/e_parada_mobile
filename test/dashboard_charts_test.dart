import 'package:e_parada_mobile/models/dashboard_summary.dart';
import 'package:e_parada_mobile/widgets/dashboard_analytics_charts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'DashboardAnalyticsCharts renders live 7-day revenue and vehicle distribution without peak hours',
      (tester) async {
    final summary = DashboardSummary.fromJson({
      'title': 'Owner Dashboard',
      'subtitle': 'Manage your parking spaces and track earnings',
      'role': 'parking_owner',
      'metrics': [
        {'key': 'total_revenue', 'label': 'Total Revenue', 'value': '₱15,400'},
        {'key': 'active_spaces', 'label': 'Active Spaces', 'value': '4'},
      ],
      'analytics': {
        'week_growth_percent': 18.4,
        'daily_series': [
          {'date': '2026-12-25', 'label': 'Mon', 'revenue': 1200, 'bookings': 5},
          {'date': '2026-12-26', 'label': 'Tue', 'revenue': 1800, 'bookings': 8},
          {'date': '2026-12-27', 'label': 'Wed', 'revenue': 2100, 'bookings': 9},
          {'date': '2026-12-28', 'label': 'Thu', 'revenue': 1900, 'bookings': 7},
          {'date': '2026-12-29', 'label': 'Fri', 'revenue': 3200, 'bookings': 12},
          {'date': '2026-12-30', 'label': 'Sat', 'revenue': 4200, 'bookings': 16},
          {'date': '2026-12-31', 'label': 'Sun', 'revenue': 3800, 'bookings': 14},
        ],
        'vehicle_breakdown': {
          'total': 10,
          'cars_pct': 60,
          'motorcycles_pct': 30,
          'vans_pct': 10,
          'cars_count': 6,
          'motorcycles_count': 3,
          'vans_count': 1,
        },
      },
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardAnalyticsCharts(
              summary: summary,
              isOwnerOrAdmin: true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('7-Day Live Revenue & Demand'), findsOneWidget);
    expect(find.text('+18.4% vs prev 7d'), findsOneWidget);
    expect(find.text('Peak Parking Hours & Turnover'), findsNothing);
    expect(find.text('Vehicle Type Breakdown'), findsOneWidget);
    expect(find.text('Cars / SUV'), findsOneWidget);
    expect(find.text('Motorcycles'), findsOneWidget);
    expect(find.text('Vans / Trucks'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('30%'), findsOneWidget);

    // Tap on Monday bar
    await tester.tap(find.text('Mon'));
    await tester.pumpAndSettle();
    expect(find.text('Mon Insights'), findsOneWidget);
    expect(find.text('₱1200.00'), findsOneWidget);
  });

  testWidgets(
      'DashboardAnalyticsCharts renders cleanly on narrow mobile viewports without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final summary = DashboardSummary.fromJson({
      'title': 'Owner Dashboard',
      'subtitle': 'Manage your parking spaces and track earnings',
      'role': 'parking_owner',
      'metrics': [
        {'key': 'total_revenue', 'label': 'Total Revenue', 'value': '₱15,400'},
      ],
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardAnalyticsCharts(
              summary: summary,
              isOwnerOrAdmin: true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('+0.0% vs prev 7d'), findsOneWidget);
    expect(find.text('Peak Parking Hours & Turnover'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
