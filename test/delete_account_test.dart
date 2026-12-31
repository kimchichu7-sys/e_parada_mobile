import 'package:e_parada_mobile/services/auth_service.dart';
import 'package:e_parada_mobile/widgets/delete_account_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'fake-sample-token-12345',
      'user_id': 99,
      'user_name': 'Test User',
      'user_email': 'testuser@example.com',
      'user_role': 'driver',
    });
  });

  testWidgets(
      'DeleteAccountDialog renders soft-deactivation notice, password field, and DEACTIVATE confirmation input',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => DeleteAccountDialog.show(
                context,
                userEmail: 'testuser@example.com',
              ),
              child: const Text('Open Dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Dialog'));
    await tester.pumpAndSettle();

    expect(find.text('Deactivate Account'), findsNWidgets(2));
    expect(
      find.text('Notice: Account will be marked Inactive'),
      findsOneWidget,
    );
    expect(find.text('Account: testuser@example.com'), findsOneWidget);
    expect(find.text('Enter your current password'), findsOneWidget);
    expect(
      find.text('Type DEACTIVATE below to confirm disabling your account:'),
      findsOneWidget,
    );

    // Deactivate button should initially be disabled until DEACTIVATE (or DELETE) is entered
    final deactivateButtonFinder = find.byType(FilledButton);
    expect(deactivateButtonFinder, findsOneWidget);
    final FilledButton buttonWidget = tester.widget(deactivateButtonFinder);
    expect(buttonWidget.onPressed, isNull);

    // Enter confirmation text
    await tester.enterText(find.byType(TextField).last, 'DEACTIVATE');
    await tester.pumpAndSettle();

    final FilledButton activeDeactivateButton =
        tester.widget(deactivateButtonFinder);
    expect(activeDeactivateButton.onPressed, isNotNull);

    // Test Cancel button
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Notice: Account will be marked Inactive'), findsNothing);
  });

  test('AuthService.clearSession removes all auth and cached user keys',
      () async {
    expect(await AuthService.isLoggedIn(), isTrue);
    expect(await AuthService.authToken(), equals('fake-sample-token-12345'));

    await AuthService.clearSession();

    expect(await AuthService.isLoggedIn(), isFalse);
    expect(await AuthService.authToken(), isNull);
  });
}
