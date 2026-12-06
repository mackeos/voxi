/// A small server for tests: enough of the protocol to bring a [TsConnection]
/// to `ready` over a loopback, with hooks for a test to interfere.
///
/// The server answers each datagram as it arrives and records what it got:
/// acknowledgements, commands and pings. By default it does what the handshake
/// needs and sends a fixed welcome sequence; a test can replace that with
/// [onCommand], drop datagrams, hold them or send them again.
///
/// It is a test aid, not a server: one client, no reordering of its own, and
/// no checks beyond the ones that make a failing test say why.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

import 'vectors.dart';

/// The key exchange the server offers.
enum Exchange { expanded, legacy }

/// The server's Init1 packets, as recorded from the reference: its greeting
/// and the two numbered steps that follow it.
final Map<String, Object?> _init1 =
    (vectors('reference_vectors')['init1'] as Map<String, Object?>);

/// The recorded license chain, its proof and the server key that goes with it.
final Map<String, Object?> _expanded =
    (vectors('reference_vectors')['expanded'] as Map<String, Object?>);

class FakeServer {
  FakeServer(
    this.transport, {
    required this.exchange,
    this.legacyAnswer = 'initivexpand',
    this.challengeLevel = 0,
    Random? random,
  }) : _random = random ?? Random(11) {
    identity = TsIdentity.generate(_random);
  }

  final Transport transport;
  final Exchange exchange;

  /// What the legacy answer is called: `initivexpand` in the protocol
  /// description, `clientinitiv` in some implementations.
  final String legacyAnswer;

  /// The level of the puzzle the server demands.
  final int challengeLevel;
  final Random _random;

  late final TsIdentity identity;
  late final SessionCrypto crypto = SessionCrypto(identity);

  /// The private half of the key the client uses for `clientek` on the
  /// expanded path. The secret follows from it, so the server has to know it:
  /// a test feeds the client the bytes to draw.
  Uint8List ephemeralPrivate = Uint8List(0);

  /// What the server does with a command. [handshake] is the default.
  void Function(FakeServer server, TsCommand command)? onCommand;

  /// An `error` sent instead of the key exchange, when the server refuses.
  String? refusal;

  /// Whether the challenge is sent twice in a row, as a server does when its
  /// first one seems lost; the client's answer is then expected twice.
  bool repeatChallenge = false;

  /// Rows of `notifycliententerview` sent once the tree is complete.
  List<String> welcomeClients = [ownClient, otherClient];

  /// Every datagram the server built, held ones included.
  final List<Uint8List> sent = [];

  /// The commands that arrived whole, in order.
  final List<TsCommand> commands = [];

  /// The Init1 steps the client's packets answered, in order.
  final List<int> init1Steps = [];

  /// How often each command packet of the client was acknowledged.
  final Map<int, int> commandAcks = {};

  final List<int> pingsReceived = [];
  final List<int> pongsReceived = [];

  /// Why the server could not follow the client, if it could not.
  final List<String> problems = [];

  /// Datagrams kept by [holdNext] until [release].
  final List<Uint8List> held = [];

  /// The packet types of the datagrams dropped by [dropNext].
  final List<int> dropped = [];

  final List<int> _drop = [];
  bool _loseStep4 = false;
  bool _holdNext = false;
  int step4Received = 0;
  String? clientAlpha;
  String? clientOmega;
  String? clientEk;
  int _initStep = 0;
  final List<int> _nextIds = List.filled(9, 0);
  final List<int> _assembling = [];
  int _assembleNext = 0;
  StreamSubscription<Uint8List>? _subscription;

  /// What `initserver` says; `aclid` is the client's own id.
  static const String initServer =
      r'initserver virtualserver_id=1 virtualserver_name=Loopback\sServer virtualserver_welcomemessage=Welcome virtualserver_platform=Linux virtualserver_version=3.13.7 virtualserver_unique_identifier=bZF7f9pBmXpFs6NaDrIqU7qS4wA= virtualserver_maxclients=32 virtualserver_country_code=DE aclid=12';

  static const String channelList =
      r'channellist cid=1 cpid=0 channel_order=0 channel_name=Lobby channel_flag_default=1 channel_topic=Welcome\sback|cid=2 cpid=1 channel_order=1 channel_name=Gaming\sRoom|cid=3 cpid=1 channel_order=2 channel_name=[spacer]─────';

