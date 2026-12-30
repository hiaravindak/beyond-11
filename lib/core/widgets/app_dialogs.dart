import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/presentation/providers/auth_providers.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

bool _isLogoutDialogOpen = false;
bool _isSigningOut = false;

/// Editorial BEYOND 11 confirmation dialog styled with Midnight Navy and
/// Championship Gold.
Future<bool> showBeyondConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String cancelLabel,
  required String confirmLabel,
  IconData icon = Icons.help_outline_rounded,
  bool isDestructive = false,
}) async {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final accent = isDestructive ? AppColors.error : AppColors.goldPrimary;

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => AlertDialog(
      backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        side: BorderSide(
          color: AppColors.goldPrimary.withValues(alpha: 0.35),
        ),
      ),
      titlePadding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      contentPadding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md,
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.navyPrimary,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(
                color: AppColors.goldPrimary.withValues(alpha: 0.6),
              ),
            ),
            child: Icon(icon, size: 20, color: AppColors.goldBright),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontSize: 22,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: isDark
              ? AppColors.darkTextSecondary
              : AppColors.lightTextSecondary,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          style: TextButton.styleFrom(
            minimumSize: const Size(84, 44),
            foregroundColor:
                isDark ? AppColors.darkTextPrimary : AppColors.navyPrimary,
          ),
          child: Text(cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: FilledButton.styleFrom(
            minimumSize: const Size(96, 44),
            backgroundColor: isDestructive ? accent : AppColors.navyPrimary,
            foregroundColor: Colors.white,
            side: isDestructive
                ? null
                : const BorderSide(color: AppColors.goldPrimary, width: 1.2),
          ),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );

  return result ?? false;
}

/// Shows the BEYOND 11 logout confirmation dialog and, if confirmed, signs out
/// via [AuthController] while preventing duplicate requests and clearing stale
/// pushed routes.
Future<void> confirmAndSignOut(BuildContext context, WidgetRef ref) async {
  if (_isLogoutDialogOpen || _isSigningOut) return;

  _isLogoutDialogOpen = true;
  bool confirmed = false;
  try {
    confirmed = await showBeyondConfirmDialog(
      context,
      title: 'Logout?',
      message: 'Are you sure you want to log out of BEYOND 11?',
      cancelLabel: 'Cancel',
      confirmLabel: 'Logout',
      icon: Icons.logout_rounded,
    );
  } finally {
    _isLogoutDialogOpen = false;
  }

  if (!confirmed || !context.mounted) return;

  // Pop any pushed child routes before signOut() triggers GoRouter redirect
  // so no InheritedWidget dependents remain attached during route disposal.
  Navigator.of(context).popUntil((r) => r.isFirst);

  _isSigningOut = true;
  try {
    await ref.read(authControllerProvider.notifier).signOut();
  } finally {
    _isSigningOut = false;
  }
}

/// Wraps a root dashboard screen to intercept Android system back gestures
/// only when there is no previous route to pop, showing an exit confirmation
/// dialog and preventing duplicate dialogs.
class DashboardBackScope extends StatefulWidget {
  const DashboardBackScope({
    super.key,
    required this.child,
    this.onExitApp,
  });

  final Widget child;

  /// Optional override for testing exit confirmation without terminating the
  /// test process. Defaults to [SystemNavigator.pop].
  final Future<void> Function()? onExitApp;

  @override
  State<DashboardBackScope> createState() => _DashboardBackScopeState();
}

class _DashboardBackScopeState extends State<DashboardBackScope> {
  bool _isExitDialogOpen = false;

  Future<void> _handleBackPressed() async {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }

    if (_isExitDialogOpen) return;
    _isExitDialogOpen = true;

    bool shouldExit = false;
    try {
      shouldExit = await showBeyondConfirmDialog(
        context,
        title: 'Exit BEYOND 11?',
        message: 'Are you sure you want to exit the app?',
        cancelLabel: 'Cancel',
        confirmLabel: 'Exit App',
        icon: Icons.exit_to_app_rounded,
      );
    } finally {
      if (mounted) {
        _isExitDialogOpen = false;
      }
    }

    if (!shouldExit || !mounted) return;

    if (widget.onExitApp != null) {
      await widget.onExitApp!();
    } else {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBackPressed();
      },
      child: widget.child,
    );
  }
}

/// Standard Android double-back-to-exit wrapper for root screens like LoginScreen.
///
/// First back press shows a subtle "Press back again to exit" prompt;
/// a second press within [window] (default 2 seconds) exits the app.
class DoubleBackExitScope extends StatefulWidget {
  const DoubleBackExitScope({
    super.key,
    required this.child,
    this.window = const Duration(seconds: 2),
    this.onBeforeExit,
    this.onExitApp,
  });

  final Widget child;
  final Duration window;

  /// Optional callback returning `true` if an internal step (e.g., returning
  /// from password entry to player selector) handled the back press.
  final bool Function()? onBeforeExit;
  final Future<void> Function()? onExitApp;

  @override
  State<DoubleBackExitScope> createState() => _DoubleBackExitScopeState();
}

class _DoubleBackExitScopeState extends State<DoubleBackExitScope> {
  DateTime? _lastBackPressAt;

  Future<void> _handleBack() async {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }

    if (widget.onBeforeExit?.call() ?? false) {
      _lastBackPressAt = null;
      return;
    }

    final now = DateTime.now();
    if (_lastBackPressAt != null &&
        now.difference(_lastBackPressAt!) <= widget.window) {
      _lastBackPressAt = null;
      if (widget.onExitApp != null) {
        await widget.onExitApp!();
      } else {
        await SystemNavigator.pop();
      }
      return;
    }

    _lastBackPressAt = now;
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Press back again to exit'),
          duration: widget.window,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBack();
      },
      child: widget.child,
    );
  }
}
