import 'package:meshcore_protocol/meshcore_protocol.dart';

/// The built-in MeshCore public channel name and well-known PSK.
///
/// Sources (pinned at `meshcore-dev/MeshCore` `room-server-v1.19.0` /
/// commit `a292187`): `docs/companion_protocol.md` "Channel Types" and
/// `examples/companion_radio/MyMesh.cpp:114,991` (`PUBLIC_GROUP_PSK`,
/// `"Public"`), also `docs/faq.md` §4.6. Anyone can join this channel, so
/// messages are public; it is never a private key.
const String meshcorePublicChannelName = 'Public';
const List<int> meshcorePublicChannelSecret = <int>[
  0x8b, 0x33, 0x87, 0xe9, 0xc5, 0xcd, 0xea, 0x6a, //
  0xc9, 0xe5, 0xed, 0xba, 0xa1, 0x15, 0xcd, 0x72,
];

enum PublicChannelPlanStatus {
  /// A slot already carries the well-known Public PSK.
  joined,

  /// A different, non-empty channel named Public exists; never overwrite it.
  otherPublic,

  /// No Public channel exists and [PublicChannelPlan.slot] is empty.
  free,

  /// Every slot is known to be non-empty and none is Public.
  full,

  /// Some slots could not be read and no known free slot was found; do not
  /// write on a guess.
  unknown,
}

/// What onboarding may safely do with the radio's channel slots.
class PublicChannelPlan {
  const PublicChannelPlan(this.status, {this.slot});

  final PublicChannelPlanStatus status;

  /// The matching/free slot index (zero-based, as the firmware reports it).
  final int? slot;
}

bool _sameSecret(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _isZeroSecret(List<int> secret) {
  for (final byte in secret) {
    if (byte != 0) return false;
  }
  return true;
}

/// True only when the firmware reports no name and an all-zero 16-byte secret.
/// A failed read is represented as `null` by callers and is never "empty".
bool isChannelSlotEmpty(ChannelInfo slot) =>
    slot.name.isEmpty && _isZeroSecret(slot.secret);

/// Plans the Public-channel step from the slots returned by `CMD_GET_CHANNEL`.
///
/// The firmware's `CMD_SET_CHANNEL` overwrites the addressed slot and has no
/// merge or rollback (`MyMesh.cpp:1758-1774`, `BaseChatMesh::setChannel`), so
/// this planner treats a slot as free only when its name is empty and its
/// whole secret is zero. A failed slot read (null) is unknown, never free.
///
/// Slot 0 is normally pre-provisioned as Public by the firmware
/// (`MyMesh.cpp:991`) but may have been repurposed, so every slot is checked.
PublicChannelPlan planPublicChannel(List<ChannelInfo?> slots) {
  var sawUnknown = false;
  var firstFree = -1;
  var otherPublic = -1;
  for (var i = 0; i < slots.length; i++) {
    final slot = slots[i];
    if (slot == null) {
      sawUnknown = true;
      continue;
    }
    if (_sameSecret(slot.secret, meshcorePublicChannelSecret)) {
      return PublicChannelPlan(PublicChannelPlanStatus.joined, slot: i);
    }
    if (slot.name.toLowerCase() == meshcorePublicChannelName.toLowerCase()) {
      if (otherPublic < 0) otherPublic = i;
      continue;
    }
    final empty = isChannelSlotEmpty(slot);
    if (empty && firstFree < 0) firstFree = i;
  }
  if (otherPublic >= 0) {
    return PublicChannelPlan(
      PublicChannelPlanStatus.otherPublic,
      slot: otherPublic,
    );
  }
  if (firstFree >= 0) {
    return PublicChannelPlan(PublicChannelPlanStatus.free, slot: firstFree);
  }
  return sawUnknown
      ? const PublicChannelPlan(PublicChannelPlanStatus.unknown)
      : const PublicChannelPlan(PublicChannelPlanStatus.full);
}
