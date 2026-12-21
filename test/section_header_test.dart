import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/mesh_widgets.dart';

void main() {
  testWidgets('TalkBack can navigate to the Mesh health heading', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: const Scaffold(body: SectionHeader('Mesh health')),
      ),
    );
    expect(
      tester.getSemantics(find.text('Mesh health')),
      isSemantics(label: 'Mesh health', isHeader: true),
    );
  });
}
