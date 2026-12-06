/// The protocol core of voxi: a client for TeamSpeak 3 and TeaSpeak servers
/// written in Dart, with no dependency on the official client.
///
/// ```dart
/// final transport = await UdpTransport.connect('voice.example.com', 9987);
/// final connection = TsConnection(
///   transport: transport,
///   identity: identity,
///   nickname: 'voxi',
/// );
/// final view = await connection.connect();
/// for (final cid in view.rootChannels) {
///   print(view.channel(cid)!.name);
/// }
/// ```
///
/// The layers, from the bottom up: [bytesOf] and its helpers, the command
/// codec ([parseCommand], [buildCommand]), the crypto ([SessionCrypto],
/// [TsIdentity]), the packet codec ([PacketTypes], [PacketFlags]), and the
/// connection itself ([TsConnection]) with its [ServerView].
library;

export 'src/bytes.dart';
export 'src/client_version.dart';
export 'src/command.dart';
export 'src/connection.dart';
export 'src/crypto/aes_eax.dart';
export 'src/crypto/ed25519.dart';
export 'src/crypto/license.dart';
export 'src/crypto/p256.dart';
export 'src/crypto/session_crypto.dart';
export 'src/errors.dart';
export 'src/events.dart';
export 'src/generation_window.dart';
export 'src/identity.dart';
export 'src/init1.dart';
export 'src/packet.dart';
export 'src/quicklz.dart';
export 'src/scheduler.dart';
export 'src/transport.dart';
export 'src/view.dart';
export 'src/view_store.dart';
