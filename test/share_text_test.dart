import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/features/chats/composer_drafts.dart';
import 'package:meshbase/features/chats/share_text_page.dart';

void main() {
  testWidgets('shared text waits for manual destination and preserves draft', (
    tester,
  ) async {
    final model = AppModel();
    final radio = RadioController(model);
    ComposerDrafts.write('channel:0', 'previous');
    addTearDown(ComposerDrafts.clearAll);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.light(),
        home: ShareTextPage(radio: radio, text: 'external'),
      ),
    );
    expect(find.text('Add a chat contact or channel first.'), findsOneWidget);
    model.ensureChannel(
      const ChatChannelView(id: '0', name: 'Public', hash: 0),
    );
    await tester.pumpAndSettle();
    expect(ComposerDrafts.read('channel:0'), 'previous');
    await tester.tap(find.text('Append to existing draft'));
    await tester.pumpAndSettle();
    expect(ComposerDrafts.read('channel:0'), 'previous\nexternal');
    expect(model.queuedCount, 0);
  });
}
