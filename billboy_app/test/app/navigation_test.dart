import 'dart:io';

import 'package:billboy/core/errors/failures.dart';
import 'package:billboy/core/router/app_router.dart';
import 'package:billboy/core/utils/either.dart';
import 'package:billboy/domain/repositories/auth_repository.dart';
import 'package:billboy/presentation/blocs/auth/auth_bloc.dart';
import 'package:billboy/presentation/blocs/auth/auth_event.dart';
import 'package:billboy/presentation/pages/auth/login_page.dart';
import 'package:billboy/presentation/pages/legal/legal_page.dart';
import 'package:billboy/presentation/pages/settings/delete_account_dialog.dart';
import 'package:billboy/presentation/pages/subscription/subscription_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _AuthRepository extends Mock implements AuthRepository {}

void main() {
  late _AuthRepository repository;

  setUp(() {
    repository = _AuthRepository();
    when(
      repository.getCurrentUser,
    ).thenAnswer((_) async => const Right(null));
  });

  Future<AuthBloc> openLogin(WidgetTester tester) async {
    // Wider than a phone: the test font is about twice as wide as the real one.
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final bloc = AuthBloc(repository)..add(AuthCheckStatusEvent());
    final router = AppRouter.router(bloc);
    addTearDown(bloc.close);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider.value(
        value: bloc,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    return bloc;
  }

  testWidgets('a failed sign-in shows the reason and stays on login', (
    tester,
  ) async {
    when(
      () => repository.signIn(
        email: any(named: 'email'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) async => Left(AuthFailure('Incorrect password')));
    final bloc = await openLogin(tester);

    bloc.add(const AuthSignInEvent(email: 'a@b.c', password: 'nope'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('Incorrect password'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('forgot password sends the reset email', (tester) async {
    when(
      () => repository.sendPasswordResetEmail('a@b.c'),
    ).thenAnswer((_) async => const Right(null));
    await openLogin(tester);

    await tester.tap(find.text('Forgot Password?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'a@b.c');
    await tester.tap(find.text('Send Reset Link'));
    await tester.pumpAndSettle();

    verify(() => repository.sendPasswordResetEmail('a@b.c')).called(1);
  });

  testWidgets('delete account needs a password first', (tester) async {
    String? confirmed;
    await tester.pumpWidget(
      MaterialApp(
        home: DeleteAccountDialog(
          askForPassword: true,
          onConfirm: (p) => confirmed = p,
        ),
      ),
    );
    final button = find.widgetWithText(ElevatedButton, 'Delete My Account');
    expect(tester.widget<ElevatedButton>(button).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'secret');
    await tester.pump();
    await tester.tap(button);
    expect(confirmed, 'secret');
  });

  testWidgets('nobody can subscribe while purchases are off', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SubscriptionPage()));
    await tester.pumpAndSettle();

    expect(find.text('Subscribe'), findsNothing);
    expect(find.textContaining('coming soon'), findsWidgets);
  });

  for (final document in LegalDocument.values) {
    testWidgets('${document.title} page shows its text', (tester) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(home: LegalPage(document: document)),
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(find.byType(ListView), findsOneWidget);
      expect(find.textContaining('##'), findsNothing);
    });
  }

  test('the public policy pages match the ones in the app', () {
    for (final name in ['privacy-policy.md', 'terms-of-service.md']) {
      expect(
        File('../docs/$name').readAsStringSync(),
        File('assets/legal/$name').readAsStringSync(),
      );
    }
  });
}
