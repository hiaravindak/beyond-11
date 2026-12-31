import 'dart:async';

import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/auth/data/auth_repository.dart';
import 'package:beyond_11/features/auth/domain/app_user.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/auth/presentation/screens/login_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockAuthRepository mockRepo;

  setUp(() {
    mockRepo = MockAuthRepository();
    when(() => mockRepo.authStateChanges())
        .thenAnswer((_) => Stream<AppUser?>.value(null));
  });

  Widget buildSubject() {
    return ProviderScope(
      overrides: [
        supabaseReadyProvider.overrideWithValue(true),
        authRepositoryProvider.overrideWithValue(mockRepo),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const LoginScreen(),
      ),
    );
  }

  testWidgets('displays BEYOND 11 branding and triggers Google OAuth sign-in',
      (tester) async {
    when(() => mockRepo.signInWithGoogle()).thenAnswer((_) async => true);

    await tester.pumpWidget(buildSubject());
    await tester.pumpAndSettle();

    expect(find.text('BEYOND 11'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    verify(() => mockRepo.signInWithGoogle()).called(1);
  });

  testWidgets('shows error banner when Google sign-in fails or is cancelled',
      (tester) async {
    when(() => mockRepo.signInWithGoogle()).thenThrow(
      const AuthFailure(
        'Google Sign-In was cancelled or failed. Please try again.',
      ),
    );

    await tester.pumpWidget(buildSubject());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(
      find.text('Google Sign-In was cancelled or failed. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('allows dismissing persistent auth error and retrying sign-in',
      (tester) async {
    var attempts = 0;
    when(() => mockRepo.signInWithGoogle()).thenAnswer((_) async {
      attempts++;
      if (attempts == 1) {
        throw const AuthFailure(
          'This Google account is not authorized for BEYOND 11. Please contact the Super Admin.',
        );
      }
      return true;
    });

    await tester.pumpWidget(buildSubject());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'This Google account is not authorized for BEYOND 11. Please contact the Super Admin.',
      ),
      findsOneWidget,
    );
    expect(find.text('Dismiss'), findsOneWidget);

    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'This Google account is not authorized for BEYOND 11. Please contact the Super Admin.',
      ),
      findsNothing,
    );

    // Retry succeeds and triggers a second call.
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    verify(() => mockRepo.signInWithGoogle()).called(2);
  });

  testWidgets('prevents repeated signInWithGoogle calls while a request is running',
      (tester) async {
    final completer = Completer<bool>();
    when(() => mockRepo.signInWithGoogle()).thenAnswer((_) => completer.future);

    await tester.pumpWidget(buildSubject());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue with Google'));
    await tester.pump();

    expect(find.text('Opening Google Sign-In...'), findsOneWidget);
    // Tapping the disabled button while loading must not start a second request.
    await tester.tap(find.text('Opening Google Sign-In...'));
    await tester.pump();

    verify(() => mockRepo.signInWithGoogle()).called(1);

    completer.complete(true);
    await tester.pumpAndSettle();
  });
}
