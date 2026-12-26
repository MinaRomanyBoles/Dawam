import 'dart:async';

class CompanyFlowCoordinator {
  CompanyFlowCoordinator();

  String? _companyId;
  int _generation = 0;
  final _changes = StreamController<String?>.broadcast();

  String? get companyId => _companyId;
  int get generation => _generation;
  Stream<String?> get changes => _changes.stream;

  void selectCompany(String companyId) {
    if (_companyId == companyId) {
      return;
    }
    _companyId = companyId;
    _generation += 1;
    _changes.add(companyId);
  }

  void clear() {
    _companyId = null;
    _generation += 1;
    _changes.add(null);
  }

  /// Returns [value] only if the company scope is still current.
  T? acceptIfCurrent<T>({
    required String companyId,
    required int startedGeneration,
    required T value,
  }) {
    if (_generation != startedGeneration) {
      return null;
    }
    if (_companyId != null && _companyId != companyId) {
      return null;
    }
    return value;
  }

  Future<T?> run<T>(String companyId, Future<T> Function() work) async {
    final started = _generation;
    final value = await work();
    return acceptIfCurrent(
      companyId: companyId,
      startedGeneration: started,
      value: value,
    );
  }

  void dispose() {
    _changes.close();
  }
}
