import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../domain/entities/app_role.dart';
import '../../domain/entities/app_user.dart';
import '../providers/members_providers.dart';

/// Roles de solo lectura. La asignación se hace fuera de la app.
class UsersPage extends ConsumerWidget {
  const UsersPage({super.key});

  bool _canSeeAll(AppUser? user) {
    if (user == null) return false;
    return user.role == AppRole.superAdmin || user.role == AppRole.admin;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(currentUserProvider);
    final seeAll = _canSeeAll(current);
    final membersAsync = ref.watch(companyMembersProvider);

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Usuarios y roles',
            style: TextStyle(
              color: AppColors.white,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            seeAll
                ? 'Solo consulta. Los roles se asignan fuera de la app.'
                : 'Tu rol en la app (solo lectura).',
            style: const TextStyle(color: AppColors.panelMuted),
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: seeAll
                ? membersAsync.when(
                    loading: () => const Center(
                      child: CircularProgressIndicator(
                        color: AppColors.brandPrimary,
                      ),
                    ),
                    error: (e, _) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          current != null
                              ? 'Aún no hay roles cargados.\n'
                                  'Pide a un administrador que los configure.\n\n'
                                  'Mientras tanto, tu sesión:\n'
                                  '${current.email} · ${current.role.labelEs}'
                              : 'Aún no hay roles cargados.\n$e',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.panelMuted),
                        ),
                      ),
                    ),
                    data: (list) {
                      if (list.isEmpty && current != null) {
                        return _userCard(current);
                      }
                      if (list.isEmpty) {
                        return const Center(
                          child: Text(
                            'Sin usuarios. Pide a un administrador que los agregue.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.panelMuted),
                          ),
                        );
                      }
                      return ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) =>
                            _userCard(list[index]),
                      );
                    },
                  )
                : (current == null
                    ? const Center(
                        child: Text(
                          'Sin sesión',
                          style: TextStyle(color: AppColors.panelMuted),
                        ),
                      )
                    : ListView(
                        children: [_userCard(current)],
                      )),
          ),
        ],
      ),
    );
  }

  Widget _userCard(AppUser user) {
    final initial = user.displayName.isNotEmpty
        ? user.displayName[0].toUpperCase()
        : '?';
    return Material(
      color: AppColors.panelCard,
      borderRadius: BorderRadius.circular(16),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.brandPrimary,
          foregroundColor: AppColors.white,
          child: Text(initial),
        ),
        title: Text(
          user.displayName,
          style: const TextStyle(
            color: AppColors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          user.email,
          style: const TextStyle(color: AppColors.panelMuted),
        ),
        trailing: Chip(
          backgroundColor: AppColors.panelChip,
          label: Text(
            user.role.labelEs,
            style: const TextStyle(color: AppColors.white),
          ),
        ),
      ),
    );
  }
}
