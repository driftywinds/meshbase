import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/features/tools/field_awake.dart';

void main() {
  const channel = MethodChannel('com.dw.meshbase/field');
  const page = Scaffold(body: Text('Field'));

  testWidgets('stays off by default and follows toggle, route and lifecycle', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return null;
    });
    final enabled = ValueNotifier(false);
    addTearDown(enabled.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<bool>(
          valueListenable: enabled,
          builder: (_, value, _) => FieldAwake(enabled: value, child: page),
        ),
      ),
    );
    expect(calls, isEmpty);
    enabled.value = true;
    await tester.pumpAndSettle();
    expect(calls.single.arguments, true);
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())),
    );
    await tester.pumpAndSettle();
    expect(calls.last.arguments, false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(calls, hasLength(2));
    nav.pop();
    await tester.pumpAndSettle();
    expect(calls.last.arguments, true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(calls.last.arguments, false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(calls.last.arguments, true);
    enabled.value = false;
    await tester.pumpAndSettle();
    expect(calls.last.arguments, false);
    enabled.value = true;
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(calls.map((call) => call.arguments), [
      true,
      false,
      true,
      false,
      true,
      false,
      true,
      false,
    ]);
    expect(calls.map((call) => call.method), everyElement('keepScreenAwake'));
  });

  testWidgets(
    'missing platform support reports failure without losing Field mode',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      var failures = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        _,
      ) async {
        throw MissingPluginException();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: FieldAwake(
            enabled: true,
            onError: () => failures++,
            child: page,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Field'), findsOneWidget);
      expect(failures, 1);
      expect(find.text('Couldn’t change the screen timeout.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'late errors from an earlier request cannot undo a newer toggle',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      var failures = 0;
      final pending = Completer<void>();
      var requests = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (++requests == 1) {
          await pending.future;
          throw PlatformException(code: 'old');
        }
        return null;
      });
      Widget app(bool enabled) => MaterialApp(
        home: FieldAwake(
          enabled: enabled,
          onError: () => failures++,
          child: page,
        ),
      );
      await tester.pumpWidget(app(true));
      await tester.pumpWidget(app(false));
      await tester.pumpWidget(app(true));
      pending.complete();
      await tester.pump();
      expect(requests, 3);
      expect(failures, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