  static const String ownClient =
      r'notifycliententerview cfid=0 ctid=1 reasonid=0 clid=12 client_database_id=17 client_unique_identifier=oHd9xGhxq0aBs7NtCzOWu3iGtl0= client_nickname=Loopback\sMe client_servergroups=6,7 client_channel_group_id=8';

  static const String otherClient =
      r'notifycliententerview cfid=0 ctid=2 reasonid=0 clid=13 client_database_id=18 client_unique_identifier=nV8jG0uYxJTrW1zP3jKvQm9CsdE= client_nickname=Guest\p1 client_servergroups=6 client_channel_group_id=8 client_is_channel_commander=1 client_country=DE';

  void start() {
    _subscription = transport.datagrams.listen(_onDatagram);
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
  }

  /// Drops the next datagram of [type] without reacting to it.
  void dropNext(int type) => _drop.add(type);

  /// Loses the client's answer to the challenge, once.
  void loseStep4Once() => _loseStep4 = true;

  /// Keeps the next datagram the server builds, until [release].
  void holdNext() => _holdNext = true;

  /// Sends what [holdNext] kept, oldest first.
  void release() {
    final pending = List<Uint8List>.of(held);
    held.clear();
    for (final datagram in pending) {
      transport.send(datagram);
    }
  }

  /// Sends a datagram the server built earlier once more.
  void resend(Uint8List datagram) => transport.send(datagram);

  /// The default [onCommand]: the answers the handshake needs, then the
  /// welcome sequence.
  static void handshake(FakeServer server, TsCommand command) {
    switch (command.name) {
      case 'clientek':
        server.clientEk = command.params['ek'];
      case 'clientinit':
        server.sendCommand(initServer);
        server.sendCommand(channelList);
        server.sendCommand('channellistfinished');
        for (final row in server.welcomeClients) {
          server.sendCommand(row);
        }
    }
  }

  /// An [onCommand] for a server that answers nothing, for a test of a
  /// command that is left waiting.
  static void ignore(FakeServer server, TsCommand command) {}

  // ---- Sending ----------------------------------------------------------------

  /// Sends a command in one packet.
  void sendCommand(String text, {bool dummy = false}) =>
      sendBytes(utf8.encode(text), dummy: dummy);

  /// Sends command bytes, in packets of at most [fragmentSize] bytes.
  void sendBytes(
    List<int> bytes, {
    int fragmentSize = 0,
    bool compressed = false,
    bool dummy = false,
  }) {
    final chunks = <List<int>>[];
    if (fragmentSize <= 0 || bytes.length <= fragmentSize) {
      chunks.add(bytes);
    } else {
      for (var position = 0;
          position < bytes.length;
          position += fragmentSize) {
        chunks.add(
          bytes.sublist(position, min(position + fragmentSize, bytes.length)),
        );
      }
    }
    for (var i = 0; i < chunks.length; i++) {
      var flags = PacketFlags.newProtocol;
      if (chunks.length > 1 && (i == 0 || i == chunks.length - 1)) {
        flags |= PacketFlags.fragmented;
      }
      if (compressed && i == 0) flags |= PacketFlags.compressed;
      _sendPacket(PacketTypes.command, chunks[i], flags, dummy: dummy);
    }
  }

  /// Sends a command as if it needed no key, which the client must refuse.
  void sendUnencryptedCommand(String text) => _sendPacket(
        PacketTypes.command,
        utf8.encode(text),
        PacketFlags.newProtocol | PacketFlags.unencrypted,
      );

  /// Asks whether the client is still there; returns the ping's packet id.
  int sendPing() {
    final id = _nextIds[PacketTypes.ping];
    _sendPacket(PacketTypes.ping, const [], PacketFlags.unencrypted);
    return id;
  }

  void _sendInit1(Uint8List payload) => _emit(
        concatBytes([
          init1Tag,
          u16Bytes(101),
          [PacketTypes.init1 | PacketFlags.unencrypted],
          payload,
        ]),
      );

