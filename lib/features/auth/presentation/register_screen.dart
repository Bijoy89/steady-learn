import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'auth_controller.dart';
import 'auth_form.dart';

class RegisterScreen extends ConsumerWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AuthForm(
    title: 'Create your account',
    submitLabel: 'Create account',
    showName: true,
    onSubmit: (name, email, password) => ref
        .read(authControllerProvider.notifier)
        .register(name: name, email: email, password: password),
    footer: TextButton(
      onPressed: () => context.go('/login'),
      child: const Text('Already have an account? Sign in'),
    ),
  );
}
