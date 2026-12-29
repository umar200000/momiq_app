import 'dart:convert';
import 'dart:typed_data';

final _decoded = <String, Uint8List>{};

/// Decoded bytes of a base64 photo, the same instance on every call.
///
/// Screens rebuild whenever fresh data arrives. Decoding anew each time hands
/// the image widget different bytes, so it reloads and the photo flickers.
Uint8List photoBytes(String encoded) {
  final bytes = _decoded.remove(encoded) ?? base64Decode(encoded);
  _decoded[encoded] = bytes; // most recently used goes last
  if (_decoded.length > 80) _decoded.remove(_decoded.keys.first);
  return bytes;
}
