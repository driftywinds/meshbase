import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/heard_node.dart';

void main() {
  test(
    'only locally observed adverts in the last day count toward mesh health',
    () {
      final now = DateTime.utc(2026, 1, 21, 12);
      final clock = now.millisecondsSinceEpoch ~/ 1000;
      HeardNode node(
        String key,
        int age, {
        bool seen = true,
        ContactType type = ContactType.repeater,
      }) => HeardNode(
        radioId: 'radio',
        publicKeyHex: key,
        appObserved: seen,
        type: type,
        firstObservedAt: clock - age,
        lastObservedAt: clock - age,
      );
      final model = AppModel(
        heardNodes: [
          node('r', 0),
          node('chat', 86399, type: ContactType.chat),
          node('expired', 86400),
          node('future', -1),
          node('saved', 300, seen: false),
        ],
      );
      expect(model.advertActivity(now), (nodes: 2, repeaters: 1));
      model.putHeardNode(node('r', 86401));
      expect(model.advertActivity(now), (nodes: 1, repeaters: 0));
      expect(model.advertActivity(now.add(const Duration(days: 2))), (
        nodes: 0,
        repeaters: 0,
      ));
    },
  );
}
