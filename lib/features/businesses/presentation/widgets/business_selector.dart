import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../domain/entities/business.dart';
import '../providers/business_providers.dart';

/// Selector de alcance de negocio (todos / uno), compacto para app bar.
class BusinessSelector extends ConsumerWidget {
  const BusinessSelector({super.key});

  String _shortLabel(String? selectedId, List<Business> businesses) {
    if (selectedId == null) return 'Todos';
    for (final business in businesses) {
      if (business.id == selectedId) {
        final name = business.name;
        return name.length > 18 ? '${name.substring(0, 16)}…' : name;
      }
    }
    return 'Todos';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final businessesAsync = ref.watch(businessesProvider);
    final selectedId = ref.watch(businessSelectionProvider);

    return businessesAsync.when(
      loading: () => const SizedBox(
        width: 72,
        child: LinearProgressIndicator(minHeight: 2),
      ),
      error: (e, _) => const Icon(
        Icons.error_outline,
        size: 18,
        color: AppColors.expense,
      ),
      data: (businesses) {
        return PopupMenuButton<String?>(
          tooltip: 'Negocio',
          color: AppColors.panelCard,
          onSelected: (value) {
            if (value == null) {
              ref.read(businessSelectionProvider.notifier).selectAll();
            } else {
              ref
                  .read(businessSelectionProvider.notifier)
                  .selectBusiness(value);
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem<String?>(
              value: null,
              child: Text(
                'Todos los negocios',
                style: TextStyle(color: AppColors.white),
              ),
            ),
            ...businesses.map(
              (b) => PopupMenuItem<String?>(
                value: b.id,
                child: Text(
                  b.name,
                  style: const TextStyle(color: AppColors.white),
                ),
              ),
            ),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: AppColors.panelChip.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                border: Border.all(color: AppColors.outlineDark),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      _shortLabel(selectedId, businesses),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_drop_down,
                    size: 20,
                    color: AppColors.white,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
