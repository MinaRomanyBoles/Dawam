import 'package:dawam/features/settings/data/prefs_preferences_repository.dart';
import 'package:dawam/features/settings/domain/preferences_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('manual language preference survives a reload', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = PrefsPreferencesRepository();
    expect(await repo.loadLanguage(), LanguagePreference.device);
    await repo.saveLanguage(LanguagePreference.arabic);
    expect(
      await PrefsPreferencesRepository().loadLanguage(),
      LanguagePreference.arabic,
    );
    await repo.saveLanguage(LanguagePreference.english);
    expect(
      await PrefsPreferencesRepository().loadLanguage(),
      LanguagePreference.english,
    );
  });
}
