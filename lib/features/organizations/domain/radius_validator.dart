const int kDefaultVerificationRadiusM = 50;
const int kMaxVerificationRadiusM = 2147483647;

enum RadiusValidationError { blank, invalidFormat, nonPositive, overflow }

class RadiusParseResult {
  const RadiusParseResult.valid(this.value) : error = null;
  const RadiusParseResult.invalid(this.error) : value = null;

  final int? value;
  final RadiusValidationError? error;

  bool get isValid => value != null && error == null;
}

/// Normalizes Arabic-Indic (U+0660..U+0669) and Extended Arabic-Indic
/// (U+06F0..U+06F9) digits to ASCII 0-9 without mutating other characters.
String normalizeArabicDigits(String input) {
  final buffer = StringBuffer();
  for (final unit in input.codeUnits) {
    if (unit >= 0x0660 && unit <= 0x0669) {
      buffer.writeCharCode(0x30 + (unit - 0x0660));
    } else if (unit >= 0x06F0 && unit <= 0x06F9) {
      buffer.writeCharCode(0x30 + (unit - 0x06F0));
    } else {
      buffer.writeCharCode(unit);
    }
  }
  return buffer.toString();
}

/// Strictly validates positive whole-meter verification radii.
/// Rejects blank strings, zero, negative numbers, fractions, nonnumeric text,
/// and 32-bit integer overflow without silent clamping or minimum-of-50 rules.
RadiusParseResult parseVerificationRadius(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return const RadiusParseResult.invalid(RadiusValidationError.blank);
  }
  final normalized = normalizeArabicDigits(trimmed);
  if (RegExp(r'^-[0-9]+$').hasMatch(normalized)) {
    return const RadiusParseResult.invalid(RadiusValidationError.nonPositive);
  }
  if (!RegExp(r'^[0-9]+$').hasMatch(normalized)) {
    return const RadiusParseResult.invalid(RadiusValidationError.invalidFormat);
  }
  final parsed = BigInt.tryParse(normalized);
  if (parsed == null) {
    return const RadiusParseResult.invalid(RadiusValidationError.invalidFormat);
  }
  if (parsed <= BigInt.zero) {
    return const RadiusParseResult.invalid(RadiusValidationError.nonPositive);
  }
  if (parsed > BigInt.from(kMaxVerificationRadiusM)) {
    return const RadiusParseResult.invalid(RadiusValidationError.overflow);
  }
  return RadiusParseResult.valid(parsed.toInt());
}
