import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/auth_user.dart';
import '../services/auth_service.dart';
import '../widgets/app_feedback_dialog.dart';
import '../widgets/change_password_dialog.dart';
import '../widgets/delete_account_dialog.dart';
import '../widgets/email_verification_dialog.dart';
import '../widgets/export_records_sheet.dart';
import '../widgets/paymongo_settings_dialog.dart';
import '../widgets/terms_and_conditions_dialog.dart';
import 'incident_report_screen.dart';
import 'incident_reports_list_screen.dart';
import 'my_activity_log_screen.dart';
import 'support_screen.dart';
import 'welcome_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<AuthUser?> _future;

  @override
  void initState() {
    super.initState();
    _future = AuthService.fetchMe();
  }

  Future<void> _refresh() async {
    final request = AuthService.fetchMe();
    setState(() {
      _future = request;
    });
    final user = await request;
    if (mounted && user != null && user.emailVerified && !user.termsAccepted) {
      await TermsAndConditionsDialog.show(context);
      if (mounted) {
        setState(() {
          _future = AuthService.fetchMe();
        });
      }
    }
  }

  Future<void> _logout() async {
    await AuthService.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      (_) => false,
    );
  }

  Future<void> _openEmailVerification(String email) async {
    final verifiedUser = await EmailVerificationDialog.show(
      context,
      email: email,
    );
    if (!mounted) return;
    if (verifiedUser != null &&
        verifiedUser.emailVerified &&
        !verifiedUser.termsAccepted) {
      await TermsAndConditionsDialog.show(context);
    }
    if (mounted) {
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            tooltip: 'Refresh account status',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<AuthUser?>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError || snapshot.data == null) {
            return _ProfileError(
              message:
                  snapshot.error?.toString() ?? 'Unable to load your profile.',
              onRetry: _refresh,
            );
          }

          final user = snapshot.data!;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final tileTitleColor = isDark ? AppPalette.powderBlue : null;

          return RefreshIndicator(
            onRefresh: _refresh,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                _AccountCard(user: user),
                const SizedBox(height: 16),
                _StatusCard(
                  icon: user.emailVerified
                      ? Icons.mark_email_read_outlined
                      : Icons.mark_email_unread_outlined,
                  title: 'Email verification',
                  value: user.emailVerified ? 'Verified' : 'Action required',
                  approved: user.emailVerified,
                  actionLabel: user.emailVerified ? null : 'Verify Email',
                  onAction: user.emailVerified
                      ? null
                      : () => _openEmailVerification(user.email),
                ),
                const SizedBox(height: 12),
                _StatusCard(
                  icon: Icons.verified_user_outlined,
                  title: 'Account review',
                  value: _verificationLabel(user.verificationStatus),
                  approved: user.verificationStatus == 'approved',
                ),
                if (user.isDriver) ...[
                  const SizedBox(height: 12),
                  _StatusCard(
                    icon: Icons.directions_car_outlined,
                    title: 'Approved vehicle',
                    value: user.hasApprovedVehicle
                        ? 'Available for reservations'
                        : (user.isAccountVerified
                              ? 'Add a vehicle in Garage'
                              : 'Waiting for approval'),
                    approved: user.hasApprovedVehicle,
                  ),
                  const SizedBox(height: 12),
                  _PermissionCard(
                    enabled: user.canReserve,
                    enabledTitle: 'Ready to reserve',
                    disabledTitle: 'Reservation access locked',
                    enabledText:
                        'Your account and vehicle meet the reservation requirements.',
                    disabledText: user.isAccountVerified
                        ? 'Your account is verified. Add a vehicle in Garage and wait for vehicle approval before booking.'
                        : 'Verify your email and wait for account approval before adding a vehicle and reserving.',
                  ),
                ] else if (user.isParkingOwner) ...[
                  const SizedBox(height: 18),
                  _PermissionCard(
                    enabled: user.canManageParkingSpaces,
                    enabledTitle: 'Parking management active',
                    disabledTitle: 'Parking management locked',
                    enabledText:
                        'Your parking owner account is ready to manage spaces.',
                    disabledText:
                        'Verify your email and wait for administrator approval.',
                  ),
                ] else ...[
                  const SizedBox(height: 18),
                  const _PermissionCard(
                    enabled: true,
                    enabledTitle: 'Administrator access active',
                    disabledTitle: 'Administrator access unavailable',
                    enabledText:
                        'Your account can review E-Parada platform activity.',
                    disabledText: '',
                  ),
                ],
                const SizedBox(height: 20),
                Card(
                  child: ValueListenableBuilder<ThemeMode>(
                    valueListenable: AppTheme.themeNotifier,
                    builder: (context, currentMode, _) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              currentMode == ThemeMode.dark
                                  ? Icons.dark_mode_rounded
                                  : (currentMode == ThemeMode.light
                                      ? Icons.light_mode_rounded
                                      : Icons.brightness_auto_rounded),
                              color: Theme.of(context).colorScheme.primary,
                              size: 24,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Appearance',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: tileTitleColor,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    currentMode == ThemeMode.dark
                                        ? 'Dark Mode'
                                        : (currentMode == ThemeMode.light
                                            ? 'Light Mode'
                                            : 'System Default'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              decoration: BoxDecoration(
                                color: Theme.of(context).brightness == Brightness.dark
                                    ? const Color(0xFF1E293B)
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Theme.of(context).brightness == Brightness.dark
                                      ? const Color(0xFF334155)
                                      : const Color(0xFFCBD5E1),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _ThemeSegmentButton(
                                    icon: Icons.light_mode_outlined,
                                    selectedIcon: Icons.light_mode_rounded,
                                    isSelected: currentMode == ThemeMode.light,
                                    tooltip: 'Light Mode',
                                    onTap: () => AppTheme.setThemeMode(ThemeMode.light),
                                  ),
                                  _ThemeSegmentButton(
                                    icon: Icons.dark_mode_outlined,
                                    selectedIcon: Icons.dark_mode_rounded,
                                    isSelected: currentMode == ThemeMode.dark,
                                    tooltip: 'Dark Mode',
                                    onTap: () => AppTheme.setThemeMode(ThemeMode.dark),
                                  ),
                                  _ThemeSegmentButton(
                                    icon: Icons.brightness_auto_outlined,
                                    selectedIcon: Icons.brightness_auto_rounded,
                                    isSelected: currentMode == ThemeMode.system,
                                    tooltip: 'System Default',
                                    onTap: () => AppTheme.setThemeMode(ThemeMode.system),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: Color(0xFF005CE6),
                    ),
                    title: Text(
                      'GCash Payment Gateway',
                      style: TextStyle(
                        color: tileTitleColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: const Text(
                      'Configure PayMongo API keys, Sandbox/Live modes, and test connection',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => PaymongoSettingsDialog.show(context),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.history_rounded),
                    title: Text(
                      'My Activity & Audit Trail',
                      style: TextStyle(
                        color: tileTitleColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: const Text(
                      'View your chronological history of bookings, payments, and gate scans',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const MyActivityLogScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.assignment_turned_in_outlined),
                    title: Text(
                      user.isParkingOwner
                          ? 'Space Damage & Incident Reports'
                          : 'My Incident & Damage Reports',
                      style: TextStyle(
                        color: tileTitleColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      user.isParkingOwner
                          ? 'Review damage reports for your spaces and issue official owner reports'
                          : 'Track your submitted reports and view owner-issued damage reports',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => IncidentReportsListScreen(
                          isOwnerView: user.isParkingOwner,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.report_problem_outlined),
                    title: Text(
                      'Submit Incident Report',
                      style: TextStyle(
                        color: tileTitleColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: const Text(
                      'Report property damage, spatial mismatch, overcharging, or bugs',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.push(
                       context,
                      MaterialPageRoute(
                        builder: (_) => const IncidentReportScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.download_rounded,
                      color: Color(0xFF16A34A),
                    ),
                    title: Text(
                      'Download Records (CSV / PDF)',
                      style: TextStyle(
                        color: tileTitleColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      user.isAdmin
                          ? 'Export platform PDF/CSV reports, reviews, and audit logs'
                          : (user.isParkingOwner
                              ? 'Export earnings PDF/CSV reports and space reviews'
                              : 'Export your booking history and account activity CSV'),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => ExportRecordsSheet.show(
                      context,
                      role: user.role,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.rate_review_outlined),
                    title: Text(
                      'Rate E-Parada App',
                      style: TextStyle(
                        color: tileTitleColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: const Text(
                      'Share your feedback and rating to improve platform experience',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => AppFeedbackDialog.show(context),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.help_outline_rounded),
                    title: Text(
                      'Help & FAQs',
                      style: TextStyle(
                        color: tileTitleColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: const Text(
                      'Verification, reservations, QR backup, payments, and privacy',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SupportScreen()),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.lock_reset_rounded,
                      color: Color(0xFF173B64),
                    ),
                    title: Text(
                      'Change Password',
                      style: TextStyle(
                        color: tileTitleColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: const Text(
                      'Update your account password and security credentials',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => ChangePasswordDialog.show(context),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.error.withValues(alpha: 0.35),
                    ),
                  ),
                  child: ListTile(
                    leading: Icon(
                      Icons.person_off_rounded,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    title: Text(
                      'Deactivate Account',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    subtitle: const Text(
                      'Disable sign-in access while preserving your booking and safety history',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => DeleteAccountDialog.show(
                      context,
                      userEmail: user.email,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _logout,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Log out'),
                ),
              ],
            ),
          ),
        ),
      );
        },
      ),
    );
  }

  static String _verificationLabel(String status) {
    return switch (status) {
      'approved' => 'Approved',
      'rejected' => 'Rejected - contact E-Parada support',
      _ => 'Pending administrator review',
    };
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.user});

  final AuthUser user;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              child: const Icon(Icons.person, size: 32),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(user.email),
                  const SizedBox(height: 10),
                  Text(
                    '${user.roleLabel} account',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.approved,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String value;
  final bool approved;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final color = approved ? Colors.green : Colors.amber.shade800;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Card(
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: isDark ? AppPalette.powderBlue : null,
          ),
        ),
        subtitle: Text(value),
        trailing: actionLabel == null
            ? Icon(approved ? Icons.check_circle : Icons.schedule, color: color)
            : TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.enabled,
    required this.enabledTitle,
    required this.disabledTitle,
    required this.enabledText,
    required this.disabledText,
  });

  final bool enabled;
  final String enabledTitle;
  final String disabledTitle;
  final String enabledText;
  final String disabledText;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Card(
      child: ListTile(
        leading: Icon(
          enabled ? Icons.check_circle_outline : Icons.info_outline,
        ),
        title: Text(
          enabled ? enabledTitle : disabledTitle,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: isDark ? AppPalette.powderBlue : null,
          ),
        ),
        subtitle: Text(enabled ? enabledText : disabledText),
      ),
    );
  }
}

class _ProfileError extends StatelessWidget {
  const _ProfileError({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

class _ThemeSegmentButton extends StatelessWidget {
  const _ThemeSegmentButton({
    required this.icon,
    required this.selectedIcon,
    required this.isSelected,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final bool isSelected;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = theme.colorScheme.primary;

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark
                    ? primaryColor.withValues(alpha: 0.28)
                    : primaryColor.withValues(alpha: 0.18))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            isSelected ? selectedIcon : icon,
            size: 18,
            color: isSelected
                ? primaryColor
                : (isDark ? Colors.white70 : Colors.black54),
          ),
        ),
      ),
    );
  }
}
