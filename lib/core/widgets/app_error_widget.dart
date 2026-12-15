import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../errors/error_handler.dart';
import '../errors/failure.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Displays a sanitized, Stitch-aligned Cadence AI error presentation with
/// recovery guidance, optional correlation `requestId`, retry action, and
/// diagnostics shortcut (Stitch `cadence_ai_error_diagnostics`, SRS §11.3).
///
/// Backwards-compatible with `AppErrorWidget(message: ..., onRetry: ...)`, and
/// supports structured [Failure] rendering via [AppErrorWidget.fromFailure].
class AppErrorWidget extends StatelessWidget {
  const AppErrorWidget({
    super.key,
    required this.message,
    this.onRetry,
    this.title,
    this.code,
    this.requestId,
    this.recoveryGuidance,
    this.retryable = true,
    this.retryLabel = 'Retry',
    this.onOpenDiagnostics,
    this.onSignIn,
    this.onDismiss,
    this.showWaveform = false,
    this.compact = false,
    this.framed = false,
  });

  /// Constructs an [AppErrorWidget] directly from a sanitized [Failure].
  factory AppErrorWidget.fromFailure(
    Failure failure, {
    Key? key,
    VoidCallback? onRetry,
    VoidCallback? onOpenDiagnostics,
    VoidCallback? onSignIn,
    VoidCallback? onDismiss,
    bool showWaveform = true,
    bool compact = false,
    bool framed = true,
    String retryLabel = 'Retry',
  }) {
    return AppErrorWidget(
      key: key,
      message: failure.message,
      title: failure.resolvedTitle,
      code: failure.displayCode,
      requestId: failure.requestId,
      recoveryGuidance: failure.resolvedRecoveryGuidance,
      retryable: failure.retryable,
      retryLabel: retryLabel,
      onRetry: onRetry,
      onOpenDiagnostics: onOpenDiagnostics,
      onSignIn: failure.isAuthError ? onSignIn : null,
      onDismiss: onDismiss,
      showWaveform: showWaveform,
      compact: compact,
      framed: framed,
    );
  }

  final String message;
  final VoidCallback? onRetry;
  final String? title;
  final String? code;
  final String? requestId;
  final String? recoveryGuidance;
  final bool retryable;
  final String retryLabel;
  final VoidCallback? onOpenDiagnostics;
  final VoidCallback? onSignIn;
  final VoidCallback? onDismiss;
  final bool showWaveform;
  final bool compact;
  final bool framed;

  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderSubtle = Color(0xFF494454);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _signalGreen = Color(0xFF4AE176);
  static const Color _errorRose = Color(0xFFFFB4AB);
  static const Color _onError = Color(0xFF690005);
  static const Color _errorContainer = Color(0xFF93000A);
  static const Color _onErrorContainer = Color(0xFFFFDAD6);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _textMuted = Color(0xFF958EA0);

  bool get _useRichCard =>
      framed ||
      showWaveform ||
      (code != null && code!.trim().isNotEmpty) ||
      (recoveryGuidance != null && recoveryGuidance!.trim().isNotEmpty) ||
      (requestId != null && requestId!.trim().isNotEmpty) ||
      onOpenDiagnostics != null ||
      onSignIn != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final safeMessage = ErrorHandler.sanitizeUserMessage(
      message,
      fallback: 'Something went wrong while completing your request.',
    );

