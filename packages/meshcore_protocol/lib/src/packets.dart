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
  static const int battery = 0x0C;
  static const int deviceInfo = 0x0D;
  static const int contactMsgRecvV3 = 0x10;
  static const int channelMsgRecvV3 = 0x11;
  static const int channelInfo = 0x12;
  static const int channelDataRecv = 0x1B;
  static const int advertisement = 0x80;
  static const int ack = 0x82;
  static const int messagesWaiting = 0x83;
  static const int logData = 0x88;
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
