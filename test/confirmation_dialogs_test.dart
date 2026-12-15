import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/core/widgets/app_bottom_sheet.dart';
import 'package:cadence_ai/core/widgets/app_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpHost(
    WidgetTester tester, {
    required WidgetBuilder bodyBuilder,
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
        home: Scaffold(body: Builder(builder: bodyBuilder)),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('AppDialog confirmation flows', () {
    testWidgets(
      'destructive confirmation renders impact breakdown and enforces explicit acknowledgement before enabling confirm',
      (tester) async {
        bool? lastResult;

        await pumpHost(
          tester,
          bodyBuilder: (context) => Center(
            child: ElevatedButton(
              key: const Key('open_destructive_dialog'),
              onPressed: () async {
                lastResult = await AppDialog.showConfirmation(
                  context,
                  title: 'Clear Downloaded AI Stems?',
                  message: 'This permanently removes locally cached stems from this device.',
                  confirmLabel: 'Purge Stems',
                  cancelLabel: 'Keep Stems & Cancel',
                  isDestructive: true,
                  contextTag: 'Local Vault',
                  impactItems: const <AppDialogImpactItem>[
                    AppDialogImpactItem(
                      icon: Icons.delete_sweep_rounded,
                      title: '3 Downloaded AI Stems',
                      subtitle: 'Removed permanently from local storage',
                      metric: '-12.4 MB',
                      tone: AppDialogImpactTone.destructive,
                    ),
                    AppDialogImpactItem(
                      icon: Icons.verified_user_rounded,
                      title: 'Account Library Safe',
                      subtitle: 'Synced playlists remain intact',
                      metric: 'Intact',
                      tone: AppDialogImpactTone.safe,
                    ),
                  ],
                  acknowledgementLabel: 'I understand removed stems require network access to re-download.',
                  requireAcknowledgement: true,
                  confirmButtonKey: const Key('confirm_purge_btn'),
                  cancelButtonKey: const Key('cancel_purge_btn'),
                  acknowledgementKey: const Key('ack_purge_check'),
                );
              },
              child: const Text('Open'),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open_destructive_dialog')));
        await tester.pumpAndSettle();

        expect(find.text('IRREVERSIBLE OPERATION'), findsOneWidget);
        expect(find.text('Clear Downloaded AI Stems?'), findsOneWidget);
        expect(find.text('3 Downloaded AI Stems'), findsOneWidget);
        expect(find.text('-12.4 MB'), findsOneWidget);
        expect(find.text('Account Library Safe'), findsOneWidget);

        // Confirm button is disabled until checkbox is explicitly checked.
        final confirmButtonBefore = tester.widget<FilledButton>(
          find.byKey(const Key('confirm_purge_btn')),
        );
        expect(confirmButtonBefore.onPressed, isNull);

        await tester.tap(find.byKey(const Key('confirm_purge_btn')));
        await tester.pumpAndSettle();
        expect(find.text('Clear Downloaded AI Stems?'), findsOneWidget);
        expect(lastResult, isNull);

        // Check acknowledgement box -> confirm button becomes active.
        await tester.tap(find.byKey(const Key('ack_purge_check')));
        await tester.pumpAndSettle();
        final confirmButtonAfter = tester.widget<FilledButton>(
          find.byKey(const Key('confirm_purge_btn')),
        );
        expect(confirmButtonAfter.onPressed, isNotNull);

        // Cancel returns false even when acknowledged.
        await tester.tap(find.byKey(const Key('cancel_purge_btn')));
        await tester.pumpAndSettle();
        expect(lastResult, isFalse);

        // Re-open, acknowledge, and confirm -> returns true.
        await tester.tap(find.byKey(const Key('open_destructive_dialog')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('ack_purge_check')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm_purge_btn')));
        await tester.pumpAndSettle();
        expect(lastResult, isTrue);
      },
    );

    testWidgets(
      'showQueueOverwrite returns append, replace, and cancel cleanly for active and empty queues',
      (tester) async {
        QueueOverwriteAction? lastAction;
        var hasExisting = true;

        await pumpHost(
          tester,
          themeMode: ThemeMode.light,
          bodyBuilder: (context) => Center(
            child: ElevatedButton(
              key: const Key('open_queue_dialog'),
              onPressed: () async {
                lastAction = await AppDialog.showQueueOverwrite(
                  context,
                  title: 'Replace Current Live Queue?',
                  message: 'Choose whether to append or replace your active playback queue.',
                  hasExistingQueue: hasExisting,
                  statusTag: hasExisting ? '4 in Queue' : null,
                  appendButtonKey: const Key('queue_append_btn'),
                  replaceButtonKey: const Key('queue_replace_btn'),
                  cancelButtonKey: const Key('queue_cancel_btn'),
                );
              },
              child: const Text('Queue'),
            ),
          ),
        );

        // 1. Append
        await tester.tap(find.byKey(const Key('open_queue_dialog')));
        await tester.pumpAndSettle();
        expect(find.text('LIVE QUEUE OVERWRITE'), findsOneWidget);
        expect(find.text('4 in Queue'), findsOneWidget);
        await tester.tap(find.byKey(const Key('queue_append_btn')));
        await tester.pumpAndSettle();
        expect(lastAction, QueueOverwriteAction.append);

        // 2. Replace
        await tester.tap(find.byKey(const Key('open_queue_dialog')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('queue_replace_btn')));
        await tester.pumpAndSettle();
        expect(lastAction, QueueOverwriteAction.replace);

        // 3. Cancel
        await tester.tap(find.byKey(const Key('open_queue_dialog')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('queue_cancel_btn')));
        await tester.pumpAndSettle();
        expect(lastAction, QueueOverwriteAction.cancel);

        // 4. Empty queue -> single Load Queue action
        hasExisting = false;
        await tester.tap(find.byKey(const Key('open_queue_dialog')));
        await tester.pumpAndSettle();
        expect(find.text('Load Queue'), findsOneWidget);
        expect(find.text('Append to Queue'), findsNothing);
        await tester.tap(find.text('Load Queue'));
        await tester.pumpAndSettle();
        expect(lastAction, QueueOverwriteAction.replace);
      },
    );
  });

  group('AppBottomSheet confirmation and modal flows', () {
    testWidgets(
      'AppBottomSheet.showConfirmation enforces acknowledgement and returns confirm/cancel states',
      (tester) async {
        bool? sheetResult;

        await pumpHost(
          tester,
          bodyBuilder: (context) => Center(
            child: ElevatedButton(
              key: const Key('open_confirm_sheet'),
              onPressed: () async {
                sheetResult = await AppBottomSheet.showConfirmation(
                  context,
                  title: 'Clear Local Cache?',
                  message: 'Removes cached temporary files from device memory.',
                  confirmLabel: 'Clear Cache',
                  isDestructive: true,
                  acknowledgementLabel:
                      'I understand temporary cache will clear.',
                  requireAcknowledgement: true,
                  confirmButtonKey: const Key('sheet_confirm_btn'),
                  cancelButtonKey: const Key('sheet_cancel_btn'),
                  acknowledgementKey: const Key('sheet_ack_check'),
                );
              },
              child: const Text('Open Sheet'),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open_confirm_sheet')));
        await tester.pumpAndSettle();

        expect(find.text('Clear Local Cache?'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(find.byKey(const Key('sheet_confirm_btn')))
              .onPressed,
          isNull,
        );

        await tester.tap(find.byKey(const Key('sheet_ack_check')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sheet_confirm_btn')));
        await tester.pumpAndSettle();
        expect(sheetResult, isTrue);

        // Re-open and cancel
        await tester.tap(find.byKey(const Key('open_confirm_sheet')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sheet_cancel_btn')));
        await tester.pumpAndSettle();
        expect(sheetResult, isFalse);
      },
    );

    testWidgets(
      'AppBottomSheet.showQueueOverwrite returns append and replace cleanly',
      (tester) async {
        QueueOverwriteAction? sheetAction;

        await pumpHost(
          tester,
          bodyBuilder: (context) => Center(
            child: ElevatedButton(
              key: const Key('open_queue_sheet'),
              onPressed: () async {
                sheetAction = await AppBottomSheet.showQueueOverwrite(
                  context,
                  title: 'Replace Active Queue?',
                  message: 'Append or replace tracks in your active session.',
                  hasExistingQueue: true,
                  appendButtonKey: const Key('sheet_append_btn'),
                  replaceButtonKey: const Key('sheet_replace_btn'),
                );
              },
              child: const Text('Open Queue Sheet'),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open_queue_sheet')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sheet_append_btn')));
        await tester.pumpAndSettle();
        expect(sheetAction, QueueOverwriteAction.append);

        await tester.tap(find.byKey(const Key('open_queue_sheet')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sheet_replace_btn')));
        await tester.pumpAndSettle();
        expect(sheetAction, QueueOverwriteAction.replace);
      },
    );
  });
}
