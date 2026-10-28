import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sistema_financiero/app/app.dart';
import 'package:sistema_financiero/core/constants/app_constants.dart';
import 'package:sistema_financiero/core/services/firebase_bootstrap.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await FirebaseBootstrap.initialize();
  });

  testWidgets('muestra pantalla de login en modo demo', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const ProviderScope(child: FinanzasApp()));
    // Un frame para auth loading → redirect a login; otro para pintar.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text(AppConstants.appName), findsWidgets);
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
  });
}
