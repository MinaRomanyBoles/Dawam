import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('domain files do not import Flutter or Supabase', () {
    final root = Directory('lib');
    final violations = <String>[];
    for (final entity in root.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) {
        continue;
      }
      final normalized = entity.path.replaceAll('\\', '/');
      if (!normalized.contains('/domain/')) {
        continue;
      }
      final source = entity.readAsStringSync();
      if (source.contains('package:flutter/') ||
          source.contains('package:supabase') ||
          source.contains('package:flutter_bloc')) {
        violations.add(normalized);
      }
    }
    expect(violations, isEmpty, reason: violations.join(', '));
  });
}
