import 'route_names.dart';

/// Evaluates route access based on authentication and subscription state.
class RouteGuards {
  const RouteGuards({
    this.isAuthenticated = false,
    this.hasActiveSubscription = false,
  });

  final bool isAuthenticated;
  final bool hasActiveSubscription;

  static const Set<String> publicRoutes = {
    RouteNames.splash,
    RouteNames.welcome,
    RouteNames.onboarding,
    RouteNames.signIn,
    RouteNames.createAccount,
    RouteNames.forgotPassword,
  };

  /// Returns a redirect route name if access is denied, or null if allowed.
  String? resolveRedirect(String? targetRoute) {
    if (targetRoute == null || publicRoutes.contains(targetRoute)) {
      return null;
    }
    if (!isAuthenticated) {
      return RouteNames.signIn;
    }
    return null;
  }
}
