import 'package:flutter_test/flutter_test.dart';
import 'package:sistema_financiero/core/constants/app_constants.dart';
import 'package:sistema_financiero/core/errors/app_failure.dart';
import 'package:sistema_financiero/features/authentication/data/demo_auth_repository.dart';
import 'package:sistema_financiero/features/users/domain/entities/app_role.dart';

void main() {
  late DemoAuthRepository repo;

  setUp(() {
    repo = DemoAuthRepository();
  });

  tearDown(() {
    repo.dispose();
  });

  test('login demo exitoso como superAdmin', () async {
    final user = await repo.signInWithEmail(
      email: AppConstants.demoEmail,
      password: AppConstants.demoPassword,
    );
    expect(user.role, AppRole.superAdmin);
    expect(await repo.currentUser(), isNotNull);
  });

  test('login demo rechaza contraseña incorrecta', () async {
    expect(
      () => repo.signInWithEmail(
        email: AppConstants.demoEmail,
        password: 'incorrecta',
      ),
      throwsA(isA<AppFailure>()),
    );
  });

  test('logout limpia sesión', () async {
    await repo.signInWithEmail(
      email: AppConstants.demoEmail,
      password: AppConstants.demoPassword,
    );
    await repo.signOut();
    expect(await repo.currentUser(), isNull);
  });
}
