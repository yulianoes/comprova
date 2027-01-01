import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const appName = 'Comprova';
const appVersion = '1.0.0';
const appAuthor = 'Yuliano Silva';
const appCopyright = '© 2027 $appAuthor. Software livre, licença GPL-3.0.';

/// Licenças dos recursos gráficos, mostradas com as dos pacotes.
void registerAssetLicenses() => LicenseRegistry.addLicense(() async* {
  for (final (name, file) in const [
    ('Archivo', 'assets/fonts/OFL.txt'),
    ('Phosphor Icons', 'assets/fonts/PHOSPHOR.txt'),
  ]) {
    yield LicenseEntryWithLineBreaks([name], await rootBundle.loadString(file));
  }
});
