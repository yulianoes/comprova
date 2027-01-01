import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icons.dart';
import '../appearance.dart';
import '../core/about.dart';
import '../core/theme.dart';
import 'brand.dart';
import 'common.dart';

class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(appearanceProvider);
    final set = ref.read(appearanceProvider.notifier).set;
    final ink = Tinta.of(context);
    final text = Theme.of(context).textTheme;
    final light = Tinta.resolve(Brightness.light, a);
    final dark = Tinta.resolve(Brightness.dark, a);

    return Scaffold(
      appBar: AppBar(title: const Text('Aparência')),
      body: Folha(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 48),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                for (final (mode, label, left, right) in [
                  (ThemeMode.system, 'Automático', light, dark),
                  (ThemeMode.light, 'Claro', light, light),
                  (ThemeMode.dark, 'Escuro', dark, dark),
                ])
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: a.mode == mode,
                      label: label,
                      excludeSemantics: true,
                      onTap: () => set(a.copyWith(mode: mode)),
                      child: GestureDetector(
                        onTap: () => set(a.copyWith(mode: mode)),
                        child: Column(
                          children: [
                            _Preview(left, right, selected: a.mode == mode),
                            const SizedBox(height: 8),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              style: text.bodyMedium?.copyWith(
                                color: a.mode == mode ? ink.stamp : ink.text,
                                fontWeight: a.mode == mode
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Em automático, a app acompanha o modo do telemóvel.',
              style: text.bodySmall,
            ),
            const SizedBox(height: 20),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Fundo totalmente preto'),
              subtitle: const Text(
                'No modo escuro. Descansa a vista e poupa bateria em ecrãs OLED.',
              ),
              value: a.black,
              onChanged: a.mode == ThemeMode.light
                  ? null
                  : (v) => set(a.copyWith(black: v)),
            ),
            const SectionTitle('Cor'),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final c in Accent.values)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: a.accent == c,
                      label: c.label,
                      excludeSemantics: true,
                      onTap: () => set(a.copyWith(accent: c)),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => set(a.copyWith(accent: c)),
                        child: SizedBox(
                          child: Column(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    width: 2.5,
                                    color: a.accent == c
                                        ? ink.stamp
                                        : Colors.transparent,
                                  ),
                                ),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: ink.isDark ? c.dark : c.light,
                                  ),
                                  child: a.accent == c
                                      ? Icon(
                                          Ph.check,
                                          size: 20,
                                          color: ink.isDark
                                              ? ink.paper
                                              : Colors.white,
                                        )
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                c.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Miniatura do ecrã inicial com as cores que vão ser aplicadas.
class _Preview extends StatelessWidget {
  const _Preview(this.left, this.right, {required this.selected});
  final Tinta left, right;
  final bool selected;

  Widget _screen(Tinta t) {
    Widget bar(double f, double h, Color c) => FractionallySizedBox(
      widthFactor: f,
      alignment: Alignment.centerLeft,
      child: Container(
        height: h,
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(h / 2),
        ),
      ),
    );
    return ColoredBox(
      color: t.paper,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 4),
            bar(.8, 9, t.text),
            const SizedBox(height: 6),
            bar(.55, 9, t.text),
            const SizedBox(height: 12),
            bar(1, 4, t.stamp),
            const SizedBox(height: 14),
            for (var i = 0; i < 2; i++) ...[
              Container(
                height: 18,
                decoration: BoxDecoration(
                  color: t.sheet,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              const SizedBox(height: 6),
            ],
            const Spacer(),
            Container(
              height: 18,
              decoration: BoxDecoration(
                color: t.stamp,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ink = Tinta.of(context);
    return Container(
      height: 164,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? ink.stamp : ink.line,
          width: selected ? 2.5 : 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: identical(left, right)
          ? _screen(left)
          : Stack(
              fit: StackFit.expand,
              children: [
                _screen(left),
                ClipPath(clipper: const _Diagonal(), child: _screen(right)),
              ],
            ),
    );
  }
}

class _Diagonal extends CustomClipper<Path> {
  const _Diagonal();
  @override
  Path getClip(Size s) => Path()
    ..moveTo(s.width, 0)
    ..lineTo(s.width, s.height)
    ..lineTo(0, s.height)
    ..close();
  @override
  bool shouldReclip(_) => false;
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ink = Tinta.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Sobre a app')),
      body: Folha(
        width: 440,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
          children: [
            const Center(child: AppLogo(size: 104)),
            const SizedBox(height: 20),
            Text(
              appName,
              textAlign: TextAlign.center,
              style: text.headlineMedium,
            ),
            Text(
              'Versão $appVersion',
              textAlign: TextAlign.center,
              style: text.bodySmall,
            ),
            const SizedBox(height: 32),
            Text(
              'Criado por',
              textAlign: TextAlign.center,
              style: text.bodySmall,
            ),
            Text(
              appAuthor,
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(color: ink.stamp),
            ),
            const SizedBox(height: 32),
            Text(
              'O Comprova ajuda-te a guardar provas e a preparar o IRPS. Não substitui a lei, a AGT nem um contabilista.',
              textAlign: TextAlign.center,
              style: text.bodyMedium,
            ),
            const SizedBox(height: 12),
            Text(
              'Os teus dados ficam cifrados neste telemóvel. A app não usa a internet.',
              textAlign: TextAlign.center,
              style: text.bodyMedium,
            ),
            const SizedBox(height: 24),
            TextButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: appName,
                applicationVersion: appVersion,
                applicationLegalese: appCopyright,
                applicationIcon: const Padding(
                  padding: EdgeInsets.all(12),
                  child: AppLogo(),
                ),
              ),
              child: const Text('Licenças de terceiros'),
            ),
            const SizedBox(height: 16),
            Text(
              appCopyright,
              textAlign: TextAlign.center,
              style: text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