    if (!_useRichCard) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(
            compact ? AppDimensions.md : AppDimensions.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color:
                      (isDark
                              ? _errorContainer
                              : theme.colorScheme.errorContainer)
                          .withValues(alpha: isDark ? 0.45 : 0.8),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.error_outline_rounded,
                  size: 24,
                  color: isDark ? _errorRose : theme.colorScheme.error,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                safeMessage,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: isDark ? _textPrimary : theme.colorScheme.onSurface,
                  height: 1.45,
                ),
              ),
              if (onRetry != null) ...<Widget>[
                const SizedBox(height: AppDimensions.md),
                FilledButton.icon(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(retryLabel),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final resolvedTitle = (title != null && title!.trim().isNotEmpty)
        ? title!
        : 'Something Went Wrong';
    final displayCode = (code != null && code!.trim().isNotEmpty)
        ? code!.trim().toUpperCase()
        : 'ERROR';

    return Container(
      padding: EdgeInsets.all(compact ? 14 : 16),
      decoration: BoxDecoration(
        color: isDark ? _surfaceContainer : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? _borderSubtle.withValues(alpha: 0.4)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Crimson status telemetry strip matching Stitch error_diagnostics
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? _errorContainer
                  : theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.warning_amber_rounded,
                  size: 18,
                  color: isDark
                      ? _errorRose
                      : theme.colorScheme.onErrorContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    displayCode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: isDark
                          ? _onErrorContainer
                          : theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? _errorRose : theme.colorScheme.error,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    retryable ? 'RETRYABLE' : 'ACTION REQ.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: isDark ? _onError : theme.colorScheme.onError,
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (showWaveform) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              height: compact ? 60 : 76,
              decoration: BoxDecoration(
                color: isDark
                    ? _surfaceLowest
                    : theme.colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const CustomPaint(
                painter: _BrokenWaveformPainter(),
                child: SizedBox.expand(),
              ),
            ),
          ],

          const SizedBox(height: 12),
          Text(
            resolvedTitle,
            style: theme.textTheme.titleLarge?.copyWith(
              fontFamily: AppFonts.display,
              fontWeight: FontWeight.w700,
              color: isDark ? _textPrimary : theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            safeMessage,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark
                  ? _textSecondary
                  : theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),

          if (recoveryGuidance != null &&
              recoveryGuidance!.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? _surfaceLowest
                    : theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.build_circle_outlined,
                    size: 16,
                    color: isDark ? _primaryViolet : theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      recoveryGuidance!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? _textSecondary
                            : theme.colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (requestId != null && requestId!.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Ref ID: ${requestId!.trim()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isDark
                          ? _textMuted
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                InkWell(
                  key: const Key('app_error_copy_request_id'),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: requestId!.trim()));
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        const SnackBar(
                          content: Text('Reference ID copied to clipboard.'),
                        ),
                      );
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.copy_rounded,
                          size: 13,
                          color: isDark
                              ? _primaryViolet
                              : theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Copy ID',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isDark
                                ? _primaryViolet
                                : theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],

          if (onRetry != null ||
              onSignIn != null ||
              onOpenDiagnostics != null ||
              onDismiss != null) ...<Widget>[
            const SizedBox(height: 14),
            if (onSignIn != null)
              SizedBox(
                height: 46,
                child: FilledButton.icon(
                  key: const Key('app_error_sign_in_button'),
                  onPressed: onSignIn,
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: const Text(
                    'Sign In Again',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              )
            else if (onRetry != null)
              SizedBox(
                height: 46,
                child: FilledButton.icon(
                  key: const Key('app_error_retry_button'),
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryViolet,
                    foregroundColor: _onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(
                    retryLabel,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            if (onOpenDiagnostics != null || onDismiss != null) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  if (onOpenDiagnostics != null)
                    Expanded(
                      child: SizedBox(
                        height: 42,
                        child: FilledButton.tonalIcon(
                          key: const Key('app_error_diagnostics_button'),
                          onPressed: onOpenDiagnostics,
                          style: FilledButton.styleFrom(
                            backgroundColor: isDark
                                ? _surfaceHigh
                                : theme.colorScheme.surfaceContainerHighest,
                            foregroundColor: isDark
                                ? _textPrimary
                                : theme.colorScheme.onSurface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(
                            Icons.troubleshoot_rounded,
                            size: 17,
                          ),
                          label: const Text(
                            'Diagnostics',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  if (onOpenDiagnostics != null && onDismiss != null)
                    const SizedBox(width: 8),
                  if (onDismiss != null)
                    TextButton(
                      key: const Key('app_error_dismiss_button'),
                      onPressed: onDismiss,
                      child: const Text('Dismiss'),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Native Flutter waveform interruption graphic matching Stitch
/// `cadence_ai_error_diagnostics` (nominal emerald wave -> ruptured coral
/// signal -> dashed recovery line).
class _BrokenWaveformPainter extends CustomPainter {
  const _BrokenWaveformPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final w = size.width;

    // 1. Nominal emerald segment
    final okPaint = Paint()
      ..color = AppErrorWidget._signalGreen.withValues(alpha: 0.65)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final okPath = Path()
      ..moveTo(w * 0.04, midY)
      ..lineTo(w * 0.11, midY)
      ..lineTo(w * 0.14, midY - size.height * 0.16)
      ..lineTo(w * 0.17, midY + size.height * 0.18)
      ..lineTo(w * 0.20, midY - size.height * 0.20)
      ..lineTo(w * 0.23, midY + size.height * 0.11)
      ..lineTo(w * 0.26, midY)
      ..lineTo(w * 0.32, midY);
    canvas.drawPath(okPath, okPaint);

    // 2. Ruptured coral pulses
    final errPaint = Paint()
      ..color = AppErrorWidget._errorRose
      ..strokeWidth = 2.3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final leftBreak = Path()
      ..moveTo(w * 0.35, midY)
      ..lineTo(w * 0.38, midY - size.height * 0.30)
      ..lineTo(w * 0.41, midY + size.height * 0.34)
      ..lineTo(w * 0.44, midY - size.height * 0.36)
      ..lineTo(w * 0.46, midY);
    canvas.drawPath(leftBreak, errPaint);

    final rightBreak = Path()
      ..moveTo(w * 0.54, midY)
      ..lineTo(w * 0.57, midY + size.height * 0.28)
      ..lineTo(w * 0.60, midY - size.height * 0.24)
      ..lineTo(w * 0.63, midY + size.height * 0.20)
      ..lineTo(w * 0.66, midY);
    canvas.drawPath(rightBreak, errPaint);

    final dotPaint = Paint()..color = AppErrorWidget._errorRose;
    canvas.drawCircle(Offset(w * 0.46, midY), 3.2, dotPaint);
    canvas.drawCircle(Offset(w * 0.54, midY), 3.2, dotPaint);

    // 3. Dashed flatline recovery segment
    final dashPaint = Paint()
      ..color = AppErrorWidget._textMuted.withValues(alpha: 0.45)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    var x = w * 0.70;
    while (x < w * 0.96) {
      final endX = (x + 6).clamp(0.0, w * 0.96);
      canvas.drawLine(Offset(x, midY), Offset(endX, midY), dashPaint);
      x += 12;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
