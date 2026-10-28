import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/firebase_bootstrap.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../../users/domain/entities/app_role.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = FirebaseBootstrap.current;
    final user = ref.watch(currentUserProvider);
    final isDemo = ref.watch(authRepositoryProvider).isDemoMode;
    final authLoading = ref.watch(authControllerProvider).isLoading;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        const Text(
          'Ajustes',
          style: TextStyle(
            color: AppColors.white,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Tu cuenta en RP One',
          style: TextStyle(color: AppColors.panelMuted),
        ),
        const SizedBox(height: AppSpacing.lg),
        _tile(
          title: 'Cuenta',
          subtitle: user?.email ?? 'Sin sesión',
          icon: Icons.person_outline,
        ),
        _tile(
          title: 'Rol',
          subtitle: user?.role.labelEs ?? '—',
          icon: Icons.badge_outlined,
        ),
        _tile(
          title: 'Conexión',
          subtitle: isDemo
              ? 'Modo demo'
              : (bootstrap.isConfigured
                  ? 'Conectado'
                  : 'Sin conexión remota'),
          icon: isDemo ? Icons.science_outlined : Icons.cloud_done_outlined,
        ),
        const SizedBox(height: AppSpacing.md),
        Material(
          color: AppColors.panelCard,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Roles del sistema',
                  style: TextStyle(
                    color: AppColors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 10),
                for (final role in AppRole.values) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Icon(
                          role == user?.role
                              ? Icons.check_circle
                              : Icons.circle_outlined,
                          size: 18,
                          color: role == user?.role
                              ? AppColors.brandPrimary
                              : AppColors.panelMuted,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          role.labelEs,
                          style: TextStyle(
                            color: role == user?.role
                                ? AppColors.white
                                : AppColors.panelMuted,
                            fontWeight: role == user?.role
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        if (role == user?.role) ...[
                          const SizedBox(width: 8),
                          const Text(
                            '(tú)',
                            style: TextStyle(
                              color: AppColors.brandPrimary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _tile(
          title: 'Versión',
          subtitle: '1.0.0',
          icon: Icons.info_outline,
        ),
        Material(
          color: AppColors.panelCard,
          borderRadius: BorderRadius.circular(16),
          child: ListTile(
            leading: const Icon(Icons.privacy_tip_outlined, color: AppColors.brandPrimary),
            title: const Text(
              'Privacidad',
              style: TextStyle(
                color: AppColors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text(
              'Política de privacidad',
              style: TextStyle(color: AppColors.panelMuted),
            ),
            trailing: const Icon(Icons.open_in_new, color: AppColors.panelMuted, size: 18),
            onTap: () async {
              final uri = Uri.parse(AppConstants.privacyPolicyUrl);
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            },
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        SizedBox(
          height: 52,
          child: OutlinedButton.icon(
            onPressed: authLoading
                ? null
                : () async {
                    await ref.read(authControllerProvider.notifier).signOut();
                  },
            icon: const Icon(Icons.logout),
            label: const Text(
              'Cerrar sesión',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.expense,
              side: const BorderSide(color: AppColors.expense),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tile({
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.panelCard,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          leading: Icon(icon, color: AppColors.brandPrimary),
          title: Text(
            title,
            style: const TextStyle(
              color: AppColors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(color: AppColors.panelMuted),
          ),
        ),
      ),
    );
  }
}
