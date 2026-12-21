import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/contact_qr.dart';
import 'package:meshbase/features/chats/share_contact_picker.dart';

void main() {
  final c = ContactView(
    id: 'test',
    name: 'Radio',
    localName: 'Private',
    type: ContactType.sensor,
    publicKeyHex: 'ab' * 32,
  );
  test(
    'card uses public radio data, never a local alias or multipart text',
    () {
      final uri = contactLink(c, 160)!;
      final data = parseContactQr(uri).data!;
      expect(data.name, 'Radio');
      expect(data.type, 4);
      expect(data.publicKeyHex, c.publicKeyHex);
      expect(contactLink(c, uri.length - 1), isNull);
    },
  );
  testWidgets('picker searches and confirms before returning a card', (
    tester,
  ) async {
    String? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                chosen = await Navigator.push(
                  context,
                  MaterialPageRoute<String>(
                    builder: (_) => ShareContactPicker(
                      contacts: [c],
                      destination: 'Public',
                      budget: 160,
                    ),
                  ),
                );
              },
              child: const Text('Pick'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.pump();
    expect(find.text('No matching contacts'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'radio');
    await tester.pump();
    await tester.tap(find.text('Private'));
    await tester.pumpAndSettle();
    expect(find.text('Send to Public?'), findsOneWidget);
    expect(chosen, isNull);
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(chosen, contactLink(c, 160));
  });
}
