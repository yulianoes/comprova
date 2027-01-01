import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icons.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../domain/irps.dart';
import '../session.dart';
import 'common.dart';
import 'natures.dart';

class EntryDetail extends ConsumerWidget {
  const EntryDetail({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(entriesProvider).where((e) => e.id == id).firstOrNull;
    if (e == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Este registo já não existe.')),
      );
    }
    final text = Theme.of(context).textTheme;
    final ink = Tinta.of(context);
    final missing = missingProof(e);

    Widget field(String label, String value) => value.isEmpty
        ? const SizedBox()
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 120, child: Text(label, style: text.bodySmall)),
                Expanded(child: SelectableText(value, style: text.bodyMedium)),
              ],
            ),
          );

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Apagar registo',
            icon: const Icon(Ph.trash),
            onPressed: () async {
              final sure = await confirm(
                context,
                title: 'Apagar este registo?',
                body:
                    'O registo e os ${e.attachments.length} documentos são apagados deste telemóvel, sem volta.',
                action: 'Apagar registo',
              );
              if (!sure || !context.mounted) return;
              context.pop();
              ref.read(entriesProvider.notifier).delete(e);
            },
          ),
          TextButton(
            onPressed: () => context.push('/registo/$id/editar'),
            child: const Text('Editar'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Folha(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
          children: [
            ReceiptSheet(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.isIncome ? 'Recebeste' : 'Pagaste',
                    style: text.bodyMedium?.copyWith(color: ink.muted),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      Fmt.kz(e.amount),
                      style: text.displaySmall?.copyWith(fontFeatures: tabular),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(e.reason, style: text.titleMedium),
                  Text(Fmt.date(e.date), style: text.bodySmall),
                  const SizedBox(height: 20),
                  if (missing.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Stamp('Explicado'),
                    )
                  else
                    Text(
                      'Falta: ${missing.join(', ').toLowerCase()}',
                      style: text.titleMedium?.copyWith(color: ink.missing),
                    ),
                ],
              ),
            ),
            SectionTitle(
              'Documentos',
              trailing: TextButton(
                onPressed: () => context.push('/registo/$id/editar'),
                child: const Text('Juntar'),
              ),
            ),
            if (e.attachments.isEmpty)
              Text('Ainda não há documentos.', style: text.bodyMedium)
            else
              for (final a in e.attachments) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(a.kind.icon, size: 26, color: ink.text),
                  title: Text(a.kind.label),
                  subtitle: Text('${a.name} (${Fmt.size(a.size)})'),
                  trailing: const Icon(Ph.next),
                  onTap: () => context.push('/registo/$id/anexo/${a.id}'),
                ),
                const Divider(),
              ],
            const SectionTitle('Detalhes'),
            field('Natureza', e.nature.label),
            if (e.nature.category case final c?)
              field('Categoria IRPS', '${c.letter}: ${c.label}'),
            field(e.isIncome ? 'Quem pagou' : 'Quem recebeu', e.counterparty),
            field('NIF', e.nif),
            field('Banco', e.bank),
            field('Referência', e.reference),
            if (e.gross case final g?) field('Valor bruto', Fmt.kz(g)),
            if (e.withheld case final w?) field('Imposto retido', Fmt.kz(w)),
          ],
        ),
      ),
    );
  }
}
