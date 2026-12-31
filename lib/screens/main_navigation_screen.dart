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
  AdminReviewKind _adminReviewKind = AdminReviewKind.accounts;
  String _adminReviewStatus = 'pending';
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

  void _handleDashboardMetricTap(String metricKey) {
    final key = metricKey.toLowerCase();
    if (widget.user.isParkingOwner) {
      if (key.contains('space')) {
        _selectTab(1); // Spaces
      } else if (key.contains('request') ||
          key.contains('payment') ||
          key.contains('reservation')) {
        _selectTab(3); // Requests (index 3 now that QR is centered at index 2)
      } else if (key.contains('qr') || key.contains('scan')) {
        _selectTab(2); // Center Scan QR
      }
      return;
    }

    if (widget.user.isAdmin) {
      if (key == 'users') {
        setState(() {
          _adminReviewKind = AdminReviewKind.accounts;
          _adminReviewStatus = '';
          _cachedPages[1] = null;
        });
        _selectTab(1);
      } else if (key.contains('user')) {
        setState(() {
          _adminReviewKind = AdminReviewKind.accounts;
          _adminReviewStatus = 'pending';
          _cachedPages[1] = null;
        });
        _selectTab(1);
      } else if (key.contains('vehicle')) {
        setState(() {
          _adminReviewKind = AdminReviewKind.vehicles;
          _adminReviewStatus = 'pending';
          _cachedPages[1] = null;
        });
        _selectTab(1);
      } else if (key.contains('space')) {
        setState(() {
          _adminReviewKind = AdminReviewKind.spaces;
          _adminReviewStatus = 'pending';
          _cachedPages[1] = null;
        });
        _selectTab(1);
      } else if (key.contains('reservation') || key.contains('booking')) {
        _selectTab(2);
      } else {
        _selectTab(3);
      }
      return;
    }

    if (widget.user.isDriver) {
      if (key.contains('space')) {
        _selectTab(0);
      } else {
        _selectTab(1);
      }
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
        0 => DashboardScreen(
          user: widget.user,
          onMetricTap: _handleDashboardMetricTap,
        ),
        1 => const OwnerSpacesScreen(),
        2 => const OwnerCheckpointScreen(),
        3 => const OwnerReservationsScreen(),
        _ => const ProfileScreen(),
      };
    }

    return switch (index) {
      0 => DashboardScreen(
        user: widget.user,
        onMetricTap: _handleDashboardMetricTap,
      ),
      1 => AdminReviewsScreen(
        initialKind: _adminReviewKind,
        initialStatus: _adminReviewStatus,
      ),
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
      if (widget.user.isAdmin && index == 1) {
        return AdminReviewsScreen(
          initialKind: _adminReviewKind,
          initialStatus: _adminReviewStatus,
        );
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
      ? [
          const NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          const NavigationDestination(
            icon: Icon(Icons.local_parking_outlined),
            selectedIcon: Icon(Icons.local_parking),
            label: 'Spaces',
          ),
          NavigationDestination(
            icon: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: const Color(0xFF064E3B),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF10B981).withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.qr_code_scanner_rounded,
                color: Color(0xFFFFDE70),
                size: 22,
              ),
            ),
            selectedIcon: Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Color(0xFF10B981),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.qr_code_scanner_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
            label: 'Scan QR',
          ),
          const NavigationDestination(
            icon: Icon(Icons.pending_actions_outlined),
            selectedIcon: Icon(Icons.pending_actions),
            label: 'Requests',
          ),
          const NavigationDestination(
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
