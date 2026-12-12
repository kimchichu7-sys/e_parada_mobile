import 'package:flutter/material.dart';

import '../models/auth_user.dart';
import '../services/auth_service.dart';
import '../widgets/terms_and_conditions_dialog.dart';
import 'admin_operations_screen.dart';
import 'admin_reservations_screen.dart';
import 'admin_reviews_screen.dart';
import 'dashboard_screen.dart';
import 'find_screen.dart';
import 'owner_checkpoint_screen.dart';
import 'owner_reservations_screen.dart';
import 'owner_spaces_screen.dart';
import 'profile_screen.dart';
import 'reservations_screen.dart';
import 'vehicle_garage_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key, required this.user});

  final AuthUser user;

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  late final List<bool> _activatedTabs = List<bool>.generate(
    _destinations.length,
    (index) => index == 0,
  );
  late final List<Widget?> _cachedPages = List<Widget?>.filled(
    _destinations.length,
    null,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPostVerificationTerms();
    });
  }

  Future<void> _checkPostVerificationTerms() async {
    if (!mounted) return;
    if (widget.user.emailVerified && widget.user.termsAccepted) {
      return;
    }
    if (widget.user.emailVerified && !widget.user.termsAccepted) {
      await TermsAndConditionsDialog.show(context);
      return;
    }
    try {
      final freshUser = await AuthService.fetchMe();
      if (!mounted || freshUser == null) return;
      if (freshUser.emailVerified && !freshUser.termsAccepted) {
        await TermsAndConditionsDialog.show(context);
      }
    } catch (_) {
      // Ignore background refresh errors during offline/test runs.
    }
  }

  Widget _buildTabPage(int index) {
    if (widget.user.isDriver) {
      return switch (index) {
        0 => const FindScreen(),
        1 => ReservationsScreen(isActive: _selectedIndex == 1),
        2 => const VehicleGarageScreen(),
        _ => const ProfileScreen(),
      };
    }

    if (widget.user.isParkingOwner) {
      return switch (index) {
        0 => DashboardScreen(user: widget.user),
        1 => const OwnerSpacesScreen(),
        2 => const OwnerReservationsScreen(),
        3 => const OwnerCheckpointScreen(),
        _ => const ProfileScreen(),
      };
    }

    return switch (index) {
      0 => DashboardScreen(user: widget.user),
      1 => const AdminReviewsScreen(),
      2 => const AdminReservationsScreen(),
      3 => const AdminOperationsScreen(),
      _ => const ProfileScreen(),
    };
  }

  List<Widget> _buildLazyChildren() {
    return List<Widget>.generate(_destinations.length, (index) {
      if (!_activatedTabs[index]) {
        return const SizedBox.shrink();
      }
      if (widget.user.isDriver && index == 1) {
        return ReservationsScreen(isActive: _selectedIndex == 1);
      }
      return _cachedPages[index] ??= _buildTabPage(index);
    });
  }

  void _selectTab(int index) {
    setState(() {
      _selectedIndex = index;
      _activatedTabs[index] = true;
    });
  }

  late final List<NavigationDestination> _destinations = widget.user.isDriver
      ? const [
          NavigationDestination(
            icon: Icon(Icons.local_parking_outlined),
            selectedIcon: Icon(Icons.local_parking_rounded),
            label: 'Find',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Booking',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_car_outlined),
            selectedIcon: Icon(Icons.directions_car),
            label: 'Garage',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ]
      : widget.user.isParkingOwner
      ? const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_parking_outlined),
            selectedIcon: Icon(Icons.local_parking),
            label: 'Spaces',
          ),
          NavigationDestination(
            icon: Icon(Icons.pending_actions_outlined),
            selectedIcon: Icon(Icons.pending_actions),
            label: 'Requests',
          ),
          NavigationDestination(
            icon: Icon(Icons.qr_code_scanner_outlined),
            selectedIcon: Icon(Icons.qr_code_scanner),
            label: 'Validate',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ]
      : const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.fact_check_outlined),
            selectedIcon: Icon(Icons.fact_check),
            label: 'Reviews',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Bookings',
          ),
          NavigationDestination(
            icon: Icon(Icons.admin_panel_settings_outlined),
            selectedIcon: Icon(Icons.admin_panel_settings),
            label: 'Activity',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ];

  @override
  Widget build(BuildContext context) {
    final orientation = MediaQuery.orientationOf(context);
    final isLandscape = orientation == Orientation.landscape;

    final children = _buildLazyChildren();

    if (isLandscape) {
      return Scaffold(
        body: Row(
          children: [
            SafeArea(
              right: false,
              child: NavigationRail(
                selectedIndex: _selectedIndex,
                onDestinationSelected: _selectTab,
                labelType: NavigationRailLabelType.all,
                destinations: _destinations.map((d) {
                  return NavigationRailDestination(
                    icon: d.icon,
                    selectedIcon: d.selectedIcon,
                    label: Text(d.label),
                  );
                }).toList(),
              ),
            ),
            const VerticalDivider(thickness: 1, width: 1),
            Expanded(
              child: IndexedStack(
                index: _selectedIndex,
                children: children,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: children),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: _selectTab,
        destinations: _destinations,
      ),
    );
  }
}
