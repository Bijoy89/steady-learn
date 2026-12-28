abstract final class ApiEndpoints {
  static const login = '/auth/login';
  static const register = '/auth/register';
  static const refresh = '/auth/refresh';
  static const logout = '/auth/logout';

  static const courses = '/courses';
  static String courseLessons(String id) => '/courses/$id/lessons';

  static String playback(String lessonId) => '/lessons/$lessonId/playback';

  static String courseQuizzes(String courseId) => '/courses/$courseId/quizzes';
  static String startAttempt(String quizId) => '/quizzes/$quizId/attempts';
  static String attempt(String id) => '/attempts/$id';
  static String attemptAnswers(String id) => '/attempts/$id/answers';
  static String submitAttempt(String id) => '/attempts/$id/submit';

  static String checkout(String courseId) => '/courses/$courseId/checkout';
  static String order(String id) => '/orders/$id';
  static const paymentResultPath = '/payments/result';

  static const syncPush = '/sync/push';
  static const syncPull = '/sync/pull';
}
