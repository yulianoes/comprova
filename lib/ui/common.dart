import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/theme.dart';
import '../session.dart';

/// Limita a largura de leitura no iPad.
class Folha extends StatelessWidget {
  const Folha({
    super.key,
    required this.child,
    this.width = 680,
    this.fit = false,
  });
  final Widget child;
  final double width;

  /// Ocupa só a altura do conteúdo (barras inferiores).
  final bool fit;

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: fit ? 1 : null,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: child,
    ),
  );
}

/// O elemento de assinatura: o carimbo que um movimento ganha quando está
/// totalmente explicado.
class Stamp extends StatelessWidget {
  const Stamp(this.text, {super.key, this.size = 22});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Tinta.of(context).stamp;
    Widget ring(Widget child, double w, double pad) => Container(
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        border: Border.all(color: c, width: w),
        borderRadius: BorderRadius.circular(4),
      ),
      child: child,
    );
    return Transform.rotate(
      angle: -.09,
      child: Semantics(
        label: text,
        excludeSemantics: true,
        child: ring(
          ring(
            Padding(
              padding: EdgeInsets.symmetric(horizontal: size * .4),
              child: Text(
                text.toUpperCase(),
                style: TextStyle(
                  fontFamily: narrow,
                  fontWeight: FontWeight.w700,
                  fontSize: size,
                  height: 1.25,
                  letterSpacing: 1.5,
                  color: c,
                ),
              ),
            ),
            1,
            2,
          ),
          2.5,
          2,
        ),
      ),
    );
  }
}

/// Folha com a margem inferior picotada, como um talão.
class ReceiptSheet extends StatelessWidget {
  const ReceiptSheet({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: const _Perforated(),
    child: ColoredBox(
      color: Tinta.of(context).sheet,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        child: child,
      ),
    ),
  );
}

class _Perforated extends CustomClipper<Path> {
  const _Perforated();
  @override
  Path getClip(Size s) {
    final n = (s.width / 12).round();
    final w = s.width / n;
    final path = Path()
      ..lineTo(0, s.height - 6)
      ..lineTo(0, s.height - 6);
    for (var i = 0; i < n; i++) {
      path
        ..lineTo((i + .5) * w, s.height)
        ..lineTo((i + 1) * w, s.height - 6);
    }
    return path
      ..lineTo(s.width, 0)
      ..close();
  }

  @override
  bool shouldReclip(_) => false;
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 36, bottom: 6),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(text, style: Theme.of(context).textTheme.titleLarge),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Executa [body] com um indicador que impede toques repetidos.
Future<T?> busy<T>(
  BuildContext context,
  String label,
  Future<T> Function() body, {
  String Function(Object error)? onError,
}) async {
  final nav = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    ),
  );
  nav.push(route);
  try {
    return await body();
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          onError?.call(e) ?? 'Não foi possível concluir. Tenta outra vez.',
        ),
      ),
    );
    return null;
  } finally {
    if (route.isActive) nav.removeRoute(route);
  }
}

/// Posição do botão: obrigatória no iPad para abrir a folha de partilha.
Rect shareOrigin(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// Entrega um ficheiro à folha de partilha e apaga a cópia temporária.
Future<void> shareFile(
  WidgetRef ref,
  Rect origin,
  Uint8List bytes,
  String name,
  String mime,
) async {
  final session = ref.read(sessionProvider.notifier);
  final dir = Directory(
    p.join((await getTemporaryDirectory()).path, 'partilha'),
  )..createSync(recursive: true);
  final file = File(p.join(dir.path, name));
  try {
    await file.writeAsBytes(bytes, flush: true);
    await session.external(
      () => SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: mime)],
          sharePositionOrigin: origin,
        ),
      ),
    );
  } finally {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}
