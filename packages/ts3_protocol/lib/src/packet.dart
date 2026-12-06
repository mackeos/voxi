/// Packet types, flags and headers of the datagram protocol.
///
/// Every datagram is `tag (8 bytes) | header | payload`. The tag is the
/// first 8 bytes of the authentication tag, or a placeholder. A client
/// header is 5 bytes, `packet id (u16) | client id (u16) | type byte`; a
/// server header is 3 bytes, the same without the client id. The type byte
/// holds the type in its low nibble and the flags in its high nibble.
library;

import 'dart:typed_data';

import 'bytes.dart';

/// The packet types, the low nibble of the type byte.
abstract final class PacketTypes {
  static const int voice = 0;
  static const int voiceWhisper = 1;
  static const int command = 2;
  static const int commandLow = 3;
  static const int ping = 4;
  static const int pong = 5;
  static const int ack = 6;
  static const int ackLow = 7;
  static const int init1 = 8;
}

/// The flags, the high nibble of the type byte.
abstract final class PacketFlags {
  /// The packet is the first or the last fragment of a command.
  static const int fragmented = 0x10;

  /// The packet follows the newer command framing; set on every command.
  static const int newProtocol = 0x20;

  /// The reassembled payload is QuickLZ-compressed.
  static const int compressed = 0x40;

  /// The payload is in clear and the tag is the fake signature.
  static const int unencrypted = 0x80;
}

/// The tag of an Init1 packet, which is not encrypted.
final Uint8List init1Tag = Uint8List.fromList('TS3INIT1'.codeUnits);

const int macSize = 8;
const int clientHeaderSize = 5;
const int serverHeaderSize = 3;

/// The largest datagram the protocol sends; a larger one is dropped.
const int maxPacketSize = 500;

/// The largest datagram taken off the wire before anything is parsed.
const int maxDatagramSize = 4096;

/// The most payload a client packet carries: the datagram limit less its
/// tag and header.
const int maxClientPayload = maxPacketSize - macSize - clientHeaderSize;

/// The type in the low nibble of a type byte.
int packetTypeOf(int typeFlagged) => typeFlagged & 0x0f;

/// The flags in the high nibble of a type byte.
int packetFlagsOf(int typeFlagged) => typeFlagged & 0xf0;

/// A 5-byte client header.
Uint8List buildClientHeader(int packetId, int clientId, int typeFlagged) {
  final header = Uint8List(clientHeaderSize);
  setBe16(header, 0, packetId);
  setBe16(header, 2, clientId);
  header[4] = typeFlagged;
  return header;
}
