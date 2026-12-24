import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('forty Arabic and English Stitch screen pairs are present', () {
    final dir = Directory('docs/05-Design/stitch');
    final files = dir
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.json'))
        .toList();
    expect(files.length, 42);
    var pairs = 0;
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      if (name == 'Aurora.json' || name == 'QA.json') {
        continue;
      }
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      expect(json['frames'], isA<List>(), reason: name);
      final frames = json['frames'] as List;
      expect(frames.length, greaterThanOrEqualTo(2), reason: name);
      pairs += 1;
    }
    expect(pairs, 40);
  });
}
