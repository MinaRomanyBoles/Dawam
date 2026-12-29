import 'package:dawam/core/time/assignment_dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('assignmentActiveOn uses inclusive start and exclusive end', () {
    const range = '[2026-03-01,2026-03-04)';
    expect(assignmentActiveOn(range, DateTime.utc(2026, 3, 1)), isTrue);
    expect(assignmentActiveOn(range, DateTime.utc(2026, 3, 3)), isTrue);
    expect(assignmentActiveOn(range, DateTime.utc(2026, 3, 4)), isFalse);
    expect(
      assignmentActiveOn('[2026-03-04,)', DateTime.utc(2026, 3, 4)),
      isTrue,
    );
  });
}
