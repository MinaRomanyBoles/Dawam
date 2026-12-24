import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/preferences_repository.dart';

sealed class PreferencesEvent {}

class PreferencesStarted extends PreferencesEvent {}

class PreferencesLanguageSelected extends PreferencesEvent {
  PreferencesLanguageSelected(this.preference);
  final LanguagePreference preference;
}

class PreferencesState {
  const PreferencesState({
    this.preference = LanguagePreference.device,
    this.locale,
  });

  final LanguagePreference preference;
  final Locale? locale;
}

class PreferencesBloc extends Bloc<PreferencesEvent, PreferencesState> {
  PreferencesBloc(this._repository) : super(const PreferencesState()) {
    on<PreferencesStarted>(_onStarted);
    on<PreferencesLanguageSelected>(_onSelected);
  }

  final PreferencesRepository _repository;

  Future<void> _onStarted(
    PreferencesStarted event,
    Emitter<PreferencesState> emit,
  ) async {
    final preference = await _repository.loadLanguage();
    emit(
      PreferencesState(preference: preference, locale: _localeFor(preference)),
    );
  }

  Future<void> _onSelected(
    PreferencesLanguageSelected event,
    Emitter<PreferencesState> emit,
  ) async {
    await _repository.saveLanguage(event.preference);
    emit(
      PreferencesState(
        preference: event.preference,
        locale: _localeFor(event.preference),
      ),
    );
  }

  Locale? _localeFor(LanguagePreference preference) {
    switch (preference) {
      case LanguagePreference.arabic:
        return const Locale('ar');
      case LanguagePreference.english:
        return const Locale('en');
      case LanguagePreference.device:
        return null;
    }
  }
}
