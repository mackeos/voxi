/// A window over packet ids, which wrap around after 65535.
///
/// Packet ids are 16 bits, so a long connection passes through them many
/// times. Each pass is a *generation*: the encryption key depends on it, and
/// the receive window uses it to tell a packet that is late from one that is
/// early. The window tracks a base, the first id it expects, and places every
/// id relative to that base.
library;

class GenerationWindow {
  GenerationWindow(this.modulus, this.size);

  /// The number of ids there are: 65536.
  final int modulus;

  /// How far ahead of the base an id may lie to count as current.
  final int size;

  int _base = 0;
  int _generation = 0;

  /// The generation of the ids at and after the base.
  int get generation => _generation;

  /// Moves the base [amount] ids on, counting the wraps of the id space.
  void advance(int amount) {
    if (amount <= 0) return;
    final moved = _base + amount;
    final steps = moved ~/ modulus;
    // The generation is a 32-bit field of the key derivation; it stops at its
    // largest value rather than wrapping.
    if (steps > 0) {
      _generation =
          _generation + steps > 0xffffffff ? 0xffffffff : _generation + steps;
    }
    _base = moved % modulus;
  }

  /// Moves the base to just past [value].
  void advanceToExcluded(int value) {
    var distance = value - _base;
    if (distance < 0) distance += modulus;
    advance(distance + 1);
  }

  /// Moves the base to just past a packet just received, if it is current. A
  /// late packet does not move the base backwards.
  void advanceAfter(int value) {
    final index = indexOf(value);
    if (index < 0) return;
    advance(index + 1);
  }

  /// Moves the base onto [value].
  void syncTo(int value) {
    var distance = value - _base;
    if (distance < 0) distance += modulus;
    advance(distance);
  }

  /// Whether [value] lies in the window.
  bool contains(int value) {
    final end = _base + size;
    if (end < modulus) return value >= _base && value < end;
    return value >= _base || value < end - modulus;
  }

  /// The offset of [value] from the base: negative for a stale id, `size` or
  /// more for one too far ahead.
  int indexOf(int value) {
    if (_isNextGeneration(value)) return value + modulus - _base;
    final index = value - _base;
    return _isBehindAcrossWrap(index) ? index - modulus : index;
  }

  /// Whether [value] is before the window: a packet whose acknowledgement
  /// was lost and that was sent again after the window moved past it.
  bool isOld(int value) => indexOf(value) < 0;

  /// Whether [value] is too far ahead of the window.
  bool isFuture(int value) => indexOf(value) >= size;

  /// The generation [value] belongs to.
  int generationOf(int value) {
    if (_isNextGeneration(value)) return _generation + 1;
    if (_isBehindAcrossWrap(value - _base)) return _generation - 1;
    return _generation;
  }

  /// Whether [value] has already wrapped and belongs to the next generation.
  bool _isNextGeneration(int value) =>
      _base > modulus - size && value < _base + size - modulus;

  /// Whether an id [index] past the base is really up to [size] behind it, in
  /// the generation before: the base has wrapped since. Before the first wrap
  /// no id lies behind the base across one.
  bool _isBehindAcrossWrap(int index) =>
      _generation > 0 && index >= size && index >= modulus - size;
}
