import 'package:material_ui/material_ui.dart';

import 'app_model.dart';
import 'chat_message.dart';
import 'strings.dart';

/// Which clock supplied the timestamp used for a heard row's age.
///
/// The three clocks are different: the phone clock at the moment the app
/// accepted an advert push, the radio's `lastmod` clock when it stored the
/// advert, and the sender's own advert timestamp. The UI must say which one it
/// is showing; see `docs/message-store.md` "Heard devices".
enum HeardAgeSource {
  /// Accepted by this app in an advert push; phone clock.
  appObservation,

  /// The sender's advert timestamp; sender clock.
  senderClock,

  /// When this app first recorded the row; phone clock fallback only.
  recordTime,
}

/// The name the advert claimed, preferring the stored advert name over an
/// edited radio contact-table name. An empty raw name stays empty so an
/// incomplete snapshot is never made addable with a fabricated identity.
String claimedAdvertName(ContactView contact) {
  if (contact.advertName.trim().isNotEmpty) return contact.advertName;
  if (contact.name == contact.id) return '';
  return contact.name;
}

/// One immutable heard-device row: a node observed in an advert, scoped to the
/// radio that heard it.
///
/// All timestamps are unix seconds. `advertTimestamp` and `lastmod` are 0 when
/// the source did not supply them; `firstObservedAt`/`lastObservedAt` are this
/// phone's clock. `saved` means the node is in the current radio's contact
/// table (the model derives it live from the contact list).
@immutable
class HeardNode {
  const HeardNode({
    required this.radioId,
    required this.publicKeyHex,
    this.name = '',
    this.type = ContactType.unknown,
    this.advertTimestamp = 0,
    this.lastmod = 0,
    this.latE6,
    this.lonE6,
    this.outPathLen = 0xFF,
    this.outPathHex = '',
    this.inPathHex,
    this.radioRetained = false,
    this.appObserved = false,
    this.saved = false,
    required this.firstObservedAt,
    required this.lastObservedAt,
  });

  /// Full 32-byte public key of the radio that heard the advert, hex.
  final String radioId;

  /// Full 32-byte public key of the heard node, hex.
  final String publicKeyHex;

  /// The name the advert claimed; empty when no snapshot was captured.
  final String name;

  /// The type the advert claimed; [ContactType.unknown] without a snapshot.
  final ContactType type;

  /// The sender's advert timestamp, unix seconds; 0 when unknown.
  final int advertTimestamp;

  /// The radio's clock when it accepted the advert, unix seconds; 0 unknown.
  final int lastmod;

  /// The advertised position, millionths of a degree; null when none is known.
  final int? latE6;
  final int? lonE6;

  /// Encoded outbound contact route from the snapshot (`0xFF` unknown).
  ///
  /// This is the radio contact's route to the node, not the path the advert
  /// arrived on.
  final int outPathLen;
  final String outPathHex;

  /// Inbound advert path, only when the source truthfully supplied it. Advert
  /// pushes carry no inbound path, so this stays null for rows this app
  /// recorded. The radio's advert-path cache is separate and can expire.
  final String? inPathHex;

  /// The details came from (or were confirmed by) the radio's contact table.
  final bool radioRetained;

  /// This app accepted an advert push for the node while connected.
  final bool appObserved;

  /// The node is currently in the radio's contact table. Derived from the live
  /// contact list by the model; persisted alongside the row by the store.
  final bool saved;

  /// When this app first recorded the row, unix seconds (phone clock).
  final int firstObservedAt;

  /// When this app last observed an advert push for the row, or recorded it
  /// for a radio-retained seed. Unix seconds (phone clock). Radio contact
  /// syncs do not advance it.
  final int lastObservedAt;

  String get id =>
      publicKeyHex.length <= 12 ? publicKeyHex : publicKeyHex.substring(0, 12);

  String get publicKeyPrefix => id;

  String get displayName =>
      name.trim().isEmpty ? strings.unknownNode : name.trim();

  String get typeLabel => switch (type) {
    ContactType.chat => strings.mapChatLabel,
    ContactType.repeater => strings.mapRepeaterLabel,
    ContactType.roomServer => strings.mapRoomServerLabel,
    ContactType.sensor => strings.mapSensorLabel,
    ContactType.unknown => strings.mapUnknownLabel,
  };

  /// A full advert snapshot was captured (NEW_ADVERT, a fetched radio contact,
  /// or a seeded radio contact). A bare ADVERT with a failed lookup is not
  /// sufficient to add a contact.
  bool get hasSnapshot => name.trim().isNotEmpty && type != ContactType.unknown;

  /// Whether the Add to contacts action is meaningful for this row. The UI
  /// additionally requires a connected radio and verifies the radio accepted
  /// and now reports the contact.
  bool get canAddToContacts => !saved && hasSnapshot;

  bool get hasPosition => latE6 != null && lonE6 != null;

