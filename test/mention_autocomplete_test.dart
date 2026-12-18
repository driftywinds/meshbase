import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/mention_autocomplete.dart';

MentionQuery? queryAt(String text, int cursor) =>
    findMentionQuery(text, selectionStart: cursor, selectionEnd: cursor);

void main() {
  group('findMentionQuery', () {
    test('triggers after @ at text start or after whitespace', () {
      expect(queryAt('@al', 3)?.query, 'al');
      expect(queryAt('@al', 3)?.start, 0);
      expect(queryAt('@al', 3)?.end, 3);
      expect(queryAt('hi @al', 6)?.query, 'al');
      expect(queryAt('hi @al', 6)?.start, 3);
      expect(queryAt('hi\n@bo', 6)?.query, 'bo');
      expect(queryAt('hi\t@bo', 6)?.query, 'bo');
      // Just the @ opens the list with an empty query.
      expect(queryAt('@', 1)?.query, '');
      expect(queryAt('hi @', 4)?.query, '');
    });

    test('dismisses on space, newline and brackets', () {
      expect(queryAt('@al ice', 7), isNull);
      expect(queryAt('@al\nice', 7), isNull);
      expect(queryAt('@[al', 4), isNull);
      expect(queryAt('@al]', 4), isNull);
      expect(queryAt('@[Alice] ', 9), isNull);
      expect(queryAt('@[Alice] ', 8), isNull);
    });

    test('dismisses a mid-word @', () {
      expect(queryAt('hi@al', 5), isNull);
      expect(queryAt('hi(@al', 6), isNull);
      expect(queryAt('a@b@cd', 6), isNull);
    });

    test('dismisses a non-collapsed selection or invalid caret', () {
      expect(
        findMentionQuery('@al', selectionStart: 1, selectionEnd: 3),
        isNull,
      );
      expect(
        findMentionQuery('@al', selectionStart: 3, selectionEnd: 1),
        isNull,
      );
      expect(queryAt('@al', 0), isNull);
      expect(queryAt('@al', -1), isNull);
      expect(queryAt('@al', 4), isNull);
    });

    test('finds a later mention after a completed earlier token', () {
      expect(queryAt('@[Alice] @bo', 12)?.query, 'bo');
      expect(queryAt('@[Alice] @bo', 12)?.start, 9);
    });

    test('reads the token the caret is inside, not the last token', () {
      expect(queryAt('@al @bo', 3)?.query, 'al');
      expect(queryAt('@al @bo', 3)?.start, 0);
    });
  });

  group('mentionSuggestions', () {
    test('recent inbound senders come before contacts, then fuzzy ranks', () {
      final names = mentionSuggestions(
        query: 'ali',
        recentInboundSenders: <String>['Malice'],
        contactNames: <String>[
          'Alice',
          'Alina',
          'Alicia',
          'Axxlxxixx',
          'Bob',
          'Al',
        ],
        localNodeName: 'drifty',
      );
      expect(names, <String>[
        'Malice',
        'Alice',
        'Alina',
        'Alicia',
        'Axxlxxixx',
      ]);
    });

    test('ranks prefix, substring, then subsequence with tighter spans', () {
      final names = mentionSuggestions(
        query: 'ali',
        recentInboundSenders: const <String>[],
        contactNames: <String>[
          'Axxlxxixx',
          'Malice',
          'Alice',
          'Axlixx',
          'Alina',
        ],
        localNodeName: '',
      );
      expect(names, <String>[
        'Alice',
        'Alina',
        'Malice',
        'Axlixx',
        'Axxlxxixx',
      ]);
    });

    test('matches case-insensitively and dedupes keeping the first source', () {
      final names = mentionSuggestions(
        query: 'ANN',
        recentInboundSenders: <String>[' Anne ', 'anne', 'Anna'],
        contactNames: <String>['ANNE', 'Anna', 'Bob'],
        localNodeName: '',
      );
      expect(names, <String>['Anne', 'Anna']);
    });

    test('excludes the local node by trimmed case-insensitive name', () {
      final names = mentionSuggestions(
        query: '',
        recentInboundSenders: <String>['drifty', 'DRIFTY', 'Drifty '],
        contactNames: <String>['Drifty', 'Drifty2'],
        localNodeName: '  Drifty  ',
      );
      expect(names, <String>['Drifty2']);
    });

    test('drops names with ], line breaks, empty or whitespace-only names', () {
      final names = mentionSuggestions(
        query: '',
        recentInboundSenders: <String>[
          'A]B',
          'line\nbreak',
          'cr\rname',
          'vertical\u000Btab',
          'form\u000Cfeed',
          'next\u0085line',
          'line\u2028separator',
          'para\u2029separator',
          '',
        ],
        contactNames: <String>['   ', 'Good', 'Tab\tName', 'Bracket[Open'],
        localNodeName: '',
      );
      // U+2028 and U+2029 are line/paragraph separators too; a candidate
      // containing one must never become a multiline @[Name] token.
      expect(names, <String>['Good', 'Tab\tName', 'Bracket[Open']);
    });

    test('treats spaces and regex characters in the query literally', () {
      final names = mentionSuggestions(
        query: 'a.b',
        recentInboundSenders: const <String>[],
        contactNames: <String>['A.B', 'AxB', 'Mary Jane', 'x.*y'],
        localNodeName: '',
      );
      expect(names, <String>['A.B']);

      final spaced = mentionSuggestions(
        query: 'mary j',
        recentInboundSenders: const <String>[],
        contactNames: <String>['Mary Jane', 'Mary'],
        localNodeName: '',
      );
      expect(spaced, <String>['Mary Jane']);

      final regex = mentionSuggestions(
        query: '.*',
        recentInboundSenders: const <String>[],
        contactNames: <String>['Alice', 'x.*y'],
        localNodeName: '',
      );
      expect(regex, <String>['x.*y']);
    });

    test('fuzzy matches Unicode names case-insensitively', () {
      final names = mentionSuggestions(
        query: 'él',
        recentInboundSenders: const <String>[],
        contactNames: <String>['Élodie', 'Elodie', 'Zoë'],
        localNodeName: '',
      );
      expect(names, <String>['Élodie']);

      final subsequence = mentionSuggestions(
        query: 'éoi',
        recentInboundSenders: const <String>[],
        contactNames: <String>['Élodie'],
        localNodeName: '',
      );
      expect(subsequence, <String>['Élodie']);
    });

    test('caps at eight and lets recent senders fill the list first', () {
      final recent = <String>[for (var i = 0; i < 12; i++) 'Node$i'];
      final capped = mentionSuggestions(
        query: '',
        recentInboundSenders: recent,
        contactNames: <String>['Contact'],
        localNodeName: '',
      );
      expect(capped, hasLength(8));
      expect(capped, recent.take(8).toList());

      final partial = mentionSuggestions(
        query: '',
        recentInboundSenders: recent.take(3).toList(),
        contactNames: <String>[for (var i = 0; i < 10; i++) 'Contact$i'],
        localNodeName: '',
      );
      expect(partial, <String>[
        ...recent.take(3),
        'Contact0',
        'Contact1',
        'Contact2',
        'Contact3',
        'Contact4',
      ]);

      expect(
        mentionSuggestions(
          query: '',
          recentInboundSenders: recent,
          contactNames: const <String>[],
          localNodeName: '',
          limit: 0,
        ),
        isEmpty,
      );
    });

    test('a non-matching name does not hide later matches', () {
      final names = mentionSuggestions(
        query: 'al',
        recentInboundSenders: <String>['Bob'],
        contactNames: <String>['Alice'],
        localNodeName: '',
      );
      expect(names, <String>['Alice']);
    });
  });

  group('applyMention', () {
    test(
      'replaces only @query and puts the caret after the trailing space',
      () {
        final query = queryAt('@alhello', 3)!;
        final result = applyMention(
          text: '@alhello',
          query: query,
          name: 'Alice',
          maxBytes: 160,
        );
        expect(result, isNotNull);
        expect(result!.text, '@[Alice] hello');
        expect(result.cursor, '@[Alice] '.length);
        expect(result.text.substring(0, result.cursor), '@[Alice] ');

        final mid = applyMention(
          text: 'hi @al',
          query: queryAt('hi @al', 6)!,
          name: 'Alice',
          maxBytes: 160,
        )!;
        expect(mid.text, 'hi @[Alice] ');
        expect(mid.cursor, mid.text.length);
      },
    );

    test('uses the dynamic UTF-8 byte budget and refuses whole', () {
      final query = queryAt('ab @al', 6)!;
      // 'ab @[Alice] ' is 12 bytes, including the inserted trailing space.
      expect(utf8.encode('ab @[Alice] ').length, 12);
      expect(
        applyMention(
          text: 'ab @al',
          query: query,
          name: 'Alice',
          maxBytes: 12,
        )?.text,
        'ab @[Alice] ',
      );
      expect(
        applyMention(text: 'ab @al', query: query, name: 'Alice', maxBytes: 11),
        isNull,
        reason: 'the trailing space is part of the token and the budget',
      );
      expect(
        applyMention(text: 'ab @al', query: query, name: 'Alice', maxBytes: 8),
        isNull,
      );
    });

    test('counts multi-byte Unicode names in UTF-8 bytes', () {
      final query = queryAt('@al', 3)!;
      // '@[Zoë] ' is 8 UTF-8 bytes ('ë' is two).
      expect(utf8.encode('@[Zoë] ').length, 8);
      final fits = applyMention(
        text: '@al',
        query: query,
        name: 'Zoë',
        maxBytes: 8,
      );
      expect(fits?.text, '@[Zoë] ');
      expect(fits?.cursor, 7);
      expect(
        applyMention(text: '@al', query: query, name: 'Zoë', maxBytes: 7),
        isNull,
      );
    });

    test('inserts names with spaces and regex characters literally', () {
      final query = queryAt('@ma', 3)!;
      final result = applyMention(
        text: '@ma',
        query: query,
        name: 'Mary (ops).+',
        maxBytes: 160,
      )!;
      expect(result.text, '@[Mary (ops).+] ');
      expect(result.cursor, result.text.length);
    });

    test('refuses names with ] or Unicode line separators', () {
      final query = queryAt('@al', 3)!;
      for (final name in <String>[
        'A]B',
        'line\nbreak',
        'cr\rname',
        'vertical\u000Btab',
        'form\u000Cfeed',
        'next\u0085line',
        'line\u2028separator',
        'para\u2029separator',
      ]) {
        expect(
          applyMention(text: '@al', query: query, name: name, maxBytes: 160),
          isNull,
          reason: 'name with an unsafe break: $name',
        );
      }
    });

    test('refuses an out-of-range query instead of corrupting the text', () {
      const bad = MentionQuery(start: -1, end: 2, query: 'x');
      expect(
        applyMention(text: '@x', query: bad, name: 'A', maxBytes: 160),
        isNull,
      );
      const past = MentionQuery(start: 0, end: 5, query: 'x');
      expect(
        applyMention(text: '@x', query: past, name: 'A', maxBytes: 160),
        isNull,
      );
      const reversed = MentionQuery(start: 2, end: 1, query: '');
      expect(
        applyMention(text: '@x', query: reversed, name: 'A', maxBytes: 160),
        isNull,
      );
    });
  });
}
