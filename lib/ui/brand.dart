import 'package:material_ui/material_ui.dart';

import '../core/about.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 64});
  final double size;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .225),
    child: Image.asset(
      'assets/brand/icon.png',
      width: size,
      height: size,
      semanticLabel: appName,
      filterQuality: FilterQuality.medium,
    ),
  );
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.logo = 64});
  final double logo;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      AppLogo(size: logo),
      const SizedBox(height: 12),
      ExcludeSemantics(
        child: Text(appName, style: Theme.of(context).textTheme.titleLarge),
      ),
    ],
  );
}

class Signature extends StatelessWidget {
  const Signature({super.key});
  @override
  Widget build(BuildContext context) => Text(
    'Criado por $appAuthor',
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.bodySmall,
  );
}
