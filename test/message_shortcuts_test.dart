import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/features/chats/message_shortcuts.dart';

void main() {
  testWidgets('coordinates preview only on tap and reject invalid locations', (
    tester,
  ) async {
    double? latitude;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageShortcuts(
            text: '12.345, -44.321 or 91.00, 12.00',
            channels: [],
            current: '',
            open: null,
            preview: (p) => latitude = p.latitude,
            outbound: true,
          ),
        ),
      ),
    );
    expect(latitude, isNull);
    expect(find.byType(ActionChip), findsOneWidget);
    await tester.tap(find.text('12.345, -44.321'));
    expect(latitude, 12.345);
  });
  const local = ChatChannelView(id: '3', name: '#field', hash: 1);
  test('only unique joined channels outside current chat are linked', () {
    for (final text in [
      'https://example.org/#field',
      '#fieldwork',
      '#FIELD',
      'a#field',
      '#unknown',
    ]) {
      expect(linkedChannels(text, [local], ''), isEmpty);
    }
    expect(linkedChannels('#field', [local], local.key), isEmpty);
    expect(linkedChannels('#field', [local, local], ''), isEmpty);
    expect(linkedChannels('try (#field), #field!', [local], ''), [local]);
  });
  testWidgets('tap uses the slot key', (tester) async {
    String? destination;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageShortcuts(
            text: 'see #field',
            channels: [local],
            current: '',
            open: (key) => destination = key,
            outbound: false,
          ),
        ),
      ),
    );
    await tester.tap(find.text('#field'));
    expect(destination, 'channel:3');
  });
}
