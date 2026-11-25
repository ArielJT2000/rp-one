import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/services/due_reminder_notifications.dart';
import 'core/services/firebase_bootstrap.dart';
import 'features/receipts/data/local_finance_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseBootstrap.initialize();
  await LocalFinanceStore.init();
  await LocalFinanceStore.clearAllOnce(LocalFinanceStore.productionWipeKey);
  await DueReminderNotifications.instance.initialize();
  runApp(const ProviderScope(child: FinanzasApp()));
}
