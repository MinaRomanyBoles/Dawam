import 'dart:io';

import 'package:dawam/app/app.dart';
import 'package:dawam/core/design/aurora_widgets.dart';
import 'package:dawam/features/attendance/domain/punch_models.dart';
import 'package:dawam/features/attendance/presentation/bloc/punch_bloc.dart';
import 'package:dawam/features/attendance/presentation/pages/offline_page.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_page.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_receipt_page.dart';
import 'package:dawam/features/attendance/presentation/pages/unknown_outcome_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import 'live_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<HttpServer> startDropProxy({
    required WidgetTester tester,
    required void Function() onDrop,
    bool Function()? shouldDrop,
    Duration delay = Duration.zero,
  }) async {
    final proxy = await runLive(
      tester,
      () => HttpServer.bind(InternetAddress.loopbackIPv4, 54329),
    );
    final client = HttpClient();
    var dropped = false;
    proxy.listen((request) async {
      final body = await request.fold<List<int>>(<int>[], (prev, chunk) {
        prev.addAll(chunk);
        return prev;
      });
      final upstream = await client.openUrl(
        request.method,
        Uri.parse('http://127.0.0.1:54321${request.uri}'),
      );
      request.headers.forEach((name, values) {
        if (name.toLowerCase() == 'host' ||
            name.toLowerCase() == 'content-length') {
          return;
        }
        upstream.headers.set(name, values);
      });
      upstream.add(body);
      final response = await upstream.close();
      final bytes = await response.fold<List<int>>(<int>[], (prev, chunk) {
        prev.addAll(chunk);
        return prev;
      });
      if (delay > Duration.zero && request.uri.path.contains('record-punch')) {
        await Future<void>.delayed(delay);
      }
      final drop =
          request.uri.path.contains('record-punch') &&
          response.statusCode == 200 &&
          !dropped &&
          (shouldDrop?.call() ?? true);
      if (drop) {
        dropped = true;
        onDrop();
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      response.headers.forEach((name, values) {
        final lower = name.toLowerCase();
        if (lower == 'content-length' ||
            lower == 'transfer-encoding' ||
            lower == 'content-encoding') {
          return;
        }
        request.response.headers.set(name, values);
      });
      request.response.statusCode = response.statusCode;
      request.response.add(bytes);
      await request.response.close();
    });
    addTearDown(() async {
      await proxy.close(force: true);
      client.close(force: true);
    });
    return proxy;
  }

  Future<void> submitLivePunch(
    WidgetTester tester, {
    required Locale locale,
    required PunchAction action,
    required String employeeCode,
    FakeConnectivity? connectivity,
  }) async {
    final deps = await runLive(
      tester,
      () => liveDependencies(
        locationGateway: CountingLocationGateway(insideReading()),
        supabaseUrl: 'http://127.0.0.1:54329',
        connectivity: connectivity,
      ),
    );
    await tester.pumpWidget(DawamApp(dependencies: deps, locale: locale));
    await pumpUntil(
      tester,
      () => find.byType(PrimaryButton).evaluate().isNotEmpty,
    );
    await tester.tap(find.byType(PrimaryButton).first);
    await pumpUntil(tester, () => find.byType(PunchPage).evaluate().isNotEmpty);
    if (action == PunchAction.out) {
      await tester.tap(
        find.text(locale.languageCode == 'ar' ? 'انصراف' : 'Check out'),
      );
      await tester.pump();
    }
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), employeeCode);
    await tester.enterText(fields.at(1), liveSecret('ACC_EMPLOYEE_PIN'));
    await tester.tap(
      find.text(
        action == PunchAction.out
            ? (locale.languageCode == 'ar'
                  ? 'تأكيد الانصراف'
                  : 'Confirm check-out')
            : (locale.languageCode == 'ar'
                  ? 'تأكيد الحضور'
                  : 'Confirm check-in'),
      ),
    );
    final complete = find.text(
      action == PunchAction.out
          ? (locale.languageCode == 'ar'
                ? 'إتمام الانصراف'
                : 'Complete check-out')
          : (locale.languageCode == 'ar'
                ? 'إتمام التسجيل'
                : 'Complete check-in'),
    );
    await pumpUntil(
      tester,
      () =>
          complete.evaluate().isNotEmpty ||
          find.byType(UnknownOutcomePage).evaluate().isNotEmpty ||
          find.byType(PunchReceiptPage).evaluate().isNotEmpty ||
          find.byType(OfflinePage).evaluate().isNotEmpty,
    );
    final visibleComplete = complete.hitTestable();
    if (visibleComplete.evaluate().isNotEmpty) {
      await tester.tap(visibleComplete);
    }
  }

  Future<void> recoverAndAssert(
    WidgetTester tester, {
    required String employeeCode,
    required PunchAction action,
    required String recoverLabel,
    required String doneLabel,
  }) async {
    expect(find.byType(UnknownOutcomePage), findsOneWidget);
    final bloc = tester
        .element(find.byType(UnknownOutcomePage))
        .read<PunchBloc>();
    final originalId = bloc.state.requestId;
    final wire = action == PunchAction.out ? 'OUT' : 'IN';
    final before = await runLive(
      tester,
      () => psql(
        "SELECT p.id::text || '|' || p.occurred_at::text FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '$employeeCode' AND p.action = '$wire' ORDER BY p.occurred_at DESC LIMIT 1;",
      ),
    );
    final recoverFields = find.descendant(
      of: find.byType(UnknownOutcomePage),
      matching: find.byType(TextField),
    );
    await tester.enterText(recoverFields.at(0), employeeCode);
    await tester.enterText(recoverFields.at(1), liveSecret('ACC_EMPLOYEE_PIN'));
    await tester.pump();
    await tester.ensureVisible(find.text(recoverLabel));
    await tester.tap(find.text(recoverLabel));
    await tester.pump();
    if (find.byType(UnknownOutcomePage).evaluate().isNotEmpty &&
        find.text(recoverLabel).evaluate().isNotEmpty) {
      await tester.tap(find.text(recoverLabel));
    }
    await pumpUntil(
      tester,
      () => find.byType(PunchReceiptPage).evaluate().isNotEmpty,
    );
    expect(bloc.state.requestId, originalId);
    expect(find.byType(PunchReceiptPage), findsOneWidget);
    expect(bloc.state.receipt?.branchName, isNotNull);
    expect(bloc.state.receipt?.branchName, isNotEmpty);
    expect(find.text(bloc.state.receipt!.branchName!), findsOneWidget);
    final after = await runLive(
      tester,
      () => psql(
        "SELECT count(*)::text || '|' || min(p.id::text) || '|' || min(p.occurred_at::text) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '$employeeCode' AND p.action = '$wire';",
      ),
    );
    expect(after.startsWith('1|'), isTrue);
    expect(before, '${after.split('|')[1]}|${after.split('|')[2]}');
    await tester.tap(find.text(doneLabel));
    await tester.pump();
    expect(bloc.state.pin, isEmpty);
    expect(bloc.state.employeeCode, isEmpty);
    expect(bloc.state.challenge, isNull);
    expect(bloc.state.location, isNull);
    await finishLiveWidgetTest(tester);
  }

  testWidgets('live T15 IN EN drops committed reply then recovers same receipt', (
    tester,
  ) async {
    if (!liveConfigured()) {
      return;
    }
    HttpOverrides.global = AllowRealHttp();
    var dropped = false;
    await startDropProxy(tester: tester, onDrop: () => dropped = true);
    final ids = loadLiveIds();
    await submitLivePunch(
      tester,
      locale: const Locale('en'),
      action: PunchAction.inn,
      employeeCode: ids['empT15Code'],
    );
    await pumpUntil(
      tester,
      () => find.byType(UnknownOutcomePage).evaluate().isNotEmpty,
    );
    expect(dropped, isTrue);
    final committed = await runLive(
      tester,
      () => psql(
        "SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids['empT15Code']}';",
      ),
    );
    expect(committed, '1');
    await recoverAndAssert(
      tester,
      employeeCode: ids['empT15Code'],
      action: PunchAction.inn,
      recoverLabel: 'Check previous attempt',
      doneLabel: 'Done',
    );
  });

  testWidgets(
    'live T15 OUT AR drops committed reply then recovers same receipt',
    (tester) async {
      if (!liveConfigured()) {
        return;
      }
      HttpOverrides.global = AllowRealHttp();
      var dropped = false;
      await startDropProxy(tester: tester, onDrop: () => dropped = true);
      final ids = loadLiveIds();
      await submitLivePunch(
        tester,
        locale: const Locale('ar'),
        action: PunchAction.out,
        employeeCode: ids['empOutCode'],
      );
      await pumpUntil(
        tester,
        () => find.byType(UnknownOutcomePage).evaluate().isNotEmpty,
      );
      expect(dropped, isTrue);
      await recoverAndAssert(
        tester,
        employeeCode: ids['empOutCode'],
        action: PunchAction.out,
        recoverLabel: 'التحقق من المحاولة السابقة',
        doneLabel: 'إنهاء',
      );
    },
  );

  testWidgets('live T15 lost reply with connectivity loss shows S04 then S05', (
    tester,
  ) async {
    if (!liveConfigured()) {
      return;
    }
    HttpOverrides.global = AllowRealHttp();
    final connectivity = FakeConnectivity();
    var dropped = false;
    await startDropProxy(
      tester: tester,
      onDrop: () {
        dropped = true;
        connectivity.setOnline(false);
      },
    );
    final ids = loadLiveIds();
    await submitLivePunch(
      tester,
      locale: const Locale('en'),
      action: PunchAction.inn,
      employeeCode: ids['empInCode'],
      connectivity: connectivity,
    );
    await pumpUntil(
      tester,
      () => find.byType(OfflinePage).evaluate().isNotEmpty,
    );
    expect(dropped, isTrue);
    expect(find.byType(UnknownOutcomePage), findsNothing);
    connectivity.setOnline(true);
    await pumpUntil(
      tester,
      () => find.byType(UnknownOutcomePage).evaluate().isNotEmpty,
    );
    await recoverAndAssert(
      tester,
      employeeCode: ids['empInCode'],
      action: PunchAction.inn,
      recoverLabel: 'Check previous attempt',
      doneLabel: 'Done',
    );
  });

  testWidgets(
    'live T15 IN AR drops committed reply then recovers same receipt',
    (tester) async {
      if (!liveConfigured()) {
        return;
      }
      HttpOverrides.global = AllowRealHttp();
      var dropped = false;
      await startDropProxy(tester: tester, onDrop: () => dropped = true);
      final ids = loadLiveIds();
      await submitLivePunch(
        tester,
        locale: const Locale('ar'),
        action: PunchAction.inn,
        employeeCode: ids['empT15ArCode'],
      );
      await pumpUntil(
        tester,
        () => find.byType(UnknownOutcomePage).evaluate().isNotEmpty,
      );
      expect(dropped, isTrue);
      await recoverAndAssert(
        tester,
        employeeCode: ids['empT15ArCode'],
        action: PunchAction.inn,
        recoverLabel: 'التحقق من المحاولة السابقة',
        doneLabel: 'إنهاء',
      );
    },
  );

  testWidgets(
    'live T15 OUT EN drops committed reply then recovers same receipt',
    (tester) async {
      if (!liveConfigured()) {
        return;
      }
      HttpOverrides.global = AllowRealHttp();
      var dropped = false;
      await startDropProxy(tester: tester, onDrop: () => dropped = true);
      final ids = loadLiveIds();
      await submitLivePunch(
        tester,
        locale: const Locale('en'),
        action: PunchAction.out,
        employeeCode: ids['empOutEnCode'],
      );
      await pumpUntil(
        tester,
        () => find.byType(UnknownOutcomePage).evaluate().isNotEmpty,
      );
      expect(dropped, isTrue);
      await recoverAndAssert(
        tester,
        employeeCode: ids['empOutEnCode'],
        action: PunchAction.out,
        recoverLabel: 'Check previous attempt',
        doneLabel: 'Done',
      );
    },
  );

  testWidgets('live T15 delayed committed reply still yields one receipt', (
    tester,
  ) async {
    if (!liveConfigured()) {
      return;
    }
    HttpOverrides.global = AllowRealHttp();
    await startDropProxy(
      tester: tester,
      onDrop: () {},
      shouldDrop: () => false,
      delay: const Duration(seconds: 2),
    );
    final ids = loadLiveIds();
    await submitLivePunch(
      tester,
      locale: const Locale('en'),
      action: PunchAction.inn,
      employeeCode: ids['empQuietCode'],
    );
    await pumpUntil(
      tester,
      () => find.byType(PunchReceiptPage).evaluate().isNotEmpty,
    );
    expect(find.byType(UnknownOutcomePage), findsNothing);
    final committed = await runLive(
      tester,
      () => psql(
        "SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids['empQuietCode']}';",
      ),
    );
    expect(committed, '1');
    await finishLiveWidgetTest(tester);
  });
}
