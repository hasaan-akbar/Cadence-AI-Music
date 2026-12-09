import 'dart:async';

import 'package:cadence_ai/core/routing/app_router.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/features/authentication/models/user_model.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/splash/screens/splash_screen.dart';

import 'package:cadence_ai/app.dart';
import 'package:cadence_ai/core/constants/app_constants.dart';
import 'package:cadence_ai/core/theme/app_text_styles.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/library/screens/library_screen.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/widgets/mini_player.dart';
import 'package:cadence_ai/features/settings/providers/settings_provider.dart';
import 'package:cadence_ai/shared/widgets/main_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:cadence_ai/features/authentication/screens/create_account_screen.dart';
import 'package:cadence_ai/features/authentication/screens/forgot_password_screen.dart';
import 'package:cadence_ai/features/authentication/screens/sign_in_screen.dart';
import 'package:cadence_ai/features/onboarding/screens/welcome_screen.dart';
import 'package:cadence_ai/core/errors/app_exception.dart';

Widget _shellApp(PlayerProvider player) {
  return ChangeNotifierProvider<PlayerProvider>.value(
    value: player,
    child: MaterialApp(theme: AppTheme.darkTheme, home: const MainShell()),
  );
}

Finder _navItem(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

Finder _appBarTitle(String title) =>
    find.descendant(of: find.byType(AppBar), matching: find.text(title));

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository(this._states);

  final Stream<UserModel?> _states;

  @override
  Stream<UserModel?> get authStateChanges => _states;
}

Widget _splashApp(AuthRepository repository) {
  return ChangeNotifierProvider<AuthProvider>(
    create: (_) => AuthProvider(repository: repository),
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      initialRoute: RouteNames.splash,
      onGenerateRoute: (settings) {
        final Widget page = switch (settings.name) {
          RouteNames.splash => const SplashScreen(),
          RouteNames.home => const Scaffold(body: Text('HOME PAGE')),
          RouteNames.welcome => const Scaffold(body: Text('WELCOME PAGE')),
          _ => const Scaffold(body: Text('OTHER PAGE')),
        };
        return MaterialPageRoute<void>(
          builder: (_) => page,
          settings: settings,
        );
      },
    ),
  );
}

class _ScriptedAuthRepository extends AuthRepository {
  _ScriptedAuthRepository({
    this.signInError,
    this.registerError,
    this.resetError,
  });

  final Object? signInError;
  final Object? registerError;
  final Object? resetError;
  final List<String> calls = <String>[];

  @override
  Stream<UserModel?> get authStateChanges => const Stream<UserModel?>.empty();

  @override
  Future<UserModel?> signIn({
    required String email,
    required String password,
    bool rememberMe = true,
  }) async {
    calls.add('signIn:$email');
    if (signInError != null) throw signInError!;
    return UserModel(id: 'u1', email: email, displayName: 'Test');
  }

  List<String> lastGenres = const <String>[];

  @override
  Future<UserModel?> register({
    required String email,
    required String password,
    required String displayName,
    List<String> favoriteGenres = const <String>[],
  }) async {
    calls.add('register:$email');
    lastGenres = favoriteGenres;
    if (registerError != null) throw registerError!;
    return UserModel(id: 'u1', email: email, displayName: displayName);
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    calls.add('reset:$email');
    if (resetError != null) throw resetError!;
  }
}

Widget _authApp(AuthRepository repository, Widget home) {
  return ChangeNotifierProvider<AuthProvider>(
    create: (_) => AuthProvider(repository: repository),
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: home,
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
      ),
    ),
  );
}

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Finder _field(int index) => find.byType(TextFormField).at(index);

Finder _button(String label) => find.widgetWithText(ElevatedButton, label);

