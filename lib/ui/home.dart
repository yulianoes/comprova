import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icons.dart';
import '../alerts.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../domain/irps.dart';
import '../session.dart';
import 'alerts.dart';
import 'common.dart';
import 'illustrations.dart';
import 'natures.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _items = [
    (Ph.receipt, Ph.receiptFill, 'Registos'),
    (Ph.bank, Ph.bankFill, 'IRPS'),
    (Ph.settings, Ph.settingsFill, 'Definições'),
  ];

  @override
  Widget build(BuildContext context) {
    void go(int i) =>
        shell.goBranch(i, initialLocation: i == shell.currentIndex);
    if (MediaQuery.sizeOf(context).width >= 800) {
      return Scaffold(
        body: Row(
          children: [
            SafeArea(
              right: false,
              child: NavigationRail(
                selectedIndex: shell.currentIndex,
                onDestinationSelected: go,
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final (icon, selected, label) in _items)
                    NavigationRailDestination(
                      icon: Icon(icon),
                      selectedIcon: Icon(selected),
                      label: Text(label),
                    ),
                ],
              ),
            ),
            Expanded(child: shell),
          ],
        ),
      );
    }
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: go,
        destinations: [
          for (final (icon, selected, label) in _items)
            NavigationDestination(
              icon: Icon(icon),
              selectedIcon: Icon(selected),
              label: label,
            ),
        ],
      ),
    );
  }
}

enum _Filter {
  all('Todos'),
  pending('Por explicar'),
  income('Entradas'),
  spend('Saídas');

  const _Filter(this.label);
  final String label;

  bool test(Entry e) => switch (this) {
    all => true,
    pending => !isExplained(e),
    income => e.isIncome,
    spend => !e.isIncome,
  };
}

class EntriesScreen extends ConsumerStatefulWidget {
  const EntriesScreen({super.key});
  @override
  ConsumerState<EntriesScreen> createState() => _EntriesScreenState();
}

class _EntriesScreenState extends ConsumerState<EntriesScreen> {
  final _search = TextEditingController();
  _Filter _filter = _Filter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static String _fold(String s) {
    const from = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const to = 'aaaaaeeeeiiiiooooouuuuc';
    final out = s.toLowerCase().split('');
    for (var i = 0; i < out.length; i++) {
      final at = from.indexOf(out[i]);
      if (at >= 0) out[i] = to[at];
    }
    return out.join();
  }

  bool _matches(Entry e) {
    final q = _fold(_search.text.trim());
    if (q.isEmpty) return true;
    return _fold(
      [
        e.reason, e.counterparty, e.nif, e.bank, e.reference, e.nature.label,
        Fmt.number(e.amount), //
      ].join(' '),
    ).contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(entriesProvider);
    final text = Theme.of(context).textTheme;
    final ink = Tinta.of(context);
    final me = ref.watch(profileProvider);
    final shown = all.where(_filter.test).where(_matches).toList();

    final rows = <Widget>[];
    DateTime? month;
    for (final e in shown) {
      if (month == null ||
          month.year != e.date.year ||
          month.month != e.date.month) {
        month = e.date;
        rows.add(SectionTitle(Fmt.month(e.date)));
      }
      rows.add(EntryRow(entry: e));
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/novo'),
        icon: const Icon(Ph.plus),
        label: const Text('Novo registo'),
      ),
      body: SafeArea(
        bottom: false,
        child: Folha(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                sliver: SliverList.list(
                  children: [
                    if (all.isEmpty)
                      const _Empty()
                    else ...[
                      _Overview(entries: all, name: me.firstName),
                      if (ref.watch(alertsProvider).enabled == null)
                        const _AlertOffer(),
                      const SizedBox(height: 28),
                      TextField(
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Procurar',
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 16,
                          ),
                          prefixIcon: const Icon(Ph.search),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Limpar',
                                  icon: const Icon(Ph.close),
                                  onPressed: () => setState(_search.clear),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final f in _Filter.values)
                              _Tab(
                                label: f.label,
                                selected: _filter == f,
                                onTap: () => setState(() => _filter = f),
                              ),
                          ],
                        ),
                      ),
                      if (shown.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 40),
                          child: Text(
                            'Nenhum registo corresponde a esta procura.',
                            style: text.bodyLarge?.copyWith(color: ink.muted),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
                sliver: SliverList.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) => rows[i],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// O essencial em três linhas: quanto falta explicar, entradas e saídas do ano.
class _Overview extends StatelessWidget {
  const _Overview({required this.entries, required this.name});
  final List<Entry> entries;
  final String name;

  @override
  Widget build(BuildContext context) {
    final ink = Tinta.of(context);
    final text = Theme.of(context).textTheme;
    final pending = entries.where((e) => !isExplained(e)).length;
    final done = entries.length - pending;
    final year = entries.first.date.year;
    int sum(bool income) => entries
        .where((e) => e.date.year == year && e.isIncome == income)
        .fold(0, (a, e) => a + e.amount);

    Widget total(String label, int cents) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodySmall),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              Fmt.kz(cents),
              style: text.titleLarge?.copyWith(fontFeatures: tabular),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                name.isEmpty ? 'Os teus registos' : 'Olá, $name',
                style: text.bodyLarge?.copyWith(color: ink.muted),
              ),
            ),
            const AlertBell(),
          ],
        ),
        const SizedBox(height: 6),
        if (pending == 0)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Stamp('Tudo explicado', size: 24),
          )
        else
          Text(
            pending == 1
                ? 'Falta explicar\n1 movimento'
                : 'Falta explicar\n$pending movimentos',
            style: text.displaySmall,
          ),
        const SizedBox(height: 18),
        // O texto por baixo já diz o mesmo a quem usa leitor de ecrã.
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: done / entries.length,
              minHeight: 6,
              color: ink.stamp,
              backgroundColor: ink.line,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '$done de ${entries.length} com prova completa',
          style: text.bodySmall,
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            total('Entrou em $year', sum(true)),
            const SizedBox(width: 16),
            total('Saiu em $year', sum(false)),
          ],
        ),
      ],
    );
  }
}

