import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'app/di.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = AppDependencies.production();
  await dependencies.gateway.initialize();
  runApp(DawamApp(dependencies: dependencies));
}
