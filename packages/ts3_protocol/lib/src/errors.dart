/// The exceptions the protocol layer throws.
library;

/// The base of the errors a connection ends with or a call fails with.
class TsException implements Exception {
  const TsException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Nothing arrived from the server for a minute, or a packet of ours was not
/// acknowledged for a minute.
class ConnectionTimeoutException extends TsException {
  const ConnectionTimeoutException(
      [super.message = 'the server stopped answering']);
}

/// A command packet went missing and the ones after it waited for it longer
/// than the server would take to send it again.
class ConnectionStalledException extends TsException {
  const ConnectionStalledException()
      : super('a command from the server never arrived');
}

/// The server's puzzle asks for more work than this client will do.
class PuzzleTooHardException extends TsException {
  const PuzzleTooHardException(this.level)
      : super(
            'the server asks for a puzzle of level $level, above what this client will do');

  final int level;
}

/// The handshake's key material does not fit together, or the server is not
/// who it claims to be.
class HandshakeException extends TsException {
  const HandshakeException(super.message);

  @override
  String toString() => 'handshake failed: $message';
}

/// A packet that is not encrypted does not carry the tag the server must put
/// on such a packet, so it did not come from the server.
class FakeSignatureMismatch extends TsException {
  const FakeSignatureMismatch()
      : super(
            'the packet does not carry the expected tag of an unencrypted packet');
}

/// The server refused a command.
class ServerErrorException extends TsException {
  const ServerErrorException(this.id, String message, [this.extraMessage = ''])
      : super(message);

  /// The server's error number.
  final int id;

  /// The server's text for it.
  @override
  String get message => super.message;

  /// A detail the server adds to some errors, such as the permission that was
  /// missing.
  final String extraMessage;

  /// The server refused the connection because the security level of the
  /// client's identity is below the one it requires (`could not validate
  /// client identity`). A higher level is found by
  /// [TsIdentity.upgradeTo]; the server does not say which level it wants, so
  /// one is tried and raised until the server lets the client in.
  bool get identityRefused => id == 519;

  @override
  String toString() =>
      'server error $id: $message${extraMessage.isEmpty ? '' : ' ($extraMessage)'}';
}

/// An operation that needs a connection was attempted without one.
class NotConnectedException extends TsException {
  const NotConnectedException() : super('not connected to a server');
}

/// A command was not answered within its timeout.
class CommandTimeoutException extends TsException {
  const CommandTimeoutException(this.command)
      : super('the server did not answer "$command" in time');

  final String command;
}