  void _sendPacket(int type, List<int> data, int flags, {bool dummy = false}) {
    final id = _nextIds[type];
    _nextIds[type] = (id + 1) & 0xffff;
    final header = Uint8List.fromList([...u16Bytes(id), type | flags]);
    if (flags & PacketFlags.unencrypted != 0) {
      _emit(concatBytes([crypto.fakeSignature, header, data]));
      return;
    }
    final keyNonce = crypto.getKeyNonce(
      fromServer: true,
      packetId: id,
      generation: 0,
      packetType: type,
      dummy: dummy,
    );
    final sealed = eaxEncrypt(keyNonce.key, keyNonce.nonce, header, data);
    _emit(concatBytes([
      sealed.tag.sublist(0, macSize),
      header,
      sealed.ciphertext,
    ]));
  }

  void _emit(Uint8List datagram) {
    sent.add(datagram);
    if (_holdNext) {
      _holdNext = false;
      held.add(datagram);
      return;
    }
    transport.send(datagram);
  }

  // ---- Receiving ---------------------------------------------------------------

  void _onDatagram(Uint8List raw) {
    if (raw.length < macSize + serverHeaderSize) {
      problems.add('a datagram of ${raw.length} bytes');
      return;
    }
    if (raw.length >= macSize &&
        _sameBytes(raw.sublist(0, macSize), init1Tag)) {
      _onInit1(raw.sublist(macSize + clientHeaderSize));
      return;
    }
    if (raw.length < macSize + clientHeaderSize) {
      problems.add('a datagram of ${raw.length} bytes');
      return;
    }
    final id = be16(raw, macSize);
    final typeFlagged = raw[macSize + 4];
    final type = packetTypeOf(typeFlagged);
    if (_takeDrop(type)) return;

    final header = raw.sublist(macSize, macSize + clientHeaderSize);
    final payload = raw.sublist(macSize + clientHeaderSize);
    final tag = raw.sublist(0, macSize);

    if (typeFlagged & PacketFlags.unencrypted != 0) {
      if (!_sameBytes(tag, crypto.fakeSignature)) {
        problems.add('an unencrypted packet carried a wrong tag');
        return;
      }
      switch (type) {
        case PacketTypes.ping:
          pingsReceived.add(id);
          _sendPacket(PacketTypes.pong, u16Bytes(id), PacketFlags.unencrypted);
        case PacketTypes.pong:
          pongsReceived.add(be16(payload, 0));
      }
      return;
    }

    final opened = _open(type, id, header, payload, tag);
    if (opened == null) {
      problems.add('cannot open a packet of type $type, id $id');
      return;
    }
    switch (type) {
      case PacketTypes.ack:
        if (opened.data.length >= 2) {
          final acked = be16(opened.data, 0);
          commandAcks[acked] = (commandAcks[acked] ?? 0) + 1;
        }
      case PacketTypes.command:
        _onCommand(
          id,
          opened.data,
          typeFlagged & PacketFlags.fragmented != 0,
          typeFlagged & PacketFlags.compressed != 0,
          opened.dummy,
        );
    }
  }

  /// Opens a client packet: under the session key, or under the placeholder
  /// for the one command that is sent with it after the keys exist.
  ({Uint8List data, bool dummy})? _open(
    int type,
    int id,
    Uint8List header,
    Uint8List payload,
    Uint8List tag,
  ) {
    final candidates = crypto.cryptoInitComplete ? [false, true] : [true];
    for (final dummy in candidates) {
      try {
        final keyNonce = crypto.getKeyNonce(
          fromServer: false,
          packetId: id,
          generation: 0,
          packetType: type,
          dummy: dummy,
        );
        return (
          data: eaxDecrypt(keyNonce.key, keyNonce.nonce, header, payload, tag),
          dummy: dummy,
        );
      } on Object {
        // Not under this key; the next one may fit.
      }
    }
    return null;
  }

  bool _takeDrop(int type) {
    final index = _drop.indexOf(type);
    if (index < 0) return false;
    _drop.removeAt(index);
    dropped.add(type);
    return true;
  }

  void _onInit1(Uint8List payload) {
    if (_takeDrop(PacketTypes.init1)) return;
    if (_initStep == 4) {
      step4Received++;
      if (_loseStep4) {
        _loseStep4 = false;
        return;
      }
      _onClientInitIv(payload);
      return;
    }

    // What a packet must start with: the first carries the version, the echo
    // of the greeting begins with 1, and the numbered answers carry the step
    // number, behind the version for step 2 and as the first byte for step 3.
    const expected = [initVersion, 1, 2, 3];
    final marker = _initStep == 0
        ? be32(payload)
        : _initStep == 2
            ? payload[4]
            : payload[0];
    if (marker != expected[_initStep]) {
      problems.add('step $_initStep was answered with marker $marker');
      return;
    }
    init1Steps.add(_initStep);
    switch (_initStep) {
      case 0:
        _sendInit1(_recorded('step0'));
      case 1:
        _sendInit1(_recorded('step1'));
      case 2:
        _sendInit1(_recorded('step2'));
      case 3:
        _sendInit1(challenge());
        if (repeatChallenge) _sendInit1(challenge());
    }
    _initStep++;
  }

