import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';

final sessionProvider = AsyncNotifierProvider<SessionModel, String?>(
  SessionModel.new,
);

class SessionModel extends AsyncNotifier<String?> {
  @override
  Future<String?> build() => ref.watch(vaultProvider).read();
  Future<void> login(String email, String password) async {
    final token = await ref.read(repositoryProvider).login(email, password);
    await ref.read(vaultProvider).save(token);
    state = AsyncData(token);
  }

  Future<void> invalidate(String token) async {
    if (state.value != token) return;
    await ref.read(vaultProvider).clear();
    state = const AsyncData(null);
  }
}

final catalogProvider = FutureProvider.autoDispose<List<Category>>((ref) async {
  final token = ref.watch(sessionProvider).value;
  if (token == null) return [];
  try {
    return await ref.watch(repositoryProvider).catalog(token);
  } on ApiFailure catch (e) {
    if (e.code == 'INVALID_SESSION' && ref.mounted) {
      await ref.read(sessionProvider.notifier).invalidate(token);
    }
    rethrow;
  }
}, retry: (_, _) => null);
