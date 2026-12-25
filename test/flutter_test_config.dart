import 'dart:async';
import 'dart:io';

import 'package:dinpet/data/demo_catalog.dart';

// Preload outside widget tests' fake clock, as the demo entrypoint does.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await DemoCatalog.load(read: (path) => File(path).readAsString());
  await testMain();
}
