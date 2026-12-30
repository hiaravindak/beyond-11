import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Material 3 adaptive window-size breakpoints for BEYOND 11.
abstract final class AppBreakpoints {
  static const double compactMax = 600;
  static const double mediumMax = 840;

  static bool isCompact(double width) => width < compactMax;
  static bool isMedium(double width) =>
      width >= compactMax && width < mediumMax;
  static bool isExpanded(double width) => width >= mediumMax;

  static bool useNavigationRail(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= compactMax;
}

/// Constrains page content to a comfortable reading/operating width on tablets
/// and desktops while remaining full-width on Android phones.
///
/// By default, respects bottom and horizontal safe-area insets (Android
/// three-button navigation bar, gesture handle, iOS Home Indicator, and
/// landscape cutouts) while leaving top inset handling to [AppBar] when
/// [includeTopSafeArea] is false. Set [applySafeArea] to false when embedded
/// inside a parent shell that already provides [NavigationBar] / [SafeArea].
class ResponsiveContent extends StatelessWidget {
  const ResponsiveContent({
    super.key,
    required this.child,
    this.maxWidth = 820,
    this.padding,
    this.applySafeArea = true,
    this.includeTopSafeArea = false,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;
  final bool applySafeArea;
  final bool includeTopSafeArea;

  @override
  Widget build(BuildContext context) {
    final content = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: padding != null
            ? Padding(padding: padding!, child: child)
            : child,
      ),
    );
    if (!applySafeArea) return content;
    return SafeArea(
      top: includeTopSafeArea,
      child: content,
    );
  }
}

/// Clean grouped surface with 1px hairline dividers between rows,
/// avoiding repetitive stacked rounded cards.
class EditorialSurfaceGroup extends StatelessWidget {
  const EditorialSurfaceGroup({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final surfaceColor =
        isDark ? AppColors.darkSurface : AppColors.lightSurface;

    return Material(
      color: surfaceColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: borderColor),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}
