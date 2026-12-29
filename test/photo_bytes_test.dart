import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/widgets/photo_bytes.dart';

void main() {
  test('the same photo decodes to the same bytes instance', () {
    final first = base64Encode([1, 2, 3]);
    // A refreshed feed delivers an equal string, not the identical object.
    final again = base64Encode([1, 2, 3]);
    expect(identical(photoBytes(first), photoBytes(again)), isTrue);
    expect(photoBytes(base64Encode([4])), [4]);
    expect(() => photoBytes('not base64!'), throwsFormatException);
  });
}
