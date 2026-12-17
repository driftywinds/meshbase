import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/map/map_filters.dart';
import 'package:meshbase/features/map/map_markers.dart';

const String _key =
    '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20';

RadioDevice _device({
  int latE6 = 0,
  int lonE6 = 0,
  String nodeName = 'drifty',
}) => RadioDevice(
  name: 'Heltec V3',
  firmware: 'v1.19.0',
  nodeName: nodeName,
  publicKeyHex: _key,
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
  latE6: latE6,
  lonE6: lonE6,
);

void main() {
  test('position plausibility matches the reference bounds and zero rule', () {
    expect(isPlausibleMapPosition(null, 1), isFalse);
    expect(isPlausibleMapPosition(1, null), isFalse);
    expect(isPlausibleMapPosition(0, 0), isFalse);
    expect(isPlausibleMapPosition(90000001, 1000000), isFalse);
    expect(isPlausibleMapPosition(1000000, 180000001), isFalse);
    expect(isPlausibleMapPosition(1000000, 1000000), isTrue);
    expect(isPlausibleMapPosition(0, 1000000), isTrue);
  });

  test(
    'markers use contact display names, skip invalid points and add self last',
    () {
      final model = AppModel(
        device: _device(latE6: 12000000, lonE6: 77000000),
        contacts: const <ContactView>[
          ContactView(
            id: 'chat',
            name: 'Node name',
            type: ContactType.chat,
            publicKeyHex: _key,
            latE6: 1000000,
            lonE6: 2000000,
            localName: 'Local alias',
          ),
          ContactView(
            id: 'repeater',
            name: 'Repeater',
            type: ContactType.repeater,
            publicKeyHex: _key,
            latE6: 1000000,
            lonE6: 2000000,
          ),
          ContactView(
            id: 'zero',
            name: 'Zero',
            type: ContactType.chat,
            publicKeyHex: _key,
            latE6: 0,
            lonE6: 0,
          ),
          ContactView(
            id: 'missing',
            name: 'Missing',
            type: ContactType.chat,
            publicKeyHex: _key,
          ),
          ContactView(
            id: 'invalid',
            name: 'Invalid',
            type: ContactType.chat,
            publicKeyHex: _key,
            latE6: 91000000,
            lonE6: 2000000,
          ),
        ],
      );

      final markers = mapMarkersFromModel(model);
      expect(markers.map((m) => m.id), <String>['chat', 'repeater', 'self']);
      expect(markers[0].label, 'Local alias');
      expect(markers[0].kind, MapMarkerKind.chat);
      expect(markers[0].semanticsLabel, 'Local alias, Chat');
      expect(markers[0].point.latitude, 1);
      expect(markers[0].point.longitude, 2);
      expect(markers[2].kind, MapMarkerKind.self);
      expect(markers[2].label, 'drifty');
      expect(markers[2].kindLabel, Strings.mapSelfLabel);
      expect(markers[2].semanticsLabel, Strings.mapSelfLabel);
      expect(markers[2].point.latitude, 12);
      expect(markers[2].point.longitude, 77);
    },
  );

  test('filters contacts by type and last-seen while always keeping self', () {
    final now = DateTime(2026, 12, 17, 12);
    final model = AppModel(
      device: _device(latE6: 12000000, lonE6: 77000000),
      contacts: <ContactView>[
        ContactView(
          id: 'chat',
          name: 'Chat',
          type: ContactType.chat,
          publicKeyHex: _key,
          latE6: 1000000,
          lonE6: 1000000,
          lastAdvert: now.subtract(const Duration(minutes: 30)),
        ),
        ContactView(
          id: 'repeater',
          name: 'Repeater',
          type: ContactType.repeater,
          publicKeyHex: _key,
          latE6: 2000000,
          lonE6: 2000000,
          lastAdvert: now.subtract(const Duration(hours: 48)),
        ),
        const ContactView(
          id: 'sensor',
          name: 'Sensor',
          type: ContactType.sensor,
          publicKeyHex: _key,
          latE6: 3000000,
          lonE6: 3000000,
        ),
        ContactView(
          id: 'room',
          name: 'Room',
          type: ContactType.roomServer,
          publicKeyHex: _key,
          latE6: 4000000,
          lonE6: 4000000,
          lastAdvert: now.subtract(const Duration(hours: 1)),
        ),
      ],
    );
    final all = mapMarkersFromModel(model);
    List<String> ids(List<MapMarker> markers) =>
        markers.map((MapMarker marker) => marker.id).toList();

    expect(
      ids(
        filterMapMarkers(model, all, visibleKinds: kMapContactKinds, now: now),
      ),
      <String>['chat', 'repeater', 'sensor', 'room', 'self'],
    );
    expect(
      ids(
        filterMapMarkers(
          model,
          all,
          visibleKinds: kMapContactKinds,
          maxAgeHours: 24,
          now: now,
        ),
      ),
      <String>['chat', 'room', 'self'],
    );
    expect(
      ids(
        filterMapMarkers(
          model,
          all,
          visibleKinds: <MapMarkerKind>{
            MapMarkerKind.repeater,
            MapMarkerKind.roomServer,
            MapMarkerKind.sensor,
            MapMarkerKind.unknown,
          },
          now: now,
        ),
      ),
      <String>['repeater', 'sensor', 'room', 'self'],
    );
  });
}
