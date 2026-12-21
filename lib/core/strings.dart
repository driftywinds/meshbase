import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../l10n/generated/app_localizations.dart';

export '../l10n/generated/app_localizations.dart' show AppLocalizations;

/// The app has one locale. Share Flutter's resolved catalog with formatters,
/// notifications and model callbacks that do not have a BuildContext.
AppLocalizations _active = lookupAppLocalizations(const Locale('en'));
AppLocalizations get strings => _active;

extension MeshbaseLocale on BuildContext {
  /// Subscribe the widget to locale changes. Standalone widget tests can
  /// still render the default catalog without installing app delegates.
  AppLocalizations get messages =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ?? strings;
}

const meshbaseDelegates = <LocalizationsDelegate<dynamic>>[
  _CatalogDelegate(),
  ...AppLocalizations.localizationsDelegates,
];

class _CatalogDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _CatalogDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.delegate.isSupported(locale);

  @override
  Future<AppLocalizations> load(Locale locale) {
    _active = lookupAppLocalizations(locale);
    return SynchronousFuture(_active);
  }

  @override
  bool shouldReload(_CatalogDelegate old) => false;
}

extension MeshbaseMessages on AppLocalizations {
  List<String> get quickReplies => List.unmodifiable([
    quickReplyArrived,
    quickReplyReturning,
    quickReplyConfirm,
    quickReplyBattery,
  ]);
  List<String> get colorLabels => List.unmodifiable([
    colorBlue,
    colorViolet,
    colorPink,
    colorCoral,
    colorGold,
    colorGreen,
    colorCyan,
    colorGrey,
  ]);
  String get notConnectedTooltip => radioConnectionTooltip;
  String get connectedTooltip => radioConnectionTooltip;
  String contactCardSubtitle(int type, String keyHex) {
    final kind = switch (type) {
      1 => cardKindRadio,
      2 => cardKindRepeater,
      3 => cardKindRoom,
      4 => cardKindSensor,
      _ => cardKindOther,
    };
    final key = keyHex.toUpperCase();
    final prefix = key.length >= 8
        ? '${key.substring(0, 4)} ${key.substring(4, 8)}'
        : key;
    return cardSubtitle(kind, prefix);
  }

  String messageInfoSnrValue(double value) =>
      signalDecibels(value.toStringAsFixed(2));
  String messageInfoPathValue(int hops, int hashSize, int encoded) =>
      messagePath(
        hops,
        hashSize,
        encoded.toRadixString(16).padLeft(2, '0').toUpperCase(),
      );
  String lastMsgSnr(double value) {
    var text = value.toStringAsFixed(1);
    if (text == '-0.0') text = '0.0';
    return lastSignal(text.startsWith('-') ? text : '+$text');
  }

  String signalRfProvenance(String time) =>
      time.isEmpty ? signalLastPacket : signalRead(time);
  String signalBleQuality(int bars) => switch (bars) {
    4 => qualityStrong,
    3 => qualityGood,
    2 => qualityFair,
    _ => qualityWeak,
  };
  String loraScanSnr(double value) => signalDecibels(value.toStringAsFixed(2));
}
