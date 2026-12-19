import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/heard_node.dart';
import 'package:meshbase/core/strings.dart';

const String _radio =
    'abababababababababababababababababababababababababababababababab';
const String _key =
    'cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd';
const String _otherKey =
    'efefefefefefefefefefefefefefefefefefefefefefefefefefefefefefefef';

HeardNode _row({
  String key = _key,
  String name = 'Falroth',
  ContactType type = ContactType.chat,
  int advertTimestamp = 500,
  int lastmod = 900,
  int? latE6,
  int? lonE6,
  int outPathLen = 0xFF,
  String outPathHex = '',
  bool radioRetained = false,
  bool appObserved = false,
  bool saved = false,
  int firstObservedAt = 1000,
  int lastObservedAt = 1000,
}) {
  return HeardNode(
    radioId: _radio,
    publicKeyHex: key,
    name: name,
    type: type,
    advertTimestamp: advertTimestamp,
    lastmod: lastmod,
    latE6: latE6,
    lonE6: lonE6,
    outPathLen: outPathLen,
    outPathHex: outPathHex,
    radioRetained: radioRetained,
    appObserved: appObserved,
    saved: saved,
    firstObservedAt: firstObservedAt,
    lastObservedAt: lastObservedAt,
  );
}

void main() {
  group('HeardNode merge', () {
    test('a NEW_ADVERT snapshot is an unsaved app observation', () {
      final node = mergeHeardObservation(
        null,
        const HeardObservation(
          radioId: _radio,
          publicKeyHex: _key,
          observedAt: 1000,
          name: 'Falroth',
          type: ContactType.repeater,
          advertTimestamp: 500,
          lastmod: 900,
          latE6: 223572,
          lonE6: 11416923,
          outPathLen: 0x02,
          outPathHex: 'a1b2',
          hasDetails: true,
          appObserved: true,
        ),
      );

      expect(node.radioId, _radio);
      expect(node.publicKeyHex, _key);
      expect(node.name, 'Falroth');
      expect(node.type, ContactType.repeater);
      expect(node.advertTimestamp, 500);
      expect(node.lastmod, 900);
      expect(node.latE6, 223572);
      expect(node.lonE6, 11416923);
      expect(node.outPathLen, 0x02);
      expect(node.outPathHex, 'a1b2');
      expect(node.radioRetained, isFalse);
      expect(node.appObserved, isTrue);
      expect(node.saved, isFalse);
      expect(node.firstObservedAt, 1000);
      expect(node.lastObservedAt, 1000);
      expect(node.hasSnapshot, isTrue);
      expect(node.canAddToContacts, isTrue);
      // The radio did not store the node: the inbound path is never invented.
      expect(node.inPathHex, isNull);
      expect(node.hasInboundPath, isFalse);
    });

    test('a bare ADVERT with a failed lookup keeps the key and time only', () {
      final node = mergeHeardObservation(
        null,
        const HeardObservation.advertSeen(
          radioId: _radio,
          publicKeyHex: _key,
          observedAt: 1000,
        ),
      );
      expect(node.publicKeyHex, _key);
      expect(node.name, '');
      expect(node.type, ContactType.unknown);
      expect(node.advertTimestamp, 0);
      expect(node.lastmod, 0);
      expect(node.appObserved, isTrue);
      expect(node.radioRetained, isFalse);
      expect(node.hasSnapshot, isFalse);
      expect(node.canAddToContacts, isFalse);
      expect(node.lastObservedAt, 1000);
      expect(node.lastHeard.source, HeardAgeSource.appObservation);
      expect(node.routeLabel, 'Not recorded');
      expect(node.locationLabel, 'Not recorded');
    });

    test(
      'a later lookup enriches the observed row without a new first time',
      () {
        final seen = mergeHeardObservation(
          null,
          const HeardObservation.advertSeen(
            radioId: _radio,
            publicKeyHex: _key,
            observedAt: 1000,
          ),
        );
        final enriched = mergeHeardObservation(
          seen,
          const HeardObservation(
            radioId: _radio,
            publicKeyHex: _key,
            observedAt: 1004,
            name: 'Falroth',
            type: ContactType.chat,
            advertTimestamp: 500,
            lastmod: 998,
            latE6: -100,
            lonE6: 200,
            outPathLen: 0xFF,
            hasDetails: true,
            appObserved: true,
            radioRetained: true,
          ),
        );
        expect(enriched.name, 'Falroth');
        expect(enriched.type, ContactType.chat);
        expect(enriched.advertTimestamp, 500);
        expect(enriched.lastmod, 998);
        expect(enriched.latE6, -100);
        expect(enriched.lonE6, 200);
        expect(enriched.appObserved, isTrue);
        expect(enriched.radioRetained, isTrue);
        expect(enriched.firstObservedAt, 1000);
        expect(enriched.lastObservedAt, 1004);
        expect(enriched.canAddToContacts, isTrue);
        expect(enriched.routeLabel, 'Flood (unknown)');
      },
    );

    test('dedupe keeps one row and advances the last app observation', () {
      final first = mergeHeardObservation(
        null,
        const HeardObservation(
          radioId: _radio,
          publicKeyHex: _key,
          observedAt: 1000,
          name: 'Falroth',
          type: ContactType.chat,
          advertTimestamp: 500,
          lastmod: 900,
          hasDetails: true,
          appObserved: true,
        ),
      );
      final second = mergeHeardObservation(
        first,
        const HeardObservation(
          radioId: _radio,
          publicKeyHex: _key,
          observedAt: 1200,
          name: 'Falroth',
          type: ContactType.chat,
          advertTimestamp: 700,
          lastmod: 1190,
          hasDetails: true,
          appObserved: true,
        ),
      );
      expect(second.publicKeyHex, _key);
      expect(second.firstObservedAt, 1000);
      expect(second.lastObservedAt, 1200);
      expect(second.advertTimestamp, 700);
      expect(second.lastmod, 1190);
      expect(second.appObserved, isTrue);
    });

    test('a seed from the radio contact table is radio-retained only', () {
      final node = mergeHeardObservation(
        null,
        const HeardObservation(
          radioId: _radio,
          publicKeyHex: _key,
          observedAt: 2000,
          name: 'North repeater',
          type: ContactType.repeater,
          advertTimestamp: 500,
          lastmod: 900,
          hasDetails: true,
          radioRetained: true,
        ),
      );
      expect(node.radioRetained, isTrue);
      expect(node.appObserved, isFalse);
      expect(node.saved, isFalse); // the store/model derive saved from contacts
      expect(node.lastHeard.source, HeardAgeSource.senderClock);
      expect(node.lastHeard.seconds, 500);
      expect(node.lastHeardSourceLabel, 'Sender clock');
      // A later contact sync does not claim the app observed the advert.
      final synced = mergeHeardObservation(
        node,
        const HeardObservation(
          radioId: _radio,
          publicKeyHex: _key,
          observedAt: 5000,
          name: 'North repeater',
          type: ContactType.repeater,
          advertTimestamp: 500,
          lastmod: 900,
          hasDetails: true,
          radioRetained: true,
        ),
      );
      expect(synced.appObserved, isFalse);
      expect(synced.lastObservedAt, 2000);
      expect(synced.firstObservedAt, 2000);
    });

    test('radio-retained without lastmod falls back to the sender clock', () {
      final node = _row(advertTimestamp: 500, lastmod: 0, radioRetained: true);
      expect(node.lastHeard.source, HeardAgeSource.senderClock);
      expect(node.lastHeard.seconds, 500);
      expect(node.lastHeardSourceLabel, 'Sender clock');
    });

    test('a newer lastmod does not override an advert observation clock', () {
      final observed = _row(
        advertTimestamp: 400,
        lastmod: 900,
        appObserved: true,
        firstObservedAt: 1000,
        lastObservedAt: 1000,
      );
      expect(observed.lastHeard.seconds, 1000);
      expect(observed.lastHeard.source, HeardAgeSource.appObservation);
      // A contact edit stamps lastmod, which is not an advert timestamp.
      final synced = observed.copyWith(lastmod: 1500, advertTimestamp: 1400);
      expect(synced.lastHeard.seconds, 1000);
      expect(synced.lastHeard.source, HeardAgeSource.appObservation);
      expect(synced.lastHeardSourceLabel, Strings.heardObservedByPhone);
    });

    test('radio-retained rows use the labelled sender timestamp', () {
      final node = _row(
        advertTimestamp: 999999,
        lastmod: 900,
        radioRetained: true,
      );
      expect(node.lastHeard.seconds, 999999);
      expect(node.lastHeard.source, HeardAgeSource.senderClock);
    });

    test('an older snapshot never replaces a newer one', () {
      final newer = _row(
        name: 'Newer',
        advertTimestamp: 800,
        lastmod: 1000,
        latE6: 100,
        lonE6: 200,
        appObserved: true,
        radioRetained: true,
        outPathLen: 0x02,
        outPathHex: 'a1b2',
      );
      final merged = mergeHeardObservation(
        newer,
        const HeardObservation(
          radioId: _radio,
          publicKeyHex: _key,
          observedAt: 1100,
          name: 'Older',
          type: ContactType.repeater,
          advertTimestamp: 500,
          lastmod: 600,
          hasDetails: true,
          appObserved: false,
          radioRetained: true,
        ),
      );
      expect(merged.name, 'Newer');
      expect(merged.type, ContactType.chat);
      expect(merged.advertTimestamp, 800);
      expect(merged.lastmod, 1000);
      expect(merged.outPathHex, 'a1b2');
      expect(merged.radioRetained, isTrue);
    });

    test('a newer advert without a position keeps the last advertised one', () {
      final first = _row(
        advertTimestamp: 500,
        latE6: 100,
        lonE6: 200,
        appObserved: true,
      );
      final merged = mergeHeardObservation(
        first,
        const HeardObservation(
          radioId: _radio,
          publicKeyHex: _key,
          observedAt: 1200,
          name: 'Falroth 2',
          type: ContactType.chat,
          advertTimestamp: 900,
          lastmod: 1100,
          hasDetails: true,
          appObserved: true,
        ),
      );
      expect(merged.name, 'Falroth 2');
      expect(merged.latE6, 100);
      expect(merged.lonE6, 200);
      expect(merged.advertTimestamp, 900);
    });

    test('an observation for a different key does not merge into this row', () {
      final base = _row(appObserved: true);
      final merged = mergeHeardObservation(
        base,
        const HeardObservation.advertSeen(
          radioId: _radio,
          publicKeyHex: _otherKey,
          observedAt: 5000,
        ),
      );
      expect(merged.publicKeyHex, _otherKey);
      expect(merged.appObserved, isTrue);
      expect(merged.name, '');
      expect(merged.firstObservedAt, 5000);
    });
  });

  group('HeardNode labels', () {
    test('route, position and provenance labels are explicit', () {
      final known = _row(
        type: ContactType.repeater,
        latE6: 1234567,
        lonE6: -7654321,
        outPathLen: 0x02,
        outPathHex: 'a1b2',
        radioRetained: true,
      );
      expect(known.typeLabel, 'Repeater');
      expect(known.routeLabel, 'Direct · 2 hops');
      expect(known.locationLabel, '1.23457, -7.65432');
      expect(known.lastHeardSourceLabel, 'Sender clock');

      final direct = _row(outPathLen: 0x00, radioRetained: true);
      expect(direct.routeLabel, 'Direct');
      final unknown = _row(outPathLen: 0xFF, radioRetained: true);
      expect(unknown.routeLabel, 'Flood (unknown)');
      expect(unknown.locationLabel, 'Not advertised');
      final noSnapshot = _row(name: '', type: ContactType.unknown);
      expect(noSnapshot.displayName, 'Unknown node');
      expect(noSnapshot.routeLabel, 'Not recorded');
      expect(noSnapshot.locationLabel, 'Not recorded');
      expect(noSnapshot.hasSnapshot, isFalse);
      expect(noSnapshot.canAddToContacts, isFalse);
    });

    test('a saved snapshot is not offered for adding again', () {
      final node = _row(saved: true, name: 'Falroth', type: ContactType.chat);
      expect(node.hasSnapshot, isTrue);
      expect(node.canAddToContacts, isFalse);
    });

    test('a known inbound path is shown, never synthesised', () {
      final node = _row().copyWith(inPathHex: 'a1b2');
      expect(node.hasInboundPath, isTrue);
      expect(node.inboundPathLabel, 'a1b2');
    });
  });

  group('AppModel heard state', () {
    test('saved follows the live contact table and removal keeps the row', () {
      final model = AppModel(
        device: testDevice(),
        contacts: <ContactView>[
          const ContactView(
            id: 'cdcdcdcdcdcd',
            name: 'Falroth',
            type: ContactType.chat,
            publicKeyHex: _key,
          ),
        ],
        heardNodes: <HeardNode>[
          _row(name: 'Falroth', type: ContactType.chat, radioRetained: true),
        ],
      );
      expect(model.heardNodes.single.saved, isTrue);
      expect(model.contactByPublicKey(_key)?.name, 'Falroth');

      model.removeContact('cdcdcdcdcdcd');
      expect(model.heardNodes, hasLength(1));
      expect(model.heardNodes.single.saved, isFalse);
      expect(model.heardNodes.single.radioRetained, isTrue);
      expect(model.heardNodes.single.canAddToContacts, isTrue);
    });

    test('a short or different contact key never marks a heard row saved', () {
      final model = AppModel(
        device: testDevice(),
        contacts: const <ContactView>[
          ContactView(
            id: 'cdcdcdcdcdcd',
            name: 'Short stub',
            type: ContactType.chat,
            publicKeyHex: 'cdcdcdcdcdcd',
          ),
          ContactView(
            id: 'efefefefefef',
            name: 'Other',
            type: ContactType.chat,
            publicKeyHex: _otherKey,
          ),
        ],
        heardNodes: <HeardNode>[_row()],
      );
      expect(model.heardNodes.single.saved, isFalse);
      expect(model.contactByPublicKey(_key), isNull);
      expect(model.contactByPublicKey(_otherKey)?.name, 'Other');
    });

    test('rows are ordered newest last-heard first', () {
      final model = AppModel(
        device: testDevice(),
        heardNodes: <HeardNode>[
          _row(
            key: _otherKey,
            name: 'Older',
            advertTimestamp: 100,
            radioRetained: true,
          ),
          _row(
            key: _key,
            name: 'Newer',
            advertTimestamp: 900,
            radioRetained: true,
          ),
        ],
      );
      expect(model.heardNodes.map((HeardNode n) => n.name).toList(), <String>[
        'Newer',
        'Older',
      ]);
      expect(model.heardNodeFor(_key)?.name, 'Newer');
    });

    test('put, replace and clear update the heard list', () {
      final model = AppModel(device: testDevice());
      expect(model.heardNodes, isEmpty);
      model.putHeardNode(_row());
      expect(model.heardNodes, hasLength(1));
      model.putHeardNode(_row(name: 'Renamed'));
      expect(model.heardNodes, hasLength(1));
      expect(model.heardNodes.single.name, 'Renamed');
      model.putHeardNode(_row(key: _otherKey, name: 'Second'));
      expect(model.heardNodes, hasLength(2));
      model.replaceHeardNodes(<HeardNode>[_row(name: 'Only')]);
      expect(model.heardNodes.single.name, 'Only');
      model.clearHeardNodes();
      expect(model.heardNodes, isEmpty);
    });
  });
}

RadioDevice testDevice() => const RadioDevice(
  name: 'Heltec V3',
  firmware: 'v1.19.0',
  nodeName: 'drifty',
  publicKeyHex: _radio,
  channelSlots: 8,
  contactCap: 100,
  freqKhz: 867200,
  bwHz: 62500,
  sf: 7,
  cr: 5,
  txPowerDbm: 22,
  batteryMv: 4150,
  storageUsedKb: 128,
  storageTotalKb: 2048,
  pathHashMode: 0,
);
