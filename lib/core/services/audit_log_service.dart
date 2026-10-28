import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import 'firebase_bootstrap.dart';

/// Escribe auditoría vía Cloud Function `writeAuditLog` (best-effort).
class AuditLogService {
  AuditLogService({FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFunctions _functions;

  bool get _canCall {
    final b = FirebaseBootstrap.current;
    return b.isConfigured && !b.demoMode;
  }

  Future<void> log({
    required String companyId,
    required String action,
    String entityType = '',
    String entityId = '',
    String detail = '',
  }) async {
    if (!_canCall) return;
    try {
      final callable = _functions.httpsCallable(
        'writeAuditLog',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 15)),
      );
      await callable.call(<String, dynamic>{
        'companyId': companyId,
        'action': action,
        if (entityType.isNotEmpty) 'entityType': entityType,
        if (entityId.isNotEmpty) 'entityId': entityId,
        if (detail.isNotEmpty) 'detail': detail,
      });
    } catch (e, st) {
      debugPrint('writeAuditLog: $e\n$st');
    }
  }
}