  bool get hasInboundPath => inPathHex != null && inPathHex!.isNotEmpty;

  bool get pathUnknown => outPathLen == 0xFF;

  int get hopCount => pathUnknown ? 0 : outPathLen & 0x3F;

  int get pathHashSize => pathUnknown ? 1 : (outPathLen >> 6) + 1;

  /// The outbound route stored in the radio contact snapshot, if any.
  String get routeLabel {
    if (!hasSnapshot) return strings.heardNotRecorded;
    if (pathUnknown) return strings.heardRouteUnknown;
    if (hopCount == 0) return strings.heardRouteDirect;
    return strings.heardNodeDirect(hopCount);
  }

  String get locationLabel {
    if (!hasPosition) {
      return hasSnapshot
          ? strings.heardNotAdvertised
          : strings.heardNotRecorded;
    }
    return '${(latE6! / 1e6).toStringAsFixed(5)}, '
        '${(lonE6! / 1e6).toStringAsFixed(5)}';
  }

  String? get inboundPathLabel => hasInboundPath ? inPathHex : null;

  /// The most recent advert timestamp this row has, and the clock it came from.
  ///
  /// The radio's `lastmod` is deliberately excluded: it changes on contact
  /// edits (favourite, path, rename), not when an advert arrives. A row this
  /// app observed uses the phone observation clock; a radio-retained row uses
  /// the sender advert timestamp and labels that provenance.
  ({int seconds, HeardAgeSource source}) get lastHeard {
    if (appObserved) {
      return (seconds: lastObservedAt, source: HeardAgeSource.appObservation);
    }
    if (advertTimestamp > 0) {
      return (seconds: advertTimestamp, source: HeardAgeSource.senderClock);
    }
    return (seconds: firstObservedAt, source: HeardAgeSource.recordTime);
  }

  DateTime get lastHeardTime =>
      DateTime.fromMillisecondsSinceEpoch(lastHeard.seconds * 1000);

  String get lastHeardAgeLabel => formatAge(lastHeardTime);

  String get lastHeardSourceLabel => switch (lastHeard.source) {
    HeardAgeSource.appObservation => strings.heardObservedByPhone,
    HeardAgeSource.senderClock => strings.heardSenderClock,
    HeardAgeSource.recordTime => strings.heardRecordedOnPhone,
  };

  DateTime? get advertTime => advertTimestamp > 0
      ? DateTime.fromMillisecondsSinceEpoch(advertTimestamp * 1000)
      : null;

  DateTime? get lastmodTime =>
      lastmod > 0 ? DateTime.fromMillisecondsSinceEpoch(lastmod * 1000) : null;

  DateTime get firstObservedTime =>
      DateTime.fromMillisecondsSinceEpoch(firstObservedAt * 1000);

  DateTime get lastObservedTime =>
      DateTime.fromMillisecondsSinceEpoch(lastObservedAt * 1000);

  HeardNode copyWith({
    String? radioId,
    String? publicKeyHex,
    String? name,
    ContactType? type,
    int? advertTimestamp,
    int? lastmod,
    int? latE6,
    int? lonE6,
    bool clearPosition = false,
    int? outPathLen,
    String? outPathHex,
    String? inPathHex,
    bool? radioRetained,
    bool? appObserved,
    bool? saved,
    int? firstObservedAt,
    int? lastObservedAt,
  }) {
    return HeardNode(
      radioId: radioId ?? this.radioId,
      publicKeyHex: publicKeyHex ?? this.publicKeyHex,
      name: name ?? this.name,
      type: type ?? this.type,
      advertTimestamp: advertTimestamp ?? this.advertTimestamp,
      lastmod: lastmod ?? this.lastmod,
      latE6: clearPosition ? null : latE6 ?? this.latE6,
      lonE6: clearPosition ? null : lonE6 ?? this.lonE6,
      outPathLen: outPathLen ?? this.outPathLen,
      outPathHex: outPathHex ?? this.outPathHex,
      inPathHex: inPathHex ?? this.inPathHex,
      radioRetained: radioRetained ?? this.radioRetained,
      appObserved: appObserved ?? this.appObserved,
      saved: saved ?? this.saved,
      firstObservedAt: firstObservedAt ?? this.firstObservedAt,
      lastObservedAt: lastObservedAt ?? this.lastObservedAt,
    );
  }
}

/// One accepted advert observation, as captured by the controller or derived
/// from the radio's contact table. [mergeHeardObservation] coalesces it into an
/// existing row for the same radio + full public key.
@immutable
class HeardObservation {
  const HeardObservation({
    required this.radioId,
    required this.publicKeyHex,
    required this.observedAt,
    this.name = '',
    this.type = ContactType.unknown,
    this.advertTimestamp = 0,
    this.lastmod = 0,
    this.latE6,
    this.lonE6,
    this.outPathLen = 0xFF,
    this.outPathHex = '',
    this.hasDetails = false,
    this.appObserved = false,
    this.radioRetained = false,
  });

