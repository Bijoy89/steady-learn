import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'auth_controller.dart';
import 'auth_form.dart';

class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return AuthForm(
      title: 'Welcome back',
      submitLabel: 'Sign in',
      notice: auth is SignedOut ? auth.notice : null,
      onSubmit: (_, email, password) => ref
          .read(authControllerProvider.notifier)
          .login(email: email, password: password),
      footer: TextButton(
        onPressed: () => context.go('/register'),
        child: const Text('New here? Create an account'),
      ),
    );
  }
}
