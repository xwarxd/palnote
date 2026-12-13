import 'package:uuid/uuid.dart';

const Uuid _uuid = Uuid();

/// A new random identifier for stored records.
String newId() => _uuid.v4();

/// Stable 32-bit FNV-1a hash of [input]. Used to derive notification ids from
/// record ids, so the same task always maps to the same notification slots.
int stableHash(String input) {
  var hash = 0x811c9dc5;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}
