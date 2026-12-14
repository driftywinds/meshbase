/// Packet type bytes on the host link, as the firmware and the upstream
/// protocol document number them.
///
/// Source: `docs/companion_protocol.md` "Packet Types" table in
/// `meshcore-dev/MeshCore` at tag `companion-v1.19.0`. The firmware's
/// `RESP_CODE_*` / `PUSH_CODE_*` names are aliases for the same numbers.
abstract final class PacketCode {
  static const int ok = 0x00;
  static const int error = 0x01;
  static const int contactStart = 0x02;
  static const int contact = 0x03;
  static const int contactEnd = 0x04;
  static const int selfInfo = 0x05;
  static const int msgSent = 0x06;
  static const int contactMsgRecv = 0x07;
  static const int channelMsgRecv = 0x08;
  static const int currentTime = 0x09;
  static const int noMoreMsgs = 0x0A;
  static const int exportContact = 0x0B;
  static const int battery = 0x0C;
  static const int deviceInfo = 0x0D;
  static const int privateKey = 0x0E;
  static const int disabled = 0x0F;
  static const int contactMsgRecvV3 = 0x10;
  static const int channelMsgRecvV3 = 0x11;
  static const int channelInfo = 0x12;
  static const int signStart = 0x13;
  static const int signature = 0x14;
  static const int customVars = 0x15;
  static const int advertPath = 0x16;
  static const int tuningParams = 0x17;
  static const int stats = 0x18;
  static const int autoAddConfig = 0x19;
  static const int allowedRepeatFreq = 0x1A;
  static const int channelDataRecv = 0x1B;
  static const int defaultFloodScope = 0x1C;
  static const int cliReply = 0x1D;
}

/// Push codes: asynchronous frames the radio sends without a request.
///
/// Source: `examples/companion_radio/MyMesh.cpp` `PUSH_CODE_*` at
/// `companion-v1.19.0`, matching the catalogue's push table. Pushes are not
/// queued; a dropped link loses them (message frames are the exception — they
/// enter the 16-entry offline queue and are surfaced by `SYNC_NEXT_MESSAGE`).
abstract final class PushCode {
  static const int advert = 0x80;
  static const int pathUpdated = 0x81;
  static const int sendConfirmed = 0x82;
  static const int messagesWaiting = 0x83;
  static const int rawData = 0x84;
  static const int loginSuccess = 0x85;
  static const int loginFail = 0x86;
  static const int statusResponse = 0x87;
  static const int logRxData = 0x88;
  static const int traceData = 0x89;
  static const int newAdvert = 0x8A;
  static const int telemetryResponse = 0x8B;
  static const int binaryResponse = 0x8C;
  static const int pathDiscoveryResponse = 0x8D;
  static const int controlData = 0x8E;
  static const int contactDeleted = 0x8F;
  static const int contactsFull = 0x90;
}

/// Error codes carried in the payload of `PACKET_ERROR`.
///
/// Source: `examples/companion_radio/MyMesh.cpp` (`ERR_CODE_*`) at
/// `companion-v1.19.0`.
abstract final class ErrorCode {
  static const int unsupportedCommand = 1;
  static const int notFound = 2;
  static const int tableFull = 3;
  static const int badState = 4;
  static const int fileIoError = 5;
  static const int illegalArgument = 6;
}
