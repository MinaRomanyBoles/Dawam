enum LanguagePreference { device, arabic, english }

abstract class PreferencesRepository {
  Future<LanguagePreference> loadLanguage();
  Future<void> saveLanguage(LanguagePreference preference);
}
