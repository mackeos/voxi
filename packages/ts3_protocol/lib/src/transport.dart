/// The datagram channel a connection runs on.
///
/// The connection speaks through this interface and never to a socket
/// directly, so a test can hand it a loopback instead of the network.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

abstract interface class Transport {
  /// Every datagram that arrives from the server.
  Stream<Uint8List> get datagrams;

  /// Sends one datagram to the server.
  void send(Uint8List datagram);

  /// Closes the channel. No datagram arrives after this.
  Future<void> close();
}

/// A UDP socket to one server.
///
/// Only datagrams from the server's address are delivered: the first packets
/// of a connection are not authenticated, so a datagram from anywhere else
/// must not be mistaken for the server's.
class UdpTransport implements Transport {
  UdpTransport._(this._socket, this._peer, this._port);

  final RawDatagramSocket _socket;
  final InternetAddress _peer;
  final int _port;
  final StreamController<Uint8List> _incoming = StreamController.broadcast();
  StreamSubscription<RawSocketEvent>? _subscription;

  /// Resolves [host], opens a socket and returns the transport.
  static Future<UdpTransport> connect(String host, int port) async {
    if (port < 1 || port > 65535) {
      throw ArgumentError.value(port, 'port', 'a port is from 1 to 65535');
    }
    final addresses = await InternetAddress.lookup(host);
    if (addresses.isEmpty) {
      throw SocketException('the host "$host" has no address');
    }
    final peer = addresses.firstWhere(
      (address) => address.type == InternetAddressType.IPv4,
      orElse: () => addresses.first,
    );
    final socket = await RawDatagramSocket.bind(
      peer.type == InternetAddressType.IPv4
          ? InternetAddress.anyIPv4
          : InternetAddress.anyIPv6,
      0,
    );
    final transport = UdpTransport._(socket, peer, port);
    transport._subscription = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      while (true) {
        final datagram = socket.receive();
        if (datagram == null) break;
        if (datagram.address.address == peer.address && datagram.port == port) {
          transport._incoming.add(datagram.data);
        }
      }
    }, onError: (Object error) {
      transport._incoming.addError(error);
    });
    return transport;
  }

  @override
  Stream<Uint8List> get datagrams => _incoming.stream;

  @override
  void send(Uint8List datagram) {
    _socket.send(datagram, _peer, _port);
  }

  @override
  Future<void> close() async {
    _subscription?.cancel();
    _socket.close();
    await _incoming.close();
  }
}

/// Two transports wired to each other, for tests: what one sends, the other
/// receives, with no network in between.
class LoopbackTransport implements Transport {
  LoopbackTransport._();

  final StreamController<Uint8List> _incoming = StreamController.broadcast();
  LoopbackTransport? _peer;

  /// Returns two transports connected to each other.
  static (LoopbackTransport, LoopbackTransport) pair() {
    final a = LoopbackTransport._();
    final b = LoopbackTransport._();
    a._peer = b;
    b._peer = a;
    return (a, b);
  }

  @override
  Stream<Uint8List> get datagrams => _incoming.stream;

  @override
  void send(Uint8List datagram) {
    // The other end may already be closed; a datagram to it is lost, as it
    // would be on a socket whose peer went away.
    final peer = _peer;
    if (peer != null && !peer._incoming.isClosed) peer._incoming.add(datagram);
  }

  @override
  Future<void> close() async {
    _incoming.close();
  }
}
