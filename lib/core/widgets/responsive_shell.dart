import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_spacing.dart';
import '../../features/authentication/presentation/providers/auth_providers.dart';
import '../../features/dashboard/presentation/panel_background.dart';
import '../../features/users/domain/entities/app_role.dart';
import '../../features/users/domain/entities/app_user.dart';
import '../constants/app_constants.dart';
import '../services/firebase_bootstrap.dart';
import 'panel_nav.dart';

class _NavItem {
  const _NavItem(this.label, this.icon, this.path, {this.permission});
  final String label;
  final IconData icon;
  final String path;
  final AppPermission? permission;
}

const _navItems = [
  _NavItem('Inicio', Icons.dashboard_outlined, '/dashboard'),
  _NavItem(
    'Modificar datos',
    Icons.edit_note_outlined,
    '/modificar-datos',
    permission: AppPermission.editFinanceEntries,
  ),
  _NavItem(
    'Comprobantes',
    Icons.receipt_long_outlined,
    '/comprobantes',
    permission: AppPermission.viewReceipts,
  ),
  _NavItem(
    'Usuarios',
    Icons.people_outline,
    '/users',
    permission: AppPermission.manageUsers,
  ),
  _NavItem(
    'Negocios',
    Icons.storefront_outlined,
    '/businesses',
    permission: AppPermission.manageBusinesses,
  ),
  // Visible para todos los roles (cajero, admin, superAdmin).
  _NavItem('Ajustes', Icons.settings_outlined, '/settings'),
];

List<_NavItem> _visibleNav(AppUser? user) {
  return [
    for (final item in _navItems)
      if (item.permission == null || (user?.can(item.permission!) ?? false))
        item,
  ];
}

/// Shell responsivo con el mismo LinearGradient en todas las secciones.
class ResponsiveShell extends ConsumerWidget {
  const ResponsiveShell({required this.child, super.key});

  final Widget child;

  int _selectedIndex(String location, List<_NavItem> items) {
    for (var i = 0; i < items.length; i++) {
      if (location.startsWith(items[i].path)) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < AppSpacing.breakpointCompact;
    final location = GoRouterState.of(context).uri.toString();
    final user = ref.watch(currentUserProvider);
    final nav = _visibleNav(user);
    final selected = _selectedIndex(location, nav);
    final bootstrap = FirebaseBootstrap.current;
    final onHome = location.startsWith('/dashboard');

    final destinationRail = NavigationRail(
      backgroundColor: Colors.transparent,
      selectedIndex: selected.clamp(0, nav.length - 1),
      extended: width >= AppSpacing.breakpointExpanded,
      onDestinationSelected: (index) {
        final path = nav[index].path;
        if (path == '/comprobantes' || path == '/modificar-datos') {
          context.push(path);
        } else {
          context.go(path);
        }
      },
      selectedIconTheme: const IconThemeData(color: AppColors.brandPrimary),
      unselectedIconTheme: const IconThemeData(color: AppColors.panelMuted),
      selectedLabelTextStyle: const TextStyle(
        color: AppColors.white,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: const TextStyle(color: AppColors.panelMuted),
      leading: const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Column(
          children: [
            Icon(Icons.account_balance, color: AppColors.brandPrimary),
            SizedBox(height: AppSpacing.xs),
            Text(
              AppConstants.appName,
              style: TextStyle(
                color: AppColors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      destinations: [
        for (final item in nav)
          NavigationRailDestination(
            icon: Icon(item.icon),
            label: Text(item.label),
          ),
      ],
    );

    Widget topBar(BuildContext scaffoldContext) {
      return Material(
        color: Colors.transparent,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              children: [
                if (compact && onHome)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.menu, color: AppColors.white),
                    onPressed: () => Scaffold.of(scaffoldContext).openDrawer(),
                  )
                else if (!onHome)
                  PanelBackButton(
                    onPressed: () => context.go('/dashboard'),
                  )
                else if (compact)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.menu, color: AppColors.white),
                    onPressed: () => Scaffold.of(scaffoldContext).openDrawer(),
                  ),
                Expanded(
                  child: Text(
                    onHome
                        ? AppConstants.appName
                        : (nav.isEmpty
                            ? 'RP One'
                            : nav[selected.clamp(0, nav.length - 1)].label),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppColors.white,
                          fontWeight: FontWeight.w700,
                        ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final content = Column(
      children: [
        if (bootstrap.demoMode)
          ColoredBox(
            color: AppColors.pending.withValues(alpha: 0.18),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 18,
                    color: AppColors.white,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      bootstrap.message ??
                          'Modo demo: sin conexión remota.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.white,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Builder(builder: topBar),
        Expanded(child: child),
      ],
    );

    final drawer = Drawer(
      backgroundColor: AppColors.panelCard,
      child: SafeArea(
        child: ListView(
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(color: Colors.transparent),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppConstants.appName,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppColors.white,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    user?.email ?? '',
                    style: const TextStyle(color: AppColors.panelMuted),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < nav.length; i++)
              ListTile(
                leading: Icon(
                  nav[i].icon,
                  color: i == selected
                      ? AppColors.brandPrimary
                      : AppColors.panelMuted,
                ),
                title: Text(
                  nav[i].label,
                  style: TextStyle(
                    color: i == selected
                        ? AppColors.brandPrimary
                        : AppColors.white,
                    fontWeight:
                        i == selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                selected: i == selected,
                selectedTileColor: AppColors.panelChip.withValues(alpha: 0.45),
                onTap: () {
                  Navigator.of(context).pop();
                  // Push (swipe-back) para flujos fuera del shell.
                  if (nav[i].path == '/comprobantes' ||
                      nav[i].path == '/modificar-datos') {
                    context.push(nav[i].path);
                  } else {
                    context.go(nav[i].path);
                  }
                },
              ),
            if (user != null) ...[
              const Divider(color: AppColors.outlineDark),
              ListTile(
                leading: const Icon(
                  Icons.logout,
                  color: AppColors.panelMuted,
                ),
                title: const Text(
                  'Cerrar sesión',
                  style: TextStyle(color: AppColors.white),
                ),
                subtitle: Text(
                  '${user.displayName} · ${user.role.labelEs}',
                  style: const TextStyle(color: AppColors.panelMuted),
                ),
                onTap: () async {
                  Navigator.of(context).pop();
                  await ref.read(authControllerProvider.notifier).signOut();
                },
              ),
            ],
          ],
        ),
      ),
    );

    if (compact) {
      // En Inicio el borde izquierdo abre el menú (no “atrás”).
      // El swipe-back de iOS queda para pantallas push (ingreso, gasto, etc.).
      return PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: PanelBackground.scaffoldFallback,
          drawer: drawer,
          drawerEnableOpenDragGesture: onHome,
          body: DecoratedBox(
            decoration: PanelBackground.decoration,
            child: content,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: PanelBackground.scaffoldFallback,
      body: DecoratedBox(
        decoration: PanelBackground.decoration,
        child: Row(
          children: [
            destinationRail,
            const VerticalDivider(
              width: 1,
              color: AppColors.outlineDark,
            ),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }
}
