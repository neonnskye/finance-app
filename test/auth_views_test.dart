import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/auth_repository.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/auth/view_models/auth_view_model.dart';
import 'package:finance_app/ui/features/auth/views/login_view.dart';
import 'package:finance_app/ui/features/auth/views/signup_view.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: child,
  );
}

void main() {
  testWidgets(
    'LoginView validates inputs, toggles password visibility, and submits',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      String? submittedEmail;
      String? submittedPassword;
      bool? submittedRememberMe;

      await tester.pumpWidget(
        _wrap(
          LoginView(
            onSignIn:
                ({
                  required String email,
                  required String password,
                  required bool rememberMe,
                }) async {
                  submittedEmail = email;
                  submittedPassword = password;
                  submittedRememberMe = rememberMe;
                },
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.text('Sign in to manage your finances'), findsOneWidget);
      expect(find.text('Remember me'), findsOneWidget);
      expect(find.text('Forgot Password?'), findsOneWidget);
      expect(find.text('or continue with'), findsOneWidget);

      // Submitting empty form shows validation error.
      await tester.tap(find.text('Sign In'));
      await tester.pump();
      expect(find.text('Please enter a valid email address.'), findsOneWidget);

      // Entering a valid email displays the valid checkmark badge.
      await tester.enterText(
        find.byType(TextField).at(0),
        'kavinda.perera@email.lk',
      );
      await tester.pump();
      expect(find.byIcon(Icons.check_rounded), findsWidgets);

      // Enter password and toggle visibility.
      await tester.enterText(find.byType(TextField).at(1), 'SecurePass123');
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(find.byTooltip('Hide password'), findsOneWidget);

      // Submit valid credentials.
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      expect(submittedEmail, 'kavinda.perera@email.lk');
      expect(submittedPassword, 'SecurePass123');
      expect(submittedRememberMe, isTrue);
    },
  );

  testWidgets(
    'SignUpView shows password strength, validates terms, and submits',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      String? submittedName;
      String? submittedEmail;
      String? submittedPhone;

      await tester.pumpWidget(
        _wrap(
          SignUpView(
            onSignUp:
                ({
                  required String fullName,
                  required String email,
                  required String phoneNumber,
                  required String password,
                }) async {
                  submittedName = fullName;
                  submittedEmail = email;
                  submittedPhone = phoneNumber;
                },
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Create Account'), findsNWidgets(2));
      expect(find.text('FULL NAME'), findsOneWidget);
      expect(find.text('EMAIL ADDRESS'), findsOneWidget);
      expect(find.text('MOBILE NUMBER (FOR OTP & ALERTS)'), findsOneWidget);
      expect(find.text('CREATE PASSWORD'), findsOneWidget);
      expect(find.text('+94 🇱🇰'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), 'Kavinda Perera');
      await tester.enterText(
        find.byType(TextField).at(1),
        'kavinda.perera@email.lk',
      );
      await tester.enterText(find.byType(TextField).at(2), '77 458 9210');

      // Weak password first.
      await tester.enterText(find.byType(TextField).at(3), 'abc');
      await tester.pump();
      expect(find.text('Weak password'), findsOneWidget);

      // Strong password updates meter.
      await tester.enterText(find.byType(TextField).at(3), 'StrongPass123');
      await tester.pump();
      expect(find.text('Strong password ✓'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.widgetWithText(FilledButton, 'Create Account'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create Account'));
      await tester.pumpAndSettle();

      expect(submittedName, 'Kavinda Perera');
      expect(submittedEmail, 'kavinda.perera@email.lk');
      expect(submittedPhone, '+94 77 458 9210');
    },
  );

  test('AuthViewModel signs up, signs out, signs back in, and syncs ProfileViewModel', () async {
    final InMemoryAuthRepository repository = InMemoryAuthRepository();
    final AuthViewModel authViewModel = AuthViewModel(
      authRepository: repository,
    );
    final ProfileViewModel profileViewModel = ProfileViewModel(
      authViewModel: authViewModel,
    );
    addTearDown(() {
      profileViewModel.dispose();
      authViewModel.dispose();
      repository.dispose();
    });

    await authViewModel.initialize();
    expect(authViewModel.isInitializing, isFalse);
    expect(authViewModel.isAuthenticated, isFalse);

    await authViewModel.signUp(
      fullName: 'Nimali Fernando',
      email: 'nimali@email.lk',
      phoneNumber: '+94 77 123 4567',
      password: 'Password123',
    );
    expect(authViewModel.isAuthenticated, isTrue);
    expect(profileViewModel.userName, 'Nimali Fernando');
    expect(profileViewModel.userEmail, 'nimali@email.lk');

    await authViewModel.signOut();
    expect(authViewModel.isAuthenticated, isFalse);

    await expectLater(
      () => authViewModel.signIn(
        email: 'nimali@email.lk',
        password: 'wrong-password',
      ),
      throwsA(isA<AuthFailure>()),
    );

    await authViewModel.signIn(
      email: 'nimali@email.lk',
      password: 'Password123',
    );
    expect(authViewModel.isAuthenticated, isTrue);
    expect(authViewModel.currentUser?.fullName, 'Nimali Fernando');

    await authViewModel.signOut();
    await authViewModel.signInWithGoogle();
    await Future<void>.delayed(Duration.zero);
    expect(authViewModel.isAuthenticated, isTrue);
    expect(authViewModel.currentUser?.email, 'google.user@gmail.com');
  });
}
