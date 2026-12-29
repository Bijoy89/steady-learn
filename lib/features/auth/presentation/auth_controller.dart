import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/sync/sync_controller.dart';
import '../data/auth_repository.dart';
import '../domain/app_user.dart';

sealed class AuthState {
  const AuthState();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class SignedOut extends AuthState {
  const SignedOut({this.notice});

  final String? notice;
}

class SignedIn extends AuthState {
  const SignedIn(this.user);

  final AppUser user;
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    final subscription = ref
        .watch(sessionManagerProvider)
        .onExpired
        .listen((_) => _onSessionExpired());
    ref.onDispose(subscription.cancel);
    Future.microtask(_restore);
    return const AuthLoading();
  }

  Future<void> login({required String email, required String password}) async {
    final user = await ref
        .read(authRepositoryProvider)
        .login(email: email, password: password);
    _enter(user);
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final user = await ref
        .read(authRepositoryProvider)
        .register(name: name, email: email, password: password);
    _enter(user);
  }

  Future<void> logout() async {
    await ref.read(syncControllerProvider.notifier).stop();
    await ref.read(authRepositoryProvider).logout();
    state = const SignedOut();
  }

  Future<void> _restore() async {
    AppUser? user;
    try {
      user = await ref.read(authRepositoryProvider).restore();
    } on Object {
      user = null;
    }
    if (!ref.mounted) return;
    if (user == null) {
      state = const SignedOut();
    } else {
      _enter(user);
    }
  }

  void _enter(AppUser user) {
    state = SignedIn(user);
    ref.read(syncControllerProvider.notifier).start();
  }

  Future<void> _onSessionExpired() async {
    state = const SignedOut(
      notice:
          'Your session ended. Sign in again to continue. '
          'Your saved work is still on this phone.',
    );
    await ref.read(syncControllerProvider.notifier).stop();
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
