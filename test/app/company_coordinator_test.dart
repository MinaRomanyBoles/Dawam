import 'package:dawam/app/company_flow_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('drops stale company responses after a switch', () async {
    final coordinator = CompanyFlowCoordinator();
    coordinator.selectCompany('company-a');
    final started = coordinator.generation;

    final pending = coordinator.run('company-a', () async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return 'payload-a';
    });

    coordinator.selectCompany('company-b');
    final result = await pending;
    expect(result, isNull);
    expect(
      coordinator.acceptIfCurrent(
        companyId: 'company-a',
        startedGeneration: started,
        value: 'payload-a',
      ),
      isNull,
    );
    expect(coordinator.companyId, 'company-b');
  });

  test('accepts a response when no company has been selected yet', () {
    final coordinator = CompanyFlowCoordinator();
    expect(
      coordinator.acceptIfCurrent(
        companyId: 'company-a',
        startedGeneration: coordinator.generation,
        value: 'payload-a',
      ),
      'payload-a',
    );
  });
}
