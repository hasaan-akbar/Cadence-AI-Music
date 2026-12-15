import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/errors/app_exception.dart';
import 'package:cadence_ai/core/errors/error_handler.dart';
import 'package:cadence_ai/core/errors/failure.dart';
import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/core/utils/logger.dart';
import 'package:cadence_ai/core/widgets/app_error_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    AppLogger.clearBuffer();
    ErrorHandler.clearLastFailure();
  });

  group('ErrorHandler, AppLogger & ApiClient SRS §11.3 integration', () {
    test(
      'redacts secrets, MongoDB URIs, stack traces, and file paths completely',
      () {
        const raw =
            'MongoDartError at mongodb+srv://admin:pw123@cluster0.net/db '
            'Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NSJ9.sig999999 '
            'email=user@example.com #0 main (C:\\Users\\dev\\secret.dart:12)';

        final redacted = AppLogger.redactSensitive(raw);
        expect(redacted, isNot(contains('pw123')));
        expect(redacted, isNot(contains('cluster0.net')));
        expect(redacted, isNot(contains('eyJhbGci')));
        expect(redacted, isNot(contains('user@example.com')));
        expect(redacted, isNot(contains('C:\\Users\\dev')));
        expect(redacted, isNot(contains('MongoDartError')));

        final failure = ErrorHandler.handle(StateError(raw), tag: 'Test');
        expect(failure.code, 'unexpected_error');
        expect(failure.message, isNot(contains('pw123')));
        expect(failure.message, isNot(contains('mongodb')));
        expect(failure.message, isNot(contains('#0')));
        expect(ErrorHandler.lastFailure, same(failure));
        expect(AppLogger.recentEntries.last.errorCode, 'unexpected_error');
      },
    );

    test(
      'maps typed exceptions to categorized Failures with recovery guidance',
      () {
        final authFailure = ErrorHandler.handle(
          const UnauthorizedNetworkException(
            'Session expired.',
            'req_auth_401',
          ),
        );
        expect(authFailure.category, FailureCategory.authentication);
        expect(authFailure.isAuthError, isTrue);
        expect(authFailure.retryable, isFalse);
        expect(authFailure.requestId, 'req_auth_401');
        expect(authFailure.resolvedTitle, 'Session Expired');

        final timeoutFailure = ErrorHandler.handle(
          TimeoutException('timed out'),
        );
        expect(timeoutFailure.category, FailureCategory.network);
        expect(timeoutFailure.retryable, isTrue);
        expect(timeoutFailure.code, 'network_timeout');

        final socketFailure = ErrorHandler.handle(
          const SocketException(
            'Failed host lookup: internal.local (errno = 7)',
          ),
        );
        expect(socketFailure.category, FailureCategory.network);
        expect(socketFailure.message, isNot(contains('internal.local')));
        expect(socketFailure.message, isNot(contains('errno')));

        final domainFailure = ErrorHandler.handle(
          const AppException(
            'Rate limit exceeded. Please wait before retrying.',
            code: 'rate_limited',
            statusCode: 429,
            requestId: 'req_rate_429',
            retryable: true,
          ),
        );
        expect(domainFailure.category, FailureCategory.rateLimit);
        expect(domainFailure.requestId, 'req_rate_429');
        expect(domainFailure.retryable, isTrue);
      },
    );

    test('ApiClient decodes SRS §11.3 error envelope (code, message, requestId, retryable)', () async {
      HttpOverrides.global = null;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((request) async {
        request.response.statusCode = 503;
        request.response.headers.set('content-type', 'application/json');
        request.response.headers.set('x-request-id', 'req_header_503');
        request.response.write(
          jsonEncode(<String, Object?>{
            'success': false,
            'error': <String, Object?>{
              'code': 'service_unavailable',
              'message': 'AI backend is temporarily busy.',
              'requestId': 'req_body_503',
              'retryable': true,
            },
          }),
        );
        await request.response.close();
      });

      final client = ApiClient(baseUrl: 'http://127.0.0.1:${server.port}');
      try {
        await client.get('/api/v1/test-error');
        fail('Expected NetworkException');
      } on NetworkException catch (e) {
        final failure = ErrorHandler.handle(e, tag: 'ApiClientTest');
        expect(failure.code, 'service_unavailable');
        expect(failure.message, 'AI backend is temporarily busy.');
        expect(failure.requestId, 'req_body_503');
        expect(failure.retryable, isTrue);
        expect(failure.statusCode, 503);
        expect(failure.category, FailureCategory.server);
      }
    });
  });

  group('AppErrorWidget UI & diagnostics presentation', () {
    Future<void> pumpErrorWidget(
      WidgetTester tester, {
      required Widget child,
      ThemeMode themeMode = ThemeMode.dark,
    }) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: child,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'AppErrorWidget.fromFailure renders status strip, waveform, recovery guidance, ref ID, and actions',
      (tester) async {
        var retried = false;
        var openedDiagnostics = false;
        var dismissed = false;

        const failure = Failure(
          message: 'Cadence AI servers are temporarily busy.',
          code: 'service_unavailable',
          requestId: 'req_diag_9921',
          retryable: true,
          statusCode: 503,
          category: FailureCategory.server,
        );

        await pumpErrorWidget(
          tester,
          child: AppErrorWidget.fromFailure(
            failure,
            onRetry: () => retried = true,
            onOpenDiagnostics: () => openedDiagnostics = true,
            onDismiss: () => dismissed = true,
          ),
        );

        expect(find.text('SERVICE_UNAVAILABLE'), findsOneWidget);
        expect(find.text('RETRYABLE'), findsOneWidget);
        expect(find.text('Service Temporarily Unavailable'), findsOneWidget);
        expect(
          find.text('Cadence AI servers are temporarily busy.'),
          findsOneWidget,
        );
        expect(find.text('Ref ID: req_diag_9921'), findsOneWidget);

        await tester.tap(find.byKey(const Key('app_error_retry_button')));
        await tester.tap(find.byKey(const Key('app_error_diagnostics_button')));
        await tester.tap(find.byKey(const Key('app_error_dismiss_button')));
        await tester.pumpAndSettle();

        expect(retried, isTrue);
        expect(openedDiagnostics, isTrue);
        expect(dismissed, isTrue);
      },
    );

    testWidgets(
      'AppErrorWidget sanitizes leaked secrets in raw message and renders Sign In CTA for auth failures',
      (tester) async {
        var signedIn = false;

        await pumpErrorWidget(
          tester,
          themeMode: ThemeMode.light,
          child: Column(
            children: <Widget>[
              const AppErrorWidget(
                message: 'mongodb://admin:secret@db.internal/cadence',
              ),
              const SizedBox(height: 16),
              AppErrorWidget.fromFailure(
                const Failure(
                  message: 'Your session expired.',
                  code: 'unauthorized',
                  retryable: false,
                  statusCode: 401,
                  category: FailureCategory.authentication,
                ),
                onSignIn: () => signedIn = true,
              ),
            ],
          ),
        );

        expect(find.textContaining('mongodb://'), findsNothing);
        expect(find.textContaining('secret@db'), findsNothing);
        expect(find.text('ACTION REQ.'), findsOneWidget);
        await tester.tap(find.byKey(const Key('app_error_sign_in_button')));
        await tester.pumpAndSettle();
        expect(signedIn, isTrue);
      },
    );
  });
}
