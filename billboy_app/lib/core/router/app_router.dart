import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../domain/entities/bill_entity.dart';
import '../../presentation/blocs/auth/auth_bloc.dart';
import '../../presentation/blocs/auth/auth_state.dart';
import '../../presentation/pages/analytics/analytics_page.dart';
import '../../presentation/pages/auth/forgot_password_page.dart';
import '../../presentation/pages/auth/login_page.dart';
import '../../presentation/pages/auth/signup_page.dart';
import '../../presentation/pages/bill_capture/bill_capture_page.dart';
import '../../presentation/pages/bill_capture/bill_form_page.dart';
import '../../presentation/pages/bill_detail/bill_detail_page.dart';
import '../../presentation/pages/dashboard/dashboard_page.dart';
import '../../presentation/pages/legal/legal_page.dart';
import '../../presentation/pages/main_shell.dart';
import '../../presentation/pages/notifications/notifications_page.dart';
import '../../presentation/pages/search/search_page.dart';
import '../../presentation/pages/settings/settings_page.dart';
import '../../presentation/pages/splash/splash_page.dart';
import '../../presentation/pages/subscription/subscription_page.dart';
import '../../presentation/pages/warranty/warranty_page.dart';

class AppRouter {
  static GoRouter router(AuthBloc authBloc) {
    return GoRouter(
      initialLocation: '/splash',
      refreshListenable: _AuthRefresh(authBloc.stream),
      redirect: (context, state) {
        final authState = authBloc.state;
        final isSplash = state.fullPath == '/splash';
        final isAuthRoute = state.fullPath?.startsWith('/auth') ?? false;

        if (isSplash) return null;
        final isPublic = isAuthRoute || state.fullPath == '/legal/:doc';
        // Loading and error states are transient: stay on the current page.
        if (authState is AuthUnauthenticatedState && !isPublic) {
          return '/auth/login';
        }
        if (authState is AuthAuthenticatedState && isAuthRoute) return '/home';
        return null;
      },
      routes: [
        GoRoute(
          path: '/splash',
          builder: (_, __) => const SplashPage(),
        ),

        // Auth routes
        GoRoute(
          path: '/auth/login',
          builder: (_, __) => const LoginPage(),
        ),
        GoRoute(
          path: '/auth/signup',
          builder: (_, __) => const SignUpPage(),
        ),
        GoRoute(
          path: '/auth/forgot-password',
          builder: (_, __) => const ForgotPasswordPage(),
        ),

        // Main shell with bottom nav
        ShellRoute(
          builder: (context, state, child) => MainShell(child: child),
          routes: [
            GoRoute(
              path: '/home',
              builder: (_, __) => const DashboardPage(),
            ),
            GoRoute(
              path: '/analytics',
              builder: (_, __) => const AnalyticsPage(),
            ),
            GoRoute(
              path: '/warranty',
              builder: (_, __) => const WarrantyPage(),
            ),
            GoRoute(
              path: '/search',
              builder: (_, __) => const SearchPage(),
            ),
            GoRoute(
              path: '/settings',
              builder: (_, __) => const SettingsPage(),
            ),
          ],
        ),

        // Bill routes (full screen)
        GoRoute(
          path: '/bill/capture',
          builder: (_, __) => const BillCapturePage(),
        ),
        GoRoute(
          path: '/bill/form',
          builder: (context, state) {
            final extra = state.extra;
            if (extra is OcrExtractedData) {
              return BillFormPage(ocrData: extra);
            }
            if (extra is BillEntity) {
              return BillFormPage(existingBill: extra);
            }
            return const BillFormPage();
          },
        ),
        GoRoute(
          path: '/bill/:id',
          builder: (context, state) {
            final bill = state.extra as BillEntity?;
            if (bill != null) return BillDetailPage(bill: bill);
            return const Scaffold(
                body: Center(child: CircularProgressIndicator()));
          },
        ),

        GoRoute(
          path: '/legal/:doc',
          builder: (_, state) => LegalPage(
            document: LegalDocument.values.byName(state.pathParameters['doc']!),
          ),
        ),
        GoRoute(
          path: '/notifications',
          builder: (_, __) => const NotificationsPage(),
        ),
        GoRoute(
          path: '/subscription',
          builder: (context, state) {
            final isLimitReached = state.extra as bool? ?? false;
            return SubscriptionPage(isLimitReached: isLimitReached);
          },
        ),
      ],
    );
  }
}

/// Re-runs the router's redirect whenever the auth state changes.
class _AuthRefresh extends ChangeNotifier {
  late final StreamSubscription<AuthState> _subscription;

  _AuthRefresh(Stream<AuthState> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
