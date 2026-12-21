import 'dart:convert';
import 'dart:typed_data';

import 'package:characters/characters.dart';
import 'package:crypto/crypto.dart';

import 'chat_message.dart';

/// Client conventions only. No firmware identifiers or authenticated names.
/// https://github.com/Avi0n/MeshCoreOne/blob/main/docs/Reactions.md
/// https://github.com/zjs81/meshcore-open/blob/dev/lib/helpers/reaction_helper.dart
class Reaction {
  const Reaction(this.hash, this.emoji, this.name);
  final String hash, emoji;
  final String? name;
  static const choices = ['👍', '❤️', '😂', '😮', '😢', '🙏'];
  // Open's wire indices into widgets/emoji_picker.dart (including duplicates).
  static final _indices =
      ('👍❤️😂🎉👏🔥'
              '😀😃😄😁😅😂🤣😊😇🙂🙃😉😌😍🥰😘😗😙😚😋😛😝😜🤪🤨🧐🤓😎🥸🤩🥳😏😒😞😔😟😕🙁😣😖😫😩🥺😢😭😤😠😡🤬🤯😳🥵🥶😱😨😰😥😓🤗🤔🤭🤫🤥😶'
              '👍👎👊✊🤛🤜🤞✌️🤟🤘👌🤌🤏👈👉👆👇☝️👋🤚🖐️✋🖖👏🙌👐🤲🤝🙏✍️💅🤳💪'
              '❤️🧡💛💚💙💜🖤🤍🤎💔❤️‍🔥❤️‍🩹💕💞💓💗💖💘💝💟💌💢💥💫💦💨🕳️💬👁️‍🗨️🗨️🗯️💭'
              '🎉🎊🎈🎁🎀🪅🪆🏆🥇🥈🥉⚽⚾🥎🏀🏐🏈🏉🎾🥏🎳🏏🏑🏒🥍🏓🏸🥊🥋🥅⛳🔥⭐🌟✨⚡💡🔦🏮🪔📱💻⌚📷📺📻🎵🎶🚀')
          .characters
          .toList();
  static final _open = RegExp(r'^r:([0-9a-f]{4}):([0-9a-f]{2})$');
  static final _mc = RegExp(r'^([^\n]*)\n([a-zA-Z0-9]{8})$');
  static final _mention = RegExp(r'@\[([^\]\r\n]+)\]');
  static final _emoji = RegExp(
    r'[\u{1f000}-\u{1faff}\u2600-\u27bf\u20e3\uFE0F]',
    unicode: true,
  );
  static Reaction? parse(ChatMessageView m, {required bool channel}) {
    if (m.txtType != 0) return null;
    final raw = m.text;
    final short = _open.firstMatch(raw);
    if (short != null) {
      final idx = int.parse(short[2]!, radix: 16);
      return idx >= _indices.length
          ? null
          : Reaction(short[1]!, _indices[idx], null);
    }
    final match = _mc.firstMatch(raw);
    if (match == null) return null;
    var emoji = match[1]!;
    final target = _mention.firstMatch(emoji);
    if (channel != (target != null)) return null;
    if (target != null) {
      if (target.start != 0 && target.end != emoji.length) return null;
      emoji = emoji.replaceRange(target.start, target.end, '');
    }
    if (emoji.characters.length != 1 || !_emoji.hasMatch(emoji)) return null;
    final hash = match[2]!
        .toLowerCase()
        .replaceAll('o', '0')
        .replaceAll(RegExp('[il]'), '1');
    if (hash.contains('u')) return null;
    return Reaction(hash, emoji, target?[1]);
  }

  static int _seconds(ChatMessageView m) =>
      m.wireTimestamp ?? m.time.millisecondsSinceEpoch ~/ 1000;
  static String token(ChatMessageView m) {
    final seconds = ByteData(4)..setUint32(0, _seconds(m), Endian.little);
    final bytes = sha256.convert([
      ...utf8.encode(m.text),
      ...seconds.buffer.asUint8List(),
    ]).bytes;
    final value = bytes.take(5).fold<int>(0, (v, b) => (v << 8) | b);
    const alphabet = '0123456789abcdefghjkmnpqrstvwxyz';
    return [for (int i = 35; i >= 0; i -= 5) alphabet[(value >> i) & 31]]
        .join();
  }

  static String openToken(ChatMessageView m, String? sender) {
    final text = m.text.length > 5 ? m.text.substring(0, 5) : m.text;
    // Open uses the native Dart VM's string hash on Android.
    final input = '${_seconds(m)}${sender ?? ''}$text';
    return (input.hashCode & 65535).toRadixString(16).padLeft(4, '0');
  }

  static String encode(
    ChatMessageView target,
    String emoji, {
    required bool channel,
  }) => '${channel ? '@[${target.senderName}]' : ''}$emoji\n${token(target)}';
  static String preview(ChatMessageView m, {required bool channel}) {
    final reaction = parse(m, channel: channel);
    return reaction == null ? m.text : 'Reacted ${reaction.emoji}';
  }
}

typedef Reactors = Map<String, Set<String?>>;

/// Rebuild from durable thread rows so order, restarts and paging are immaterial.
/// A null reactor denotes this phone, distinct from a peer claiming "You".
class ReactionThread {
  final messages = <ChatMessageView>[];
  final byId = <String, Reactors>{};
  final anchors = <String, String>{};
  ReactionThread(
    List<ChatMessageView> rows, {
    required bool channel,
    required String localName,
    required String peer,
    bool enabled = true,
  }) {
    final parsed = <String, Reaction>{};
    if (enabled) {
      for (final row in rows) {
        final reaction = Reaction.parse(row, channel: channel);
        if (reaction != null) parsed[row.id] = reaction;
      }
    }
    if (parsed.isEmpty) {
      messages.addAll(rows);
      return;
    }
    final targets = <(String, String?), String?>{};
    void index((String, String?) key, String id) {
      // A short Open hash can identify several messages. Never guess.
      targets[key] = targets.containsKey(key) ? null : id;
    }

    for (final row in rows) {
      if (row.txtType != 0 || parsed.containsKey(row.id)) continue;
      final name = channel
          ? (row.isOutbound ? localName : row.senderName)
          : null;
      if (channel && (name == null || name.isEmpty)) continue;
      index((Reaction.token(row), name), row.id);
      index((Reaction.openToken(row, name), null), row.id);
    }
    for (final row in rows) {
      final reaction = parsed[row.id];
      final target = reaction == null
          ? null
          : targets[(reaction.hash, reaction.name)];
      if (target == null ||
          reaction == null ||
          row.isOutbound &&
              row.status != MessageStatus.acknowledged &&
              row.status != MessageStatus.sent) {
        messages.add(row);
        continue;
      }
      anchors[row.id] = target;
      final actor = row.isOutbound
          ? null
          : channel
          ? row.senderName ?? 'Unknown'
          : peer;
      ((byId[target] ??= {})[reaction.emoji] ??= {}).add(actor);
    }
  }
}