void main() {
  testWidgets('App starts on splash with brand name and tagline', (
    tester,
  ) async {
    await tester.pumpWidget(const CadenceApp());
    await tester.pump();

    expect(find.text(AppConstants.appName), findsOneWidget);
    expect(find.text(AppConstants.appTagline), findsOneWidget);
  });

  testWidgets('App-level providers are registered', (tester) async {
    await tester.pumpWidget(const CadenceApp());
    await tester.pump();

    final context = tester.element(find.byType(Scaffold));
    expect(context.read<AuthProvider>().isAuthenticated, isFalse);
    expect(context.read<PlayerProvider>().state.currentTrack, isNull);
    expect(context.read<QueueProvider>().queue, isEmpty);
    expect(context.read<SettingsProvider>().settings.darkMode, isTrue);
  });

  testWidgets('Theme applies the typography system globally', (tester) async {
    await tester.pumpWidget(const CadenceApp());
    await tester.pump();

    final context = tester.element(find.byType(Scaffold));
    final textTheme = Theme.of(context).textTheme;

    expect(textTheme.bodyMedium?.fontFamily, AppFonts.primary);
    expect(textTheme.headlineMedium?.fontFamily, AppFonts.display);
    expect(textTheme.labelLarge?.fontFamily, AppFonts.interactive);
  });

  group('Splash gate', () {
    testWidgets('signed out goes to Welcome', (tester) async {
      final states = StreamController<UserModel?>();
      addTearDown(states.close);
      await tester.pumpWidget(_splashApp(_FakeAuthRepository(states.stream)));

      states.add(null);
      await tester.pump();
      await tester.pump(AppConstants.splashDelay);
      await tester.pumpAndSettle();

      expect(find.text('WELCOME PAGE'), findsOneWidget);
    });

    testWidgets('signed in goes to Home', (tester) async {
      final states = StreamController<UserModel?>();
      addTearDown(states.close);
      await tester.pumpWidget(_splashApp(_FakeAuthRepository(states.stream)));

      states.add(
        const UserModel(id: 'u1', email: 'a@b.com', displayName: 'Test'),
      );
      await tester.pump();
      await tester.pump(AppConstants.splashDelay);
      await tester.pumpAndSettle();

      expect(find.text('HOME PAGE'), findsOneWidget);
    });

    testWidgets('waits for auth, then falls back to Welcome on timeout', (
      tester,
    ) async {
      final states = StreamController<UserModel?>();
      addTearDown(states.close);
      await tester.pumpWidget(_splashApp(_FakeAuthRepository(states.stream)));

      await tester.pump(AppConstants.splashDelay);
      expect(find.text(AppConstants.appName), findsOneWidget);

      await tester.pump(AppConstants.splashTimeout);
      await tester.pumpAndSettle();
      expect(find.text('WELCOME PAGE'), findsOneWidget);
    });
  });

  testWidgets('unknown route shows the Not Found screen', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const SizedBox.shrink(),
        onGenerateRoute: AppRouter.onGenerateRoute,
      ),
    );

    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed('/does-not-exist');
    await tester.pumpAndSettle();

    expect(find.text('Page not found'), findsOneWidget);
    expect(find.text('Go to Home'), findsOneWidget);
  });
  group('MainShell', () {
    testWidgets('shows five tabs, Home first, no mini-player', (tester) async {
      await tester.pumpWidget(_shellApp(PlayerProvider()));
      await tester.pumpAndSettle();

      for (final label in ['Home', 'Search', 'AI Hub', 'Library', 'Profile']) {
        expect(_navItem(label), findsOneWidget);
      }
      expect(find.text('Home Discovery'), findsOneWidget);
      expect(find.byType(MiniPlayer), findsNothing);
    });

    testWidgets('switches tabs and shows each destination screen', (
      tester,
    ) async {
      await tester.pumpWidget(_shellApp(PlayerProvider()));
      await tester.pumpAndSettle();

      await tester.tap(_navItem('Search'));
      await tester.pumpAndSettle();
      expect(_appBarTitle('Search'), findsOneWidget);

      await tester.tap(_navItem('AI Hub'));
      await tester.pumpAndSettle();
      expect(_appBarTitle('Cadence AI Assistant'), findsOneWidget);

      await tester.tap(_navItem('Profile'));
      await tester.pumpAndSettle();
      expect(_appBarTitle('Profile'), findsOneWidget);
    });

    testWidgets('builds tabs lazily and keeps visited tabs alive', (
      tester,
    ) async {
      await tester.pumpWidget(_shellApp(PlayerProvider()));
      await tester.pumpAndSettle();

      expect(find.byType(LibraryScreen, skipOffstage: false), findsNothing);

      await tester.tap(_navItem('Library'));
      await tester.pumpAndSettle();
      expect(find.byType(LibraryScreen), findsOneWidget);

      await tester.tap(_navItem('Home'));
      await tester.pumpAndSettle();
      expect(find.byType(LibraryScreen, skipOffstage: false), findsOneWidget);
    });

    testWidgets('system back from another tab returns to Home', (tester) async {
      await tester.pumpWidget(_shellApp(PlayerProvider()));
      await tester.pumpAndSettle();

      await tester.tap(_navItem('Library'));
      await tester.pumpAndSettle();
      expect(find.text('Home Discovery'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Home Discovery'), findsOneWidget);
    });

    testWidgets('mini-player appears when a track is loaded', (tester) async {
      final player = PlayerProvider();
      await tester.pumpWidget(_shellApp(player));
      await tester.pumpAndSettle();
      expect(find.byType(MiniPlayer), findsNothing);

      await player.playTrack(
        const TrackModel(
          id: 't1',
          title: 'Test Track',
          artistId: 'a1',
          artistName: 'Test Artist',
          audioUrl: 'https://example.com/test.mp3',
        ),
      );
      await tester.pump();

      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(find.text('Test Track'), findsOneWidget);
      expect(find.text('Test Artist'), findsOneWidget);
    });

    group('Auth screens', () {
      testWidgets('sign in validates empty fields', (tester) async {
        _useTallScreen(tester);
        final repo = _ScriptedAuthRepository();
        await tester.pumpWidget(_authApp(repo, const SignInScreen()));

        await tester.tap(_button('Sign In'));
        await tester.pump();

        expect(find.text('Email is required.'), findsOneWidget);
        expect(find.text('Password is required.'), findsOneWidget);
        expect(repo.calls, isEmpty);
      });

      testWidgets('sign in success goes to Home', (tester) async {
        _useTallScreen(tester);
        final repo = _ScriptedAuthRepository();
        await tester.pumpWidget(_authApp(repo, const SignInScreen()));

        await tester.enterText(_field(0), 'a@b.com');
        await tester.enterText(_field(1), 'password123');
        await tester.tap(_button('Sign In'));
        await tester.pumpAndSettle();

        expect(repo.calls, ['signIn:a@b.com']);
        expect(find.text('ROUTE ${RouteNames.home}'), findsOneWidget);
      });

      testWidgets('sign in with wrong credentials shows an error', (
        tester,
      ) async {
        _useTallScreen(tester);
        final repo = _ScriptedAuthRepository(
          signInError: const AppException(
            'Incorrect email or password.',
            code: 'wrong-password',
          ),
        );
        await tester.pumpWidget(_authApp(repo, const SignInScreen()));

        await tester.enterText(_field(0), 'a@b.com');
        await tester.enterText(_field(1), 'badpassword');
        await tester.tap(_button('Sign In'));
        await tester.pumpAndSettle();

        expect(find.text('Incorrect email or password.'), findsOneWidget);
        expect(find.text('ROUTE ${RouteNames.home}'), findsNothing);
      });

      testWidgets('password field can be shown and hidden', (tester) async {
        _useTallScreen(tester);
        await tester.pumpWidget(
          _authApp(_ScriptedAuthRepository(), const SignInScreen()),
        );

        TextField passwordField() =>
            tester.widget<TextField>(find.byType(TextField).at(1));

        expect(passwordField().obscureText, isTrue);
        await tester.tap(find.byIcon(Icons.visibility_outlined));
        await tester.pump();
        expect(passwordField().obscureText, isFalse);
      });

      testWidgets('create account success goes to Home and sends genres', (
        tester,
      ) async {
        _useTallScreen(tester);
        final repo = _ScriptedAuthRepository();
        await tester.pumpWidget(_authApp(repo, const CreateAccountScreen()));

        await tester.enterText(_field(0), 'Test User');
        await tester.enterText(_field(1), 'new@b.com');
        await tester.enterText(_field(2), 'password123');
        await tester.tap(find.widgetWithText(FilterChip, 'Pop'));
        await tester.tap(find.byType(Checkbox));
        await tester.pump();
        await tester.tap(_button('Create Account & Tune Profile'));
        await tester.pumpAndSettle();

        expect(repo.calls, ['register:new@b.com']);
        expect(repo.lastGenres, ['Pop']);
        expect(find.text('ROUTE ${RouteNames.home}'), findsOneWidget);
      });

      testWidgets('create account requires accepting the terms', (
        tester,
      ) async {
        _useTallScreen(tester);
        final repo = _ScriptedAuthRepository();
        await tester.pumpWidget(_authApp(repo, const CreateAccountScreen()));

        await tester.enterText(_field(0), 'Test User');
        await tester.enterText(_field(1), 'new@b.com');
        await tester.enterText(_field(2), 'password123');
        await tester.tap(_button('Create Account & Tune Profile'));
        await tester.pump();

        expect(
          find.text('Please accept the Terms of Service and Privacy Policy.'),
          findsOneWidget,
        );
        expect(repo.calls, isEmpty);
      });

      testWidgets('create account shows email-already-in-use error', (
        tester,
      ) async {
        _useTallScreen(tester);
        final repo = _ScriptedAuthRepository(
          registerError: const AppException(
            'An account already exists for this email.',
            code: 'email-already-in-use',
          ),
        );
        await tester.pumpWidget(_authApp(repo, const CreateAccountScreen()));

        await tester.enterText(_field(0), 'Test User');
        await tester.enterText(_field(1), 'used@b.com');
        await tester.enterText(_field(2), 'password123');
        await tester.tap(find.byType(Checkbox));
        await tester.pump();
        await tester.tap(_button('Create Account & Tune Profile'));
        await tester.pumpAndSettle();

        expect(
          find.text('An account already exists for this email.'),
          findsOneWidget,
        );
      });

      testWidgets('welcome screen links to sign in and create account', (
        tester,
      ) async {
        _useTallScreen(tester);
        await tester.pumpWidget(
          _authApp(_ScriptedAuthRepository(), const WelcomeScreen()),
        );

        expect(_button('Get Started'), findsOneWidget);
        await tester.tap(
          find.widgetWithText(OutlinedButton, 'I already have an account'),
        );
        await tester.pumpAndSettle();

        expect(find.text('ROUTE ${RouteNames.signIn}'), findsOneWidget);
      });

      testWidgets('forgot password shows a confirmation message', (
        tester,
      ) async {
        _useTallScreen(tester);
        final repo = _ScriptedAuthRepository();
        await tester.pumpWidget(_authApp(repo, const ForgotPasswordScreen()));

        await tester.enterText(_field(0), 'example@gmail.com');
        await tester.tap(_button('Send Recovery Link'));
        await tester.pumpAndSettle();

        expect(repo.calls, ['reset:example@gmail.com']);
        expect(find.textContaining('reset link has been sent'), findsOneWidget);
      });

      testWidgets('welcome screen Get Started links to create account', (
        tester,
      ) async {
        _useTallScreen(tester);
        await tester.pumpWidget(
          _authApp(_ScriptedAuthRepository(), const WelcomeScreen()),
        );

        await tester.tap(_button('Get Started'));
        await tester.pumpAndSettle();

        expect(find.text('ROUTE ${RouteNames.createAccount}'), findsOneWidget);
      });
    });
  });
}