  /// A recorded Init1 packet of the server.
  Uint8List _recorded(String step) =>
      hex((_init1[step] as Map<String, Object?>)['server'] as String);

  /// The recorded challenge, with the level this server demands.
  Uint8List challenge() {
    final data = _recorded('challenge');
    if (challengeLevel == 0) return data;
    final copy = Uint8List.fromList(data);
    copy[132] = challengeLevel;
    return copy;
  }

  void _onClientInitIv(Uint8List payload) {
    // Version, step, the challenge, the answer, then the command.
    final text = utf8.decode(payload.sublist(4 + 1 + 232 + 64));
    final command = parseCommand(text);
    if (command == null || command.name != 'clientinitiv') {
      problems.add('the answer to the challenge carried "$text"');
      return;
    }
    commands.add(command);
    final alpha = command.params['alpha']!;
    final omega = command.params['omega']!;
    clientAlpha = alpha;
    clientOmega = omega;

    final refusal = this.refusal;
    if (refusal != null) {
      sendCommand(refusal, dummy: true);
      return;
    }

    final beta = exchange == Exchange.expanded
        ? _expanded['beta'] as String
        : encodeBase64(
            List<int>.generate(alphaSize, (_) => _random.nextInt(256)));
    crypto.setSharedSecret(
      decodeBase64(alpha),
      decodeBase64(beta),
      exchange == Exchange.expanded ? _expandedShared() : _legacyShared(omega),
    );

    if (exchange == Exchange.expanded) {
      sendCommand(
        buildCommand('initivexpand2', {
          'l': _expanded['license'] as String,
          'omega': _expanded['omega'] as String,
          'proof': _expanded['proof'] as String,
          'beta': beta,
        }),
        dummy: true,
      );
    } else {
      sendCommand(
        buildCommand(legacyAnswer, {
          'alpha': alpha,
          'beta': beta,
          // The public key is sent as the client sends its own.
          'omega': identity.publicKey,
        }),
        dummy: true,
      );
    }
  }

  /// The secret of the older path: a P-256 Diffie-Hellman with the client.
  Uint8List _legacyShared(String clientOmega) {
    final point = p256DecodePoint(decodeTsPublicKey(decodeBase64(clientOmega)));
    final x = p256SharedX(identity.privateScalar, point);
    return Uint8List.fromList(sha1.convert(bigIntToBytes(x, 32)).bytes);
  }

  /// The secret of the current path, from the license and the client's key.
  Uint8List _expandedShared() {
    final license = decodeBase64(_expanded['license'] as String);
    return curveSharedSecret(
        parseLicenses(license).deriveKey(), ephemeralPrivate);
  }

  void _onCommand(
    int id,
    Uint8List data,
    bool fragmented,
    bool compressed,
    bool dummy,
  ) {
    _sendPacket(PacketTypes.ack, u16Bytes(id), 0, dummy: dummy);
    if (_assembling.isEmpty) {
      if (!fragmented) {
        _handle(data);
        return;
      }
      _assembling.addAll(data);
      _assembleNext = (id + 1) & 0xffff;
      return;
    }
    if (id != _assembleNext) {
      problems.add('a fragment between $id and $_assembleNext is missing');
      _assembling.clear();
      return;
    }
    _assembling.addAll(data);
    _assembleNext = (id + 1) & 0xffff;
    // The fragment that closes a command carries the flag again.
    if (fragmented) {
      final whole = Uint8List.fromList(_assembling);
      _assembling.clear();
      _handle(whole);
    }
  }

  void _handle(Uint8List bytes) {
    final text = utf8.decode(bytes);
    for (final row in splitCommandRows(text)) {
      final command = parseCommand(row);
      if (command == null) {
        problems.add('cannot read "$row"');
        continue;
      }
      commands.add(command);
      (onCommand ?? handshake)(this, command);
    }
  }
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
