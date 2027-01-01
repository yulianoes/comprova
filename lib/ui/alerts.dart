import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icons.dart';
import '../alerts.dart';
import '../core/theme.dart';
import '../domain/alerts.dart';
import '../session.dart';
import 'common.dart';

extension on AlertKind {
  IconData get icon => switch (this) {
    AlertKind.prazos => Ph.calendarCheck,
    AlertKind.provas => Ph.clipboard,
    AlertKind.mensal => Ph.calendarPlus,
    AlertKind.copia => Ph.backup,
  };
}

/// Liga os alertas e explica o que fazer se o telemóvel os recusar.
Future<void> enableAlerts(BuildContext context, WidgetRef ref) async {
  final ok = await ref.read(alertsProvider.notifier).enable();
  if (!context.mounted) return;
  toast(
    context,
    ok ? 'Alertas activados.' : 'As notificações estão desligadas. Activa-as para o Comprova nas Definições do telemóvel.',
  );
}

class AlertBell extends ConsumerWidget {
  const AlertBell({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref
      ..watch(alertsProvider)
      ..watch(entriesProvider);
    final n = ref.read(alertsProvider.notifier).active().length;
    return IconButton(
      tooltip: n == 0 ? 'Alertas' : 'Alertas, $n por ver',
      onPressed: () => context.push('/alertas'),
      icon: Badge(
        isLabelVisible: n > 0,
        backgroundColor: Tinta.of(context).missing,
        smallSize: 9,
        child: const Icon(Ph.bell),
      ),
    );
  }
}

class AlertsScreen extends ConsumerStatefulWidget {
  const AlertsScreen({super.key});
  @override
  ConsumerState<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends ConsumerState<AlertsScreen> {
  bool _allowed = true;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final ok = await ref.read(alertSinkProvider).allowed();
    if (mounted) setState(() => _allowed = ok);
  }

  void _open(AlertKind k) => switch (k) {
    AlertKind.prazos => context.go('/irps'),
    AlertKind.copia => context.go('/definicoes'),
    _ => context.go('/registos'),
  };

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(alertsProvider);
    ref.watch(entriesProvider);
    final active = ref.read(alertsProvider.notifier).active();
    final ink = Tinta.of(context);
    final text = Theme.of(context).textTheme;
    final on = settings.enabled ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Alertas')),
      body: Folha(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
          children: [
            if (active.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Nada a tratar neste momento.',
                  style: text.bodyLarge?.copyWith(color: ink.muted),
                ),
              ),
            for (final a in active)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(a.kind.icon, size: 26, color: ink.missing),
                title: Text(a.title, style: text.titleMedium),
                subtitle: Text(a.body),
                trailing: const Icon(Ph.next),
                onTap: () => _open(a.kind),
              ),
            const SectionTitle('Notificações'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Avisar-me no telemóvel'),
              subtitle: const Text(
                'Os avisos não mostram valores nem nomes no ecrã bloqueado.',
              ),
              value: on,
              onChanged: (v) async {
                if (v) {
                  await enableAlerts(context, ref);
                  await _check();
                } else {
                  ref.read(alertsProvider.notifier).disable();
                }
              },
            ),
            if (on && !_allowed)
              Text(
                'O telemóvel está a bloquear os avisos. Activa as notificações do Comprova nas Definições.',
                style: text.bodySmall?.copyWith(color: ink.missing),
              ),
            const Divider(),
            for (final k in AlertKind.values)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Opacity(
                  opacity: on ? 1 : .45,
                  child: Icon(k.icon, size: 25, color: ink.text),
                ),
                title: Text(k.label),
                subtitle: Text(k.description),
                value: on && settings.kinds.contains(k),
                onChanged: on
                    ? (v) => ref.read(alertsProvider.notifier).toggle(k, v)
                    : null,
              ),
            if (on) ...[
              const SizedBox(height: 16),
              TextButton(
                onPressed: () async {
                  await ref.read(alertSinkProvider).test();
                  if (context.mounted) {
                    toast(context, 'O aviso chega daqui a 5 segundos.');
                  }
                },
                child: const Text('Enviar um aviso de teste'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
