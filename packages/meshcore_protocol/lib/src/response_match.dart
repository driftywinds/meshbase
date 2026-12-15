import 'frame.dart';
import 'packets.dart';

/// Response types a command may legitimately answer with.
///
/// Returns `null` for commands whose reply is not a single fixed frame type
/// (the contact iterator's follow-up frames, `SYNC_NEXT_MESSAGE`'s several
/// message frames, or commands this package does not know). `PACKET_ERROR` is
/// always acceptable and is handled by the session separately.
Set<int>? expectedResponseTypes(int command) {
  switch (command) {
    case Command.appStart:
      return const <int>{PacketCode.selfInfo};
    case Command.deviceQuery:
      return const <int>{PacketCode.deviceInfo};
    case Command.getDeviceTime:
      return const <int>{PacketCode.currentTime};
    case Command.getBattery:
      return const <int>{PacketCode.battery};
    case Command.getContacts:
      return const <int>{PacketCode.contactStart};
    case Command.getChannel:
      return const <int>{PacketCode.channelInfo};
    case Command.getContactByKey:
      return const <int>{PacketCode.contact};
    case Command.syncNextMessage:
      // CONTACT_MSG_RECV / CHANNEL_MSG_RECV (v3 variants too), NO_MORE_MSGS,
      // and channel datagrams all arrive through this command.
      return null;
    case Command.sendTextMessage:
    case Command.sendLogin:
    case Command.sendStatusReq:
    case Command.sendTracePath:
    case Command.sendTelemetryRequest:
    case Command.sendBinaryReq:
    case Command.sendAnonReq:
    case Command.sendPathDiscoveryReq:
      return const <int>{PacketCode.msgSent};
    case Command.sendChannelTextMessage:
    case Command.setDeviceTime:
    case Command.sendSelfAdvert:
    case Command.setAdvertName:
    case Command.addUpdateContact:
    case Command.setRadioParams:
    case Command.setTxPower:
    case Command.resetPath:
    case Command.setAdvertLatLon:
    case Command.removeContact:
    case Command.shareContact:
    case Command.importContact:
    case Command.setTuningParams:
    case Command.sendRawData:
    case Command.hasConnection:
    case Command.logout:
    case Command.setChannel:
    case Command.signData:
    case Command.setPin:
    case Command.setOtherParams:
    case Command.setCustomVar:
    case Command.setFloodScopeKey:
    case Command.sendControlData:
    case Command.setAutoAddConfig:
    case Command.setPathHashMode:
    case Command.sendChannelData:
    case Command.setDefaultFloodScope:
    case Command.sendRawPacket:
      return const <int>{PacketCode.ok};
    case Command.exportContact:
      return const <int>{PacketCode.exportContact};
    case Command.exportPrivateKey:
      return const <int>{PacketCode.privateKey, PacketCode.disabled};
    case Command.importPrivateKey:
      return const <int>{PacketCode.ok, PacketCode.disabled};
    case Command.signStart:
      return const <int>{PacketCode.signStart};
    case Command.signFinish:
      return const <int>{PacketCode.signature};
    case Command.getCustomVars:
      return const <int>{PacketCode.customVars};
    case Command.getAdvertPath:
      return const <int>{PacketCode.advertPath};
    case Command.getTuningParams:
      return const <int>{PacketCode.tuningParams};
    case Command.getStats:
      return const <int>{PacketCode.stats};
    case Command.getAutoAddConfig:
      return const <int>{PacketCode.autoAddConfig};
    case Command.getAllowedRepeatFreq:
      return const <int>{PacketCode.allowedRepeatFreq};
    case Command.getDefaultFloodScope:
      return const <int>{PacketCode.defaultFloodScope};
    case Command.runCliCommand:
      return const <int>{PacketCode.cliReply};
    default:
      return null;
  }
}
