import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/demo_seed.dart';
import '../../../../core/services/firebase_bootstrap.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../data/members_repository.dart';
import '../../domain/entities/app_role.dart';
import '../../domain/entities/app_user.dart';

final membersRepositoryProvider = Provider<MembersRepository>((ref) {
  return MembersRepository();
});

final companyMembersProvider = StreamProvider<List<AppUser>>((ref) {
  final bootstrap = FirebaseBootstrap.current;
  if (bootstrap.demoMode || !bootstrap.isConfigured) {
    return Stream.value(DemoSeed.users);
  }
  return ref.watch(membersRepositoryProvider).watchMembers();
});

final membersControllerProvider =
    Provider<MembersController>((ref) => MembersController(ref));

class MembersController {
  MembersController(this._ref);
  final Ref _ref;

  Future<void> setRole(String uid, AppRole role) async {
    final current = _ref.read(currentUserProvider);
    if (current == null || !current.can(AppPermission.manageUsers)) {
      throw Exception('No tienes permiso para cambiar roles.');
    }
    await _ref.read(membersRepositoryProvider).updateRole(uid: uid, role: role);
  }
}