  /// An ordinary ADVERT push: only the full public key and the app's
  /// observation time are known until a lookup succeeds.
  const HeardObservation.advertSeen({
    required this.radioId,
    required this.publicKeyHex,
    required this.observedAt,
  }) : name = '',
       type = ContactType.unknown,
       advertTimestamp = 0,
       lastmod = 0,
       latE6 = null,
       lonE6 = null,
       outPathLen = 0xFF,
       outPathHex = '',
       hasDetails = false,
       appObserved = true,
       radioRetained = false;

  final String radioId;
  final String publicKeyHex;

  /// Phone clock, unix seconds, when the app recorded the observation.
  final int observedAt;

  /// Snapshot fields, meaningful only when [hasDetails] is true.
  final String name;
  final ContactType type;
  final int advertTimestamp;
  final int lastmod;
  final int? latE6;
  final int? lonE6;
  final int outPathLen;
  final String outPathHex;

  /// True for NEW_ADVERT frames, fetched radio contacts and seeded contacts.
  final bool hasDetails;

  /// True when this app accepted an advert push.
  final bool appObserved;

  /// True when the details come from the radio's contact table.
  final bool radioRetained;
}

/// Coalesces [observation] into [existing] for the same radio + full public key.
///
/// - The first observation time is kept; the last observation time advances
///   only for an advert push this app saw ([HeardObservation.appObserved]).
/// - Source flags are sticky (OR): a row can be both app-observed and
///   radio-retained.
/// - A newer advert snapshot replaces name/type/timestamps/route. A newer
///   advert without a position keeps the last advertised position, as the
///   radio does for a known contact. An older snapshot never replaces a newer
///   one; it can still mark the row radio-retained or app-observed.
/// - A failed lookup row keeps its pubkey and observation time and is enriched
///   when details arrive later.
HeardNode mergeHeardObservation(
  HeardNode? existing,
  HeardObservation observation,
) {
  final radioId = observation.radioId.toLowerCase();
  final publicKeyHex = observation.publicKeyHex.toLowerCase();
  final base =
      existing != null &&
          existing.radioId == radioId &&
          existing.publicKeyHex == publicKeyHex
      ? existing
      : null;
  var name = base?.name ?? '';
  var type = base?.type ?? ContactType.unknown;
  var advertTimestamp = base?.advertTimestamp ?? 0;
  var lastmod = base?.lastmod ?? 0;
  var latE6 = base?.latE6;
  var lonE6 = base?.lonE6;
  var outPathLen = base?.outPathLen ?? 0xFF;
  var outPathHex = base?.outPathHex ?? '';
  final inPathHex = base?.inPathHex;

  final baseHasSnapshot = base != null && base.hasSnapshot;
  final acceptSnapshot =
      observation.hasDetails &&
      (!baseHasSnapshot || observation.advertTimestamp >= advertTimestamp);
  if (acceptSnapshot) {
    if (observation.name.trim().isNotEmpty) name = observation.name;
    if (observation.type != ContactType.unknown) type = observation.type;
    advertTimestamp = observation.advertTimestamp;
    lastmod = observation.lastmod;
    if (observation.latE6 != null && observation.lonE6 != null) {
      latE6 = observation.latE6;
      lonE6 = observation.lonE6;
    }
    outPathLen = observation.outPathLen;
    outPathHex = observation.outPathHex;
  }

  final firstObservedAt = base?.firstObservedAt ?? observation.observedAt;
  final lastObservedAt = observation.appObserved
      ? (base == null
            ? observation.observedAt
            : (observation.observedAt > base.lastObservedAt
                  ? observation.observedAt
                  : base.lastObservedAt))
      : (base?.lastObservedAt ?? observation.observedAt);

  return HeardNode(
    radioId: radioId,
    publicKeyHex: publicKeyHex,
    name: name,
    type: type,
    advertTimestamp: advertTimestamp,
    lastmod: lastmod,
    latE6: latE6,
    lonE6: lonE6,
    outPathLen: outPathLen,
    outPathHex: outPathHex,
    inPathHex: inPathHex,
    radioRetained: (base?.radioRetained ?? false) || observation.radioRetained,
    appObserved: (base?.appObserved ?? false) || observation.appObserved,
    saved: base?.saved ?? false,
    firstObservedAt: firstObservedAt,
    lastObservedAt: lastObservedAt,
  );
}

/// Newest last-heard first; ties by name, then full key.
int compareHeardNodes(HeardNode a, HeardNode b) {
  final byTime = b.lastHeard.seconds.compareTo(a.lastHeard.seconds);
  if (byTime != 0) return byTime;
  final byName = a.displayName.toLowerCase().compareTo(
    b.displayName.toLowerCase(),
  );
  if (byName != 0) return byName;
  return a.publicKeyHex.compareTo(b.publicKeyHex);
}
