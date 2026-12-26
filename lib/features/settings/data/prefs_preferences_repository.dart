import 'package:shared_preferences/shared_preferences.dart';

import '../domain/preferences_repository.dart';

class PrefsPreferencesRepository implements PreferencesRepository {
  static const _key = 'dawam.language';

  @override
  Future<LanguagePreference> loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    switch (prefs.getString(_key)) {
      case 'ar':
        return LanguagePreference.arabic;
      case 'en':
        return LanguagePreference.english;
      default:
        return LanguagePreference.device;
    }
  }

  @override
  Future<void> saveLanguage(LanguagePreference preference) async {
    final prefs = await SharedPreferences.getInstance();
    switch (preference) {
      case LanguagePreference.arabic:
        await prefs.setString(_key, 'ar');
      case LanguagePreference.english:
        await prefs.setString(_key, 'en');
      case LanguagePreference.device:
        await prefs.remove(_key);
    }
  }
}
