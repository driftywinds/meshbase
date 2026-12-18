import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/channel_notifications.dart';

void main() {
  group('bracketed mentions', () {
    test('match @[name] literally anywhere and case-insensitively', () {
      expect(
        channelBodyMentionsLocalNode('hey @[drifty] there', 'drifty'),
        isTrue,
      );
      expect(channelBodyMentionsLocalNode('@[DRIFTY]', 'drifty'), isTrue);
      expect(channelBodyMentionsLocalNode('x@[drifty]y', 'drifty'), isTrue);
      expect(channelBodyMentionsLocalNode('@[drifty', 'drifty'), isFalse);
      expect(channelBodyMentionsLocalNode('hey @drifty', 'drifty'), isTrue);
    });

    test('a bracketed token with a different name does not match', () {
      expect(
        channelBodyMentionsLocalNode('hey @[goreth] there', 'drifty'),
        isFalse,
      );
      expect(
        channelBodyMentionsLocalNode('hey @[drifty2] there', 'drifty'),
        isFalse,
      );
    });
  });

  group('plain mentions', () {
    test('match @name at a word boundary', () {
      expect(channelBodyMentionsLocalNode('@drifty', 'drifty'), isTrue);
      expect(
        channelBodyMentionsLocalNode('hey @drifty, how are you', 'drifty'),
        isTrue,
      );
      expect(channelBodyMentionsLocalNode('hey @drifty!', 'drifty'), isTrue);
      expect(
        channelBodyMentionsLocalNode('hey @drifty\nnext', 'drifty'),
        isTrue,
      );
      expect(channelBodyMentionsLocalNode('hey @drifty-', 'drifty'), isTrue);
      expect(channelBodyMentionsLocalNode('hey @drifty😀', 'drifty'), isTrue);
      expect(channelBodyMentionsLocalNode('hey @DRiFtY', 'drifty'), isTrue);
    });

    test('match only when the name has no adjacent letter, digit or _', () {
      expect(channelBodyMentionsLocalNode('hey @driftyx', 'drifty'), isFalse);
      expect(channelBodyMentionsLocalNode('hey x@drifty', 'drifty'), isFalse);
      expect(channelBodyMentionsLocalNode('hey _@drifty', 'drifty'), isFalse);
      expect(channelBodyMentionsLocalNode('hey @drifty_', 'drifty'), isFalse);
      expect(channelBodyMentionsLocalNode('hey @drifty3', 'drifty'), isFalse);
      expect(
        channelBodyMentionsLocalNode('mail bob@drifty.com', 'drifty'),
        isFalse,
      );
    });

    test('Unicode letters and digits block the boundary', () {
      expect(channelBodyMentionsLocalNode('hey @driftyé', 'drifty'), isFalse);
      expect(channelBodyMentionsLocalNode('hey é@drifty', 'drifty'), isFalse);
      expect(channelBodyMentionsLocalNode('hey @drifty中', 'drifty'), isFalse);
      expect(channelBodyMentionsLocalNode('hey 中@drifty', 'drifty'), isFalse);
      expect(channelBodyMentionsLocalNode('hey @drifty٣', 'drifty'), isFalse);
      expect(channelBodyMentionsLocalNode('hey @drifty😀', 'drifty'), isTrue);
    });

    test('spaces and regex characters in a name are literal', () {
      const name = 'A.B (ops)+';
      expect(channelBodyMentionsLocalNode('ping @[A.B (ops)+]', name), isTrue);
      expect(channelBodyMentionsLocalNode('ping @a.b (ops)+ ok', name), isTrue);
      expect(channelBodyMentionsLocalNode('ping @A.B (ops)+!', name), isTrue);
      expect(channelBodyMentionsLocalNode('ping @A.B (ops)+x', name), isFalse);
      // Regex wildcards must not make a different name match.
      expect(channelBodyMentionsLocalNode('ping @AxB (ops)+', name), isFalse);
      expect(channelBodyMentionsLocalNode('ping @[AxB (ops)+]', name), isFalse);
    });

    test('spaces in a plain name are literal', () {
      expect(channelBodyMentionsLocalNode('hi @John Doe!', 'John Doe'), isTrue);
      expect(channelBodyMentionsLocalNode('hi @John', 'John Doe'), isFalse);
    });

    test('Unicode local names match case-insensitively', () {
      expect(channelBodyMentionsLocalNode('hey @[Zoë]', 'Zoë'), isTrue);
      expect(channelBodyMentionsLocalNode('hey @zoë', 'Zoë'), isTrue);
      expect(channelBodyMentionsLocalNode('hey @zoëx', 'Zoë'), isFalse);
      expect(channelBodyMentionsLocalNode('hey @[中本]!', '中本'), isTrue);
      expect(channelBodyMentionsLocalNode('hey @中本!', '中本'), isTrue);
    });
  });

  group('empty and spoofable input', () {
    test('a missing or empty local name never matches', () {
      for (final self in <String>['', '   ', '\t']) {
        expect(channelBodyMentionsLocalNode('hey @[drifty]', self), isFalse);
        expect(channelBodyMentionsLocalNode('hey @drifty', self), isFalse);
        expect(channelBodyMentionsLocalNode('@[]', self), isFalse);
      }
      expect(
        channelBodyMentionsLocalNode('hey @[drifty]', '  drifty  '),
        isTrue,
      );
    });

    test('an empty body never matches', () {
      expect(channelBodyMentionsLocalNode('', 'drifty'), isFalse);
    });

    test('a matching body is only text and carries no proof', () {
      // The function cannot verify a sender: the same body matches whoever
      // claims to have sent it. Routing tests cover the claimed sender name
      // being kept out of the match.
      expect(
        channelBodyMentionsLocalNode('claimed by anyone: @[drifty]', 'drifty'),
        isTrue,
      );
      expect(
        channelBodyMentionsLocalNode('nobody mentioned you here', 'drifty'),
        isFalse,
      );
    });
  });
}