/// Convite único. Desaparece com qualquer das respostas.
class _AlertOffer extends ConsumerWidget {
  const _AlertOffer();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ink = Tinta.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
      decoration: BoxDecoration(
        color: ink.wash,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'Queres ser avisado antes dos prazos?',
              style: text.titleMedium,
            ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              TextButton(
                onPressed: () => enableAlerts(context, ref),
                child: const Text('Activar alertas'),
              ),
              TextButton(
                onPressed: ref.read(alertsProvider.notifier).disable,
                child: Text(
                  'Agora não',
                  style: text.labelLarge?.copyWith(color: ink.muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = Tinta.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          margin: const EdgeInsets.only(right: 22),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? ink.stamp : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: selected ? ink.stamp : ink.muted),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 56),
      child: Column(
        children: [
          const StampedReceipt(),
          const SizedBox(height: 28),
          Text(
            'Guarda o primeiro comprovativo',
            textAlign: TextAlign.center,
            style: text.headlineMedium,
          ),
          const SizedBox(height: 10),
          Text(
            'Fotografa o talão e diz de onde veio o dinheiro. A app avisa-te do que falta.',
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(color: Tinta.of(context).muted),
          ),
        ],
      ),
    );
  }
}

class EntryRow extends StatelessWidget {
  const EntryRow({super.key, required this.entry});
  final Entry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final ink = Tinta.of(context);
    final text = Theme.of(context).textTheme;
    final missing = missingProof(e);
    final who = e.counterparty.isEmpty ? e.nature.label : e.counterparty;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.push('/registo/${e.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NatureIcon(e.nature, warn: missing.isNotEmpty),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.reason,
                    style: text.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'Dia ${e.date.day}, $who',
                    style: text.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (missing.isNotEmpty)
                    Text(
                      missing.length == 1
                          ? 'Falta ${missing.single.toLowerCase()}'
                          : '${missing.length} dados em falta',
                      semanticsLabel: 'Falta: ${missing.join(', ')}',
                      style: text.bodySmall?.copyWith(color: ink.missing),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${e.isIncome ? '+' : '−'}${Fmt.number(e.amount)}',
              semanticsLabel:
                  '${e.isIncome ? 'Entrada' : 'Saída'} de ${Fmt.kz(e.amount)}',
              style: text.titleMedium?.copyWith(fontFeatures: tabular),
            ),
          ],
        ),
      ),
    );
  }
}
