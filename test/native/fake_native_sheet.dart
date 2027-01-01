import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myt_flutter/ui/native/native_ui.dart';

/// Plays iOS's side of lib/ui/native/native_sheet.dart.
class FakeNativeSheet {
  FakeNativeSheet() {
    _messenger.setMockMethodCallHandler(NativeUi.channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'showSheet':
          if (refuses) throw PlatformException(code: 'cannot_present');
          // Made inside the test's zone, or its answer never arrives.
          final gone = _gone = Completer<void>();
          await gone.future;
        case 'closeSheet':
          dragAway();
      }
      return null;
    });
  }

  static TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final calls = <MethodCall>[];
  bool refuses = false;
  Completer<void>? _gone;

  bool get isUp => _gone != null;
  List<String> get methods => [for (final c in calls) c.method];

  /// What the sheet shows now.
  Map<Object?, Object?> get spec => calls
      .lastWhere((c) => c.method == 'showSheet' || c.method == 'updateSheet')
      .arguments as Map<Object?, Object?>;

  List<Map<Object?, Object?>> get rows => [
        for (final s in spec['sections'] as List)
          for (final r in (s as Map)['rows'] as List) r as Map<Object?, Object?>,
      ];

  List<Object?> get titles => [for (final r in rows) r['title']];
  Map<Object?, Object?> row(String id) => rows.firstWhere((r) => r['id'] == id);
  Map<Object?, Object?> action(String id) => (spec['actions'] as List)
      .cast<Map<Object?, Object?>>()
      .firstWhere((a) => a['id'] == id);

  /// The member touches something.
  Future<void> event(String id, [Object? value]) =>
      _messenger.handlePlatformMessage(
        NativeUi.channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('sheetEvent', {'id': id, 'value': value}),
        ),
        (_) {},
      );

  void dragAway() {
    _gone?.complete();
    _gone = null;
  }

  void dispose() => _messenger.setMockMethodCallHandler(NativeUi.channel, null);
}

/// The played iOS answers over a few turns, with no frame scheduled.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
