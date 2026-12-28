import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/state_views.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/courses/presentation/course_detail_screen.dart';
import '../features/courses/presentation/explore_screen.dart';
import '../features/downloads/presentation/downloads_screen.dart';
import '../features/learning/presentation/lesson_screen.dart';
import '../features/learning/presentation/my_learning_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/quizzes/presentation/quiz_screen.dart';
import 'home_shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(authControllerProvider, (_, _) => refresh.value++);

  final router = GoRouter(
    initialLocation: '/loading',
    refreshListenable: refresh,
    redirect: (context, state) {
      final path = state.matchedLocation;
      final isPublic = path == '/login' || path == '/register';
      return switch (ref.read(authControllerProvider)) {
        AuthLoading() => path == '/loading' ? null : '/loading',
        SignedOut() => isPublic ? null : '/login',
        SignedIn() => isPublic || path == '/loading' ? '/learn' : null,
      };
    },
    routes: [
      GoRoute(
        path: '/loading',
        builder: (_, _) => const Scaffold(body: LoadingView()),
      ),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(shell: shell),
        branches: [
          _tab('/learn', const MyLearningScreen()),
          _tab('/explore', const ExploreScreen()),
          _tab('/downloads', const DownloadsScreen()),
          _tab('/profile', const ProfileScreen()),
        ],
      ),
      GoRoute(
        path: '/courses/:id',
        builder: (_, state) =>
            CourseDetailScreen(courseId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/lessons/:id',
        builder: (_, state) =>
            LessonScreen(lessonId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/quizzes/:id',
        builder: (_, state) => QuizScreen(quizId: state.pathParameters['id']!),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

StatefulShellBranch _tab(String path, Widget screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (_, _) => screen)],
);
