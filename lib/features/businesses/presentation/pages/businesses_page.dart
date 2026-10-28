import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../domain/entities/business.dart';
import '../providers/business_providers.dart';

class BusinessesPage extends ConsumerWidget {
  const BusinessesPage({super.key});

  IconData _iconFor(BusinessType type) {
    switch (type) {
      case BusinessType.foodService:
        return Icons.local_drink_outlined;
      case BusinessType.tortilleria:
        return Icons.bakery_dining;
      case BusinessType.sigua:
        return Icons.water_drop_outlined;
      case BusinessType.other:
        return Icons.storefront;
    }
  }

  Future<void> _copyBusiness(BuildContext context, Business b) async {
    final text = '${b.legalName}\nRTN: ${b.rtn}';
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copiado: ${b.legalName}')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final businessesAsync = ref.watch(businessesProvider);

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Negocios',
            style: TextStyle(
              color: AppColors.white,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Datos fiscales para copiar al registrar facturas',
            style: TextStyle(color: AppColors.panelMuted),
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: businessesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text(
                  'Error: $e',
                  style: const TextStyle(color: AppColors.expense),
                ),
              ),
              data: (businesses) {
                if (businesses.isEmpty) {
                  return const Center(
                    child: Text(
                      'Sin negocios',
                      style: TextStyle(color: AppColors.panelMuted),
                    ),
                  );
                }
                return ListView.separated(
                  itemCount: businesses.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final b = businesses[index];
                    return Material(
                      color: AppColors.panelCard,
                      borderRadius: BorderRadius.circular(16),
                      child: ListTile(
                        leading: Icon(
                          _iconFor(b.type),
                          color: AppColors.brandPrimary,
                        ),
                        title: Text(
                          b.name,
                          style: const TextStyle(
                            color: AppColors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          '${b.legalName}\nRTN ${b.rtn}',
                          style: const TextStyle(color: AppColors.panelMuted),
                        ),
                        isThreeLine: true,
                        trailing: IconButton(
                          tooltip: 'Copiar nombre y RTN',
                          onPressed: () => _copyBusiness(context, b),
                          icon: const Icon(
                            Icons.copy_rounded,
                            color: AppColors.brandPrimary,
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
