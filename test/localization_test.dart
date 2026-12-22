import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/core/backup_store.dart';
import 'package:meshbase/core/chat_library.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/saved_messages.dart';
import 'package:meshbase/l10n/generated/app_localizations_en.dart';

// Prove a replacement catalog reaches an actual screen without shipping a
// partial second language.
class _TestMessages extends AppLocalizationsEn {
  @override
  String get savedMessages => 'Test catalog title';
}

class _TestDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _TestDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture(_TestMessages());

  @override
  bool shouldReload(_TestDelegate old) => false;
}

void main() {
  test('backup keys stay stable and date labels use the active catalog', () {
    expect(BackupSection.settings.name, 'settings');
    expect(BackupSection.settings.label, strings.backupAppearance);
    final day = DateTime(2025, 2, 3);
    final today = DateTime(2026, 4, 6);
    expect(formatDayLabel(day, now: today), 'Mon 3 Feb 2025');
    expect(formatListTimestamp(day, now: today), '3 Feb 2025');
    expect(formatShortAge(day, now: today), '3 Feb 2025');
    expect(formatShortAge(day, now: day.add(const Duration(minutes: 5))), '5m');
    expect(formatShortAge(day, now: day.add(const Duration(hours: 2))), '2h');
  });

  test('English messages preserve plurals, data and radio formatting', () {
    final en = AppLocalizationsEn();
    expect(en.archivedCount(1, 0), '1 chat · 0 unread');
    expect(en.archivedCount(2, 1), '2 chats · 1 unread');
    expect(en.unreadMessages(0), '0 unread messages');
    expect(
      en.messageInfoPathValue(1, 2, 65),
      '1 hop · 2-byte hashes · encoded 0x41',
    );
    expect(en.messageInfoAttemptValue(1), 'Tried once');
    expect(en.messageInfoAttemptValue(3), 'Tried 3 times');
    expect(en.chatsUnreadNone, 'Unread');
    expect(en.reactionsYouReacted('👍'), 'You reacted 👍');
    expect(en.reactionsContactReacted('Ada', '👍'), 'Ada reacted 👍');
    expect(en.connectedTo(r'{test} $1'), r'Connected to {test} $1');
  });

  testWidgets(
    'unsupported locales fall back to English and a delegate can replace labels',
    (tester) async {
      final library = ChatLibrary();
      addTearDown(library.dispose);
      final page = SavedMessages(library: library);
      Widget app({bool overrideTitle = false}) => MaterialApp(
        locale: const Locale('zz'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          if (overrideTitle) const _TestDelegate(),
          ...meshbaseDelegates,
        ],
        home: page,
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Saved messages'), findsOneWidget);
      await tester.pumpWidget(app(overrideTitle: true));
      await tester.pumpAndSettle();
      expect(find.text('Test catalog title'), findsOneWidget);
      expect(find.text('Saved messages'), findsNothing);
    },
  );
}
