import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import '../core/design/aurora_theme.dart';
import '../core/l10n/app_localizations.dart';
import '../features/alerts/domain/alerts_repository.dart';
import '../features/attendance/domain/location_gateway.dart';
import '../features/attendance/domain/punch_repository.dart';
import '../features/attendance/presentation/bloc/punch_bloc.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/domain/biometric_gateway.dart';
import '../features/auth/domain/session_models.dart';
import '../features/auth/presentation/bloc/session_bloc.dart';
import '../features/dashboard/domain/dashboard_repository.dart';
import '../features/employees/domain/employee_repository.dart';
import '../features/organizations/domain/organization_repository.dart';
import '../features/periods/domain/period_repository.dart';
import '../features/reports/domain/report_repository.dart';
import '../features/reviews/domain/review_repository.dart';
import '../features/schedules/domain/schedule_repository.dart';
import '../features/sessions/domain/branch_session_repository.dart';
import '../features/settings/presentation/bloc/preferences_bloc.dart';
import 'company_flow_coordinator.dart';
import 'connectivity_cubit.dart';
import 'di.dart';
import 'router.dart';

class DawamApp extends StatefulWidget {
  const DawamApp({super.key, required this.dependencies, this.locale});

  final AppDependencies dependencies;
  final Locale? locale;

  @override
  State<DawamApp> createState() => _DawamAppState();
}

class _DawamAppState extends State<DawamApp> with WidgetsBindingObserver {
  late final SessionBloc _sessionBloc;
  late final PreferencesBloc _preferencesBloc;
  late final PunchBloc _punchBloc;
  late final ConnectivityCubit _connectivityCubit;
  late final GoRouter _router;
  StreamSubscription<Uri>? _links;
  StreamSubscription<SessionState>? _sessionSub;
  StreamSubscription<bool>? _connectivitySub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final deps = widget.dependencies;
    _sessionBloc = SessionBloc(
      authRepository: deps.authRepository,
      biometricGateway: deps.biometricGateway,
    )..add(const SessionStarted());
    _preferencesBloc = PreferencesBloc(deps.preferencesRepository)
      ..add(PreferencesStarted());
    _connectivityCubit = ConnectivityCubit(deps.connectivity);
    _punchBloc = PunchBloc(
      repository: deps.punchRepository,
      locationGateway: deps.locationGateway,
      connectivity: deps.connectivity,
    );
    _router = createRouter(
      sessionBloc: _sessionBloc,
      connectivityCubit: _connectivityCubit,
      coordinator: deps.companyFlowCoordinator,
      punchBloc: _punchBloc,
    );
    _sessionSub = _sessionBloc.stream.listen(_onSessionChanged);
    _connectivitySub = _connectivityCubit.stream.listen(
      (_) => _router.refresh(),
    );
    _listenLinks();
  }

  Future<void> _listenLinks() async {
    try {
      final appLinks = AppLinks();
      final initial = await appLinks.getInitialLink();
      if (initial != null) {
        _handleUri(initial);
      }
      _links = appLinks.uriLinkStream.listen(_handleUri);
    } catch (_) {}
  }

  void _handleUri(Uri uri) {
    if (uri.scheme != 'dawam') {
      return;
    }
    if (uri.host == 'branch') {
      final token = uri.queryParameters['token'] ?? '';
      _router.go('/branch?token=$token');
      return;
    }
    if (uri.host == 'auth' && uri.path.startsWith('/recovery')) {
      _sessionBloc.add(SessionLinkReceived(uri));
      _router.go(_authRoute('/auth/recovery', uri));
      return;
    }
    if (uri.host == 'auth' && uri.path.startsWith('/callback')) {
      _sessionBloc.add(SessionLinkReceived(uri));
      _router.go(_authRoute('/auth/callback', uri));
    }
  }

  String _authRoute(String path, Uri uri) {
    final query = uri.hasQuery ? '?${uri.query}' : '';
    final fragment = uri.fragment.isEmpty ? '' : '#${uri.fragment}';
    return '$path$query$fragment';
  }

  void _onSessionChanged(SessionState state) {
    _router.refresh();
    final path = _router.routerDelegate.currentConfiguration.uri.path;
    final managerVisible =
        path.startsWith('/manager') || path == '/auth/company';
    if (state.status == AuthStatus.locked && managerVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_sessionBloc.state.status == AuthStatus.locked) {
          _router.go('/auth/lock');
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_sessionBloc.state.status == AuthStatus.authenticated) {
        _sessionBloc.add(const SessionBackgrounded());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _links?.cancel();
    _sessionSub?.cancel();
    _connectivitySub?.cancel();
    _sessionBloc.close();
    _preferencesBloc.close();
    _punchBloc.close();
    _connectivityCubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deps = widget.dependencies;
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>.value(value: deps.authRepository),
        RepositoryProvider<BiometricGateway>.value(
          value: deps.biometricGateway,
        ),
        RepositoryProvider<OrganizationRepository>.value(
          value: deps.organizationRepository,
        ),
        RepositoryProvider<EmployeeRepository>.value(
          value: deps.employeeRepository,
        ),
        RepositoryProvider<ScheduleRepository>.value(
          value: deps.scheduleRepository,
        ),
        RepositoryProvider<BranchSessionRepository>.value(
          value: deps.sessionRepository,
        ),
        RepositoryProvider<PunchRepository>.value(value: deps.punchRepository),
        RepositoryProvider<LocationGateway>.value(value: deps.locationGateway),
        RepositoryProvider<DashboardRepository>.value(
          value: deps.dashboardRepository,
        ),
        RepositoryProvider<AlertsRepository>.value(
          value: deps.alertsRepository,
        ),
        RepositoryProvider<ReviewRepository>.value(
          value: deps.reviewRepository,
        ),
        RepositoryProvider<ReportRepository>.value(
          value: deps.reportRepository,
        ),
        RepositoryProvider<PeriodRepository>.value(
          value: deps.periodRepository,
        ),
        RepositoryProvider<CompanyFlowCoordinator>.value(
          value: deps.companyFlowCoordinator,
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider.value(value: _sessionBloc),
          BlocProvider.value(value: _preferencesBloc),
          BlocProvider.value(value: _punchBloc),
          BlocProvider.value(value: _connectivityCubit),
        ],
        child: BlocBuilder<PreferencesBloc, PreferencesState>(
          builder: (context, prefs) {
            final locale = widget.locale ?? prefs.locale;
            return MaterialApp.router(
              title: 'Dawam',
              debugShowCheckedModeBanner: false,
              theme: buildAuroraTheme(locale ?? const Locale('en')),
              locale: locale,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              localeResolutionCallback: (device, supported) {
                if (locale != null) {
                  return locale;
                }
                if (device?.languageCode == 'ar') {
                  return const Locale('ar');
                }
                return const Locale('en');
              },
              routerConfig: _router,
            );
          },
        ),
      ),
    );
  }
}
