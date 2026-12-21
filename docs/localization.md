# Localizing Meshbase

Meshbase currently ships English only. Flutter and native Android use separate
resources. Check both when adding a language.

## Flutter messages

1. Add or edit a descriptive key in [app_en.arb](../lib/l10n/app_en.arb).
   Keep each sentence together so translators can reorder the words.
2. For a new locale, create `lib/l10n/app_<locale>.arb`, for example
   `app_fr.arb` with `"@@locale": "fr"`. Keep the English keys and translate
   the values. Review missing translations before shipping.
3. Run `flutter gen-l10n` from the repository root. [l10n.yaml](../l10n.yaml)
   directs output to the ignored `lib/l10n/generated/` directory. Never edit
   or commit those files. The app uses the generated supported locale list.

Import `package:meshbase/core/strings.dart`. In a widget's `build` method,
use `AppLocalizations.of(context).archiveChat` so Flutter tracks locale
changes. Without a build context, read the active catalog through the
`strings` getter, for example `strings.archivedCount(count, unread)`.
Resolve text when needed. Use enums or stable IDs for comparisons, saved
preferences and actions. Translated labels can change or coincide.

For dynamic text, declare named placeholders and their types under
`@key.placeholders` in the English template. For example, `archivedCount`
uses two integers and the following ICU plural expression.

```text
{count, plural, one{1 chat} other{{count} chats}} · {unread} unread
```

Preserve argument names and types across languages. Choose plural categories
for the target language and always include `other`.

## Android resources

Launcher shortcuts, the Quick Settings tile and native notifications use
[values/strings.xml](../android/app/src/main/res/values/strings.xml).
Add translations in a sibling directory such as `values-fr/strings.xml`.
Keep the default resources complete, preserve names and positional arguments
such as `%1$s`, and skip entries marked `translatable="false"`.

## Verify changes

Run the [development checks](../README.md#development), including generation,
analysis and tests. Check singular, zero and larger counts, long labels and
locale changes. Exercise right-to-left layouts with `Directionality` in a
widget test. Use directional padding and alignment, and check that mixed
text, radio IDs and numbers remain readable. For native changes, check the
affected shortcuts, tile or notifications on Android using a CI-built APK.
