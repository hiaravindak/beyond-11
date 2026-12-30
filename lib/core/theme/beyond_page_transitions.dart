import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Subtle, editorial horizontal slide + slight fade transition for BEYOND 11.
///
/// Preserves native Android predictive back gestures and avoids bouncing or
/// excessive motion.
class BeyondPageTransitionsBuilder extends PageTransitionsBuilder {
  const BeyondPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    final slideIn = Tween<Offset>(
      begin: const Offset(0.14, 0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );

    final fadeIn = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.0, 0.85, curve: Curves.easeOut),
      reverseCurve: Curves.easeIn,
    );

    final secondarySlide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-0.05, 0),
    ).animate(
      CurvedAnimation(
        parent: secondaryAnimation,
        curve: Curves.easeOutCubic,
      ),
    );

    return SlideTransition(
      position: secondarySlide,
      child: SlideTransition(
        position: slideIn,
        child: FadeTransition(
          opacity: fadeIn,
          child: child,
        ),
      ),
    );
  }
}

/// Builds a [CustomTransitionPage] for [GoRouter] using the same horizontal
/// slide + slight fade editorial transition.
CustomTransitionPage<T> buildBeyondTransitionPage<T>({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<T>(
    key: key,
    child: child,
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, pageChild) {
      final slide = Tween<Offset>(
        begin: const Offset(0.12, 0),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ),
      );
      final fade = CurvedAnimation(
        parent: animation,
        curve: const Interval(0.0, 0.85, curve: Curves.easeOut),
      );
      return SlideTransition(
        position: slide,
        child: FadeTransition(
          opacity: fade,
          child: pageChild,
        ),
      );
    },
  );
}
