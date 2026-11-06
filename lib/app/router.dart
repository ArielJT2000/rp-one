import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/app_page.dart';
import '../core/widgets/responsive_shell.dart';
import '../features/authentication/presentation/pages/login_page.dart';
import '../features/authentication/presentation/pages/recovery_page.dart';
import '../features/authentication/presentation/providers/auth_providers.dart';
import '../features/businesses/presentation/pages/businesses_page.dart';
import '../features/dashboard/presentation/pages/dashboard_page.dart';
import '../features/dashboard/presentation/pages/edit_expense_page.dart';
import '../features/dashboard/presentation/pages/edit_income_page.dart';
import '../features/dashboard/presentation/pages/income_entry_page.dart';
import '../features/dashboard/presentation/pages/modify_entries_page.dart';
import '../features/dashboard/presentation/pages/receipt_upload_page.dart';
import '../features/dashboard/presentation/pages/settle_collection_page.dart';
import '../features/dashboard/presentation/pages/settle_payable_page.dart';
import '../features/inventory/presentation/pages/inventory_detail_page.dart';
import '../features/inventory/presentation/pages/inventory_page.dart';
import '../features/receipts/presentation/pages/receipt_detail_page.dart';
import '../features/receipts/presentation/pages/receipts_list_page.dart';
import '../features/settings/presentation/pages/settings_page.dart';
import '../features/users/presentation/pages/users_page.dart';

final _rootKey = GlobalKey<NavigatorState>();

final goRouterProvider = Provider<GoRouter>((ref) {
  final authRefresh = ValueNotifier<int>(0);

  ref.listen(authStateProvider, (_, __) {
    authRefresh.value++;
  });

  ref.onDispose(authRefresh.dispose);

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/dashboard',
    refreshListenable: authRefresh,
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      final loggingIn =
          state.matchedLocation == '/login' ||
          state.matchedLocation == '/recovery';

      if (auth.isLoading) {
        return loggingIn ? null : '/login';
      }

      final user = auth.asData?.value;
      final signedIn = user != null;

      if (!signedIn && !loggingIn) return '/login';
      if (signedIn && loggingIn) return '/dashboard';

      // Unificar gasto + comprobante: /registro → formulario real.
      if (state.matchedLocation == '/registro') {
        return '/comprobante';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) =>
            fadeSlidePage(key: state.pageKey, child: const LoginPage()),
      ),
      GoRoute(
        path: '/recovery',
        pageBuilder: (context, state) =>
            fadeSlidePage(key: state.pageKey, child: const RecoveryPage()),
      ),
      GoRoute(
        path: '/ingreso',
        pageBuilder: (context, state) => cupertinoPushPage(
          key: state.pageKey,
          child: const IncomeEntryPage(),
        ),
      ),
      GoRoute(
        path: '/comprobante',
        pageBuilder: (context, state) => cupertinoPushPage(
          key: state.pageKey,
          child: const ReceiptUploadPage(),
        ),
      ),
      GoRoute(
        path: '/modificar-datos',
        pageBuilder: (context, state) => cupertinoPushPage(
          key: state.pageKey,
          child: const ModifyEntriesPage(),
        ),
      ),
      GoRoute(
        path: '/modificar-ingreso/:id',
        pageBuilder: (context, state) => cupertinoPushPage(
          key: state.pageKey,
          child: EditIncomePage(incomeId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/modificar-gasto/:id',
        pageBuilder: (context, state) => cupertinoPushPage(
          key: state.pageKey,
          child: EditExpensePage(receiptId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/saldar-cobro',
        pageBuilder: (context, state) => cupertinoPushPage(
          key: state.pageKey,
          child: SettleCollectionPage(
            preselectedIncomeId: state.uri.queryParameters['id'],
          ),
        ),
      ),
      GoRoute(
        path: '/saldar-por-pagar',
        pageBuilder: (context, state) => cupertinoPushPage(
          key: state.pageKey,
          child: SettlePayablePage(
            preselectedReceiptId: state.uri.queryParameters['id'],
          ),
        ),
      ),
      ShellRoute(
        builder: (context, state, child) => ResponsiveShell(child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const DashboardPage(),
            ),
          ),
          GoRoute(
            path: '/inventario',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const InventoryPage(),
            ),
          ),
          GoRoute(
            path: '/users',
            pageBuilder: (context, state) =>
                NoTransitionPage(key: state.pageKey, child: const UsersPage()),
          ),
          GoRoute(
            path: '/businesses',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const BusinessesPage(),
            ),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const SettingsPage(),
            ),
          ),
        ],
      ),
      // Fuera del shell: swipe desde el borde (iOS) para volver al panel.
      GoRoute(
        path: '/comprobantes',
        pageBuilder: (context, state) => cupertinoPushPage(
          key: state.pageKey,
          child: const ReceiptsListPage(),
        ),
      ),
      GoRoute(
        path: '/comprobantes/:id',
        pageBuilder: (context, state) => cupertinoPushPage(
          key: state.pageKey,
          child: ReceiptDetailPage(receiptId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/inventario/:id',
        pageBuilder: (context, state) => cupertinoPushPage(
          key: state.pageKey,
          child: InventoryDetailPage(itemId: state.pathParameters['id']!),
        ),
      ),
    ],
  );
});
