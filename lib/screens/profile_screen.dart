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

  String? _actionNeededMessage(AuthUser user) {
    if (!user.emailVerified) {
      return 'Verify your email address to unlock full account access.';
    }
    if (user.verificationStatus == 'rejected') {
      return 'Account verification was rejected. Contact support for help.';
    }
    if (!user.isAdmin && user.verificationStatus != 'approved') {
      return 'Your account is pending administrator verification.';
    }
    if (user.isDriver && !user.hasApprovedVehicle) {
      return 'Add and verify a vehicle in Garage before reserving a slot.';
    }
    return null;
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
          final theme = Theme.of(context);
          final isDark = theme.brightness == Brightness.dark;
          final colors = theme.colorScheme;
          final actionNotice = _actionNeededMessage(user);

          return RefreshIndicator(
            onRefresh: _refresh,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  children: [
                    // 1. Unified Account & Status Header Card
                    _AccountSummaryCard(
                      user: user,
                      actionNotice: actionNotice,
                      onVerifyEmail: user.emailVerified
                          ? null
                          : () => _openEmailVerification(user.email),
                    ),
                    const SizedBox(height: 18),

                    // 2. Records & Reports Group
                    const _SectionLabel('Records & Reports'),
                    _GroupedSettingsCard(
                      children: [
                        _ProfileActionTile(
                          icon: Icons.download_rounded,
                          iconColor: const Color(0xFF16A34A),
                          title: 'Download Records (CSV / PDF)',
                          onTap: () => ExportRecordsSheet.show(
                            context,
                            role: user.role,
                          ),
                        ),
                        if (!user.isAdmin) ...[
                          _ProfileActionTile(
                            icon: Icons.history_rounded,
                            iconColor: const Color(0xFF2563EB),
                            title: 'Activity & Audit Trail',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const MyActivityLogScreen(),
                              ),
                            ),
                          ),
                          _ProfileActionTile(
                            icon: Icons.report_problem_outlined,
                            iconColor: const Color(0xFFD97706),
                            title: user.isParkingOwner
                                ? 'Space Incident & Damage Reports'
                                : 'Incident & Damage Reports',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => IncidentReportsListScreen(
                                  isOwnerView: user.isParkingOwner,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 3. Preferences Group
                    const _SectionLabel('Preferences'),
                    _GroupedSettingsCard(
                      children: [
                        ValueListenableBuilder<ThemeMode>(
                          valueListenable: AppTheme.themeNotifier,
                          builder: (context, currentMode, _) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  _IconBadge(
                                    icon: currentMode == ThemeMode.dark
                                        ? Icons.dark_mode_rounded
                                        : (currentMode == ThemeMode.light
                                            ? Icons.light_mode_rounded
                                            : Icons.brightness_auto_rounded),
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Appearance',
                                      style: TextStyle(
                                        color: isDark
                                            ? AppPalette.powderBlue
                                            : colors.onSurface,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF1E293B)
                                          : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isDark
                                            ? const Color(0xFF334155)
                                            : const Color(0xFFCBD5E1),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _ThemeSegmentButton(
                                          icon: Icons.light_mode_outlined,
                                          selectedIcon: Icons.light_mode_rounded,
                                          isSelected:
                                              currentMode == ThemeMode.light,
                                          tooltip: 'Light Mode',
                                          onTap: () => AppTheme.setThemeMode(
                                            ThemeMode.light,
                                          ),
                                        ),
                                        _ThemeSegmentButton(
                                          icon: Icons.dark_mode_outlined,
                                          selectedIcon: Icons.dark_mode_rounded,
                                          isSelected:
                                              currentMode == ThemeMode.dark,
                                          tooltip: 'Dark Mode',
                                          onTap: () => AppTheme.setThemeMode(
                                            ThemeMode.dark,
                                          ),
                                        ),
                                        _ThemeSegmentButton(
                                          icon: Icons.brightness_auto_outlined,
                                          selectedIcon:
                                              Icons.brightness_auto_rounded,
                                          isSelected:
                                              currentMode == ThemeMode.system,
                                          tooltip: 'System Default',
                                          onTap: () => AppTheme.setThemeMode(
                                            ThemeMode.system,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        if (user.isAdmin)
                          _ProfileActionTile(
                            icon: Icons.account_balance_wallet_outlined,
                            iconColor: const Color(0xFF005CE6),
                            title: 'GCash Payment Gateway',
                            onTap: () => PaymongoSettingsDialog.show(context),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 4. Support Group
                    const _SectionLabel('Support'),
                    _GroupedSettingsCard(
                      children: [
                        _ProfileActionTile(
                          icon: Icons.help_outline_rounded,
                          iconColor: const Color(0xFF0891B2),
                          title: 'Help & FAQs',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const SupportScreen(),
                            ),
                          ),
                        ),
                        _ProfileActionTile(
                          icon: Icons.rate_review_outlined,
                          iconColor: const Color(0xFF7C3AED),
                          title: 'Rate E-Parada App',
                          onTap: () => AppFeedbackDialog.show(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 5. Account & Security Group
                    const _SectionLabel('Account & Security'),
                    _GroupedSettingsCard(
                      children: [
                        _ProfileActionTile(
                          icon: Icons.lock_reset_rounded,
                          iconColor: const Color(0xFF173B64),
                          title: 'Change Password',
                          onTap: () => ChangePasswordDialog.show(context),
                        ),
                        _ProfileActionTile(
                          icon: Icons.person_off_rounded,
                          iconColor: colors.error,
                          title: 'Deactivate Account',
                          titleColor: colors.error,
                          onTap: () => DeleteAccountDialog.show(
                            context,
                            userEmail: user.email,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 6. Clean Log Out Button
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _logout,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.logout_rounded, size: 19),
                        label: const Text(
                          'Log out',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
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
}

class _AccountSummaryCard extends StatelessWidget {
  const _AccountSummaryCard({
    required this.user,
    required this.actionNotice,
    this.onVerifyEmail,
  });

  final AuthUser user;
  final String? actionNotice;
  final VoidCallback? onVerifyEmail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isApproved = user.isAdmin || user.verificationStatus == 'approved';
    final isRejected = user.verificationStatus == 'rejected';

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  child: Text(
                    user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            user.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(
                                alpha: isDark ? 0.22 : 0.10,
                              ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              user.roleLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: isDark
                                    ? AppPalette.powderBlue
                                    : colors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        user.email,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _CompactStatusPill(
                  icon: user.emailVerified
                      ? Icons.check_circle_rounded
                      : Icons.mark_email_unread_outlined,
                  label: user.emailVerified ? 'Email Verified' : 'Verify Email',
                  color: user.emailVerified
                      ? const Color(0xFF16A34A)
                      : const Color(0xFFD97706),
                  onTap: onVerifyEmail,
                ),
                _CompactStatusPill(
                  icon: isApproved
                      ? Icons.verified_user_rounded
                      : (isRejected
                          ? Icons.cancel_rounded
                          : Icons.schedule_rounded),
                  label: isApproved
                      ? 'Account Verified'
                      : (isRejected ? 'Rejected' : 'Pending Review'),
                  color: isApproved
                      ? const Color(0xFF16A34A)
                      : (isRejected
                          ? const Color(0xFFDC2626)
                          : const Color(0xFFD97706)),
                ),
                if (user.isDriver)
                  _CompactStatusPill(
                    icon: user.hasApprovedVehicle
                        ? Icons.directions_car_rounded
                        : Icons.directions_car_outlined,
                    label: user.hasApprovedVehicle
                        ? 'Vehicle Ready'
                        : 'No Approved Vehicle',
                    color: user.hasApprovedVehicle
                        ? const Color(0xFF16A34A)
                        : const Color(0xFFD97706),
                  ),
              ],
            ),
            if (actionNotice != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFD97706).withValues(
                    alpha: isDark ? 0.16 : 0.10,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFD97706).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: Color(0xFFD97706),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        actionNotice!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFFFDE68A)
                              : const Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CompactStatusPill extends StatelessWidget {
  const _CompactStatusPill({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return pill;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: pill,
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _GroupedSettingsCard extends StatelessWidget {
  const _GroupedSettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final divided = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      divided.add(children[i]);
      if (i < children.length - 1) {
        divided.add(
          Divider(
            height: 1,
            indent: 56,
            endIndent: 14,
            color: colors.outlineVariant.withValues(alpha: 0.55),
          ),
        );
      }
    }

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: divided,
      ),
    );
  }
}

class _ProfileActionTile extends StatelessWidget {
  const _ProfileActionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.onTap,
    this.titleColor,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final VoidCallback onTap;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final effectiveTitleColor = titleColor ??
        (isDark ? AppPalette.powderBlue : theme.colorScheme.onSurface);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _IconBadge(icon: icon, color: iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: effectiveTitleColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.20 : 0.11),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 19, color: color),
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
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark
                    ? primaryColor.withValues(alpha: 0.28)
                    : primaryColor.withValues(alpha: 0.18))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            isSelected ? selectedIcon : icon,
            size: 17,
            color: isSelected
                ? primaryColor
                : (isDark ? Colors.white70 : Colors.black54),
          ),
        ),
      ),
    );
  }
}
