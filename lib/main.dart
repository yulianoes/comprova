import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/about.dart';
import 'session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAssetLicenses();
  final support = await getApplicationSupportDirectory();
  final root = Directory(p.join(support.path, 'comprova'))
    ..createSync(recursive: true);

  // Exportações interrompidas não devem ficar em claro no disco.
  final leftovers = Directory(
    p.join((await getTemporaryDirectory()).path, 'partilha'),
  );
  if (leftovers.existsSync()) leftovers.deleteSync(recursive: true);

  await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  runApp(
    ProviderScope(
      overrides: [rootDirProvider.overrideWithValue(root)],
      child: const ComprovaApp(),
    ),
  );
}
