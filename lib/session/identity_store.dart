import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

/// The app's identity for this launch.
///
/// An identity is the key a server knows a client by. One is created the
/// first time it is needed and kept in memory until the app closes: nothing
/// is stored yet, so every launch starts from a new identity. Keeping it —
/// with the private key in the Android Keystore, never in plain storage —
/// is planned with the identity import and export of the next milestone.
class IdentityStore extends ChangeNotifier {
  TsIdentity? _identity;

  /// The identity, created on first use.
  Future<TsIdentity> identity() async =>
      _identity ??= TsIdentity.generate(Random.secure());

  /// The identity, if one was created in this launch.
  TsIdentity? get current => _identity;

  /// The security level of the identity: the zero bits with which a hash of
  /// its public key begins. A server refuses identities below the level it
  /// requires.
  int get securityLevel => _identity?.securityLevel ?? 0;

  /// Raises the identity to [target], one level at a time, and reports each
  /// level reached. The search runs off the interface's isolate.
  Future<TsIdentity> improveTo(
    int target, {
    void Function(int reached)? onLevel,
  }) async {
    var current = await identity();
    for (var level = current.securityLevel + 1; level <= target; level++) {
      current = await TsIdentity.upgradeTo(current, level);
      onLevel?.call(level);
    }
    _identity = current;
    notifyListeners();
    return current;
  }
}
