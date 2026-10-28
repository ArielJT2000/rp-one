import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/widgets/panel_nav.dart';
import '../../../dashboard/presentation/panel_background.dart';
import '../providers/auth_providers.dart';

class RecoveryPage extends ConsumerStatefulWidget {
  const RecoveryPage({super.key});

  @override
  ConsumerState<RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends ConsumerState<RecoveryPage> {
  final _emailCtrl = TextEditingController();
  String? _message;
  String? _error;
  bool _loading = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .sendPasswordReset(_emailCtrl.text);
      setState(() {
        _message =
            'Si el correo existe, se envió (o simuló) el enlace de recuperación.';
      });
    } catch (e) {
      setState(() {
        _error = e is AppFailure ? e.message : 'No se pudo procesar la solicitud';
      });
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: PanelBackground.decoration,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  PanelBackButton(onPressed: () => context.go('/login')),
                  const Expanded(
                    child: Text(
                      'Recuperar contraseña',
                      style: TextStyle(
                        color: AppColors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Ingresa tu correo para recibir instrucciones de recuperación.',
                            style: TextStyle(color: AppColors.panelMuted),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            style: const TextStyle(color: AppColors.white),
                            decoration: const InputDecoration(
                              labelText: 'Correo',
                              labelStyle: TextStyle(color: AppColors.panelMuted),
                              prefixIcon: Icon(
                                Icons.mail_outline,
                                color: AppColors.panelMuted,
                              ),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              _error!,
                              style: const TextStyle(color: AppColors.expense),
                            ),
                          ],
                          if (_message != null) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              _message!,
                              style: const TextStyle(color: AppColors.income),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          FilledButton(
                            onPressed: _loading ? null : _submit,
                            child: _loading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Enviar enlace'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
