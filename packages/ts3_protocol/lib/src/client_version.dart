/// What the client tells the server about itself in `clientinit`.
///
/// The server checks the version and its signature and refuses a client it
/// does not accept, which is why the defaults are those of a well-known
/// official build. A holder can pass its own.
library;

class ClientVersion {
  const ClientVersion({
    required this.platform,
    required this.version,
    required this.sign,
  });

  /// The version the reference implementations send.
  static const ClientVersion reference = ClientVersion(
    platform: 'Windows',
    version: '3.?.? [Build: 5680278000]',
    sign:
        'DX5NIYLvfJEUjuIbCidnoeozxIDRRkpq3I9vVMBmE9L2qnekOoBzSenkzsg2lC9CMv8K5hkEzhr2TYUYSwUXCg==',
  );

  final String platform;
  final String version;

  /// The signature of [version], base64 of 64 bytes.
  final String sign;
}
