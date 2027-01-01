import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/dossier.dart';
import '../data/models.dart';
import '../domain/irps.dart';
import '../session.dart';
import 'common.dart';
import 'home.dart';

class IrpsScreen extends ConsumerStatefulWidget {
  const IrpsScreen({super.key, this.today});
  final DateTime? today;
  @override
  ConsumerState<IrpsScreen> createState() => _IrpsScreenState();
}

class _IrpsScreenState extends ConsumerState<IrpsScreen> {
  late final _today = DateUtils.dateOnly(widget.today ?? DateTime.now());
  late int _year = _today.year < irpsFirstYear ? irpsFirstYear : _today.year;

  String _param(String key) =>
      ref.watch(taxParamsProvider).firstWhere((p) => p.key == key).value;

  Future<void> _export(Rect origin) async {
    final sure = await confirm(
      context,
      title: 'Exportar o dossiê de $_year?',
      body: 'O ficheiro leva os teus documentos sem cifra, para o contabilista os poder abrir. Envia-o só a quem confias.',
      action: 'Exportar dossiê',
    );
    if (!sure || !mounted) return;
    final repo = ref.read(sessionProvider).repo!;
    final bytes = await busy(
      context,
      'A preparar o dossiê…',
      () => Dossier.build(repo, _year),
    );
    if (bytes == null) return;
    await shareFile(ref, origin, bytes, 'dossie-$_year.zip', 'application/zip');
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(entriesProvider);
    final s = YearSummary.from(_year, entries);
    final text = Theme.of(context).textTheme;
    final ink = Tinta.of(context);
    final years = {
      irpsFirstYear,
      _year,
      _today.year,
      for (final e in entries) e.date.year,
    }.toList()..sort((a, b) => b.compareTo(a));

    final (title, body) = switch (s.hint) {
      _ when _year < irpsFirstYear => (
        'O IRPS não se aplica a $_year',
        'O Código entrou em vigor a 1 de Janeiro de 2027. Estes registos servem de histórico.',
      ),
      FilingHint.noIncome => (
        'Ainda sem rendimentos em $_year',
        'Regista o salário e outras entradas para saber se deves entregar declaração.',
      ),
      FilingHint.singleEmployer => (
        'Pareces dispensado da declaração',
        'Só tens salário de uma entidade. Se receberes de outra fonte, isto muda.',
      ),
      FilingHint.unknownEmployer => (
        'Falta dizer quem te paga',
        'Há salários sem entidade indicada. Completa-os para saber se deves entregar declaração.',
      ),
      FilingHint.likelyRequired => (
        'Conta com entregar declaração',
        'Tens mais do que um empregador ou rendimentos além do salário. Algumas isenções dependem do valor anual.',
      ),
    };

    Widget line(
      String label,
      String value, {
      String? sub,
      Color? color,
      VoidCallback? onTap,
    }) => Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: text.bodyLarge),
                      if (sub != null)
                        Text(
                          sub,
                          style: text.bodySmall?.copyWith(color: color),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  value,
                  textAlign: TextAlign.right,
                  style: text.titleMedium?.copyWith(fontFeatures: tabular),
                ),
              ],
            ),
          ),
        ),
        const Divider(),
      ],
    );

    String daysTo(DateTime d) {
      final n = DateTime.utc(
        d.year,
        d.month,
        d.day, //
      ).difference(DateTime.utc(_today.year, _today.month, _today.day)).inDays;
      return n > 1
          ? 'Faltam $n dias'
          : n == 1
          ? 'É amanhã'
          : n == 0
          ? 'É hoje'
          : 'Já passou';
    }

    final limit = Fmt.parse(_param('deductions'));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Folha(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 8,
                  children: [
                    for (final y in years)
                      ChoiceChip(
                        label: Text('$y'),
                        selected: y == _year,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _year = y),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(title, style: text.displaySmall),
              const SizedBox(height: 10),
              Text(body, style: text.bodyLarge),
              const SizedBox(height: 6),
              Text(
                'Indicação feita a partir dos teus registos. Confirma com a AGT ou com um contabilista.',
                style: text.bodySmall,
              ),
              if (_year >= irpsFirstYear) ...[
                const SectionTitle('Prazos'),
                const Divider(),
                line(
                  'Entregar a declaração',
                  Fmt.date(filingDeadline(_year, _param('filing'))),
                  sub: daysTo(filingDeadline(_year, _param('filing'))),
                ),
                line(
                  'Pagar o imposto',
                  Fmt.date(paymentDeadline(_year)),
                  sub: daysTo(paymentDeadline(_year)),
                ),
              ],
              const SectionTitle('Rendimentos'),
              const Divider(),
              if (s.categories.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Nenhum rendimento registado em $_year.',
                    style: text.bodyMedium,
                  ),
                ),
              for (final c in IrpsCategory.values)
                if (s.categories[c] case final t?)
                  line(
                    '${c.letter}: ${c.label}',
                    Fmt.number(t.gross),
                    sub: t.withheld > 0
                        ? 'Bruto. Já retido: ${Fmt.kz(t.withheld)}'
                        : 'Bruto. Sem retenção registada',
                  ),
              const SectionTitle('Despesas que podem contar'),
              const Divider(),
              for (final n in Nature.values.where((n) => n.deductible))
                line(
                  n.label,
                  Fmt.number(s.deductibleOk[n] ?? 0),
                  sub: (s.deductibleMissing[n] ?? 0) > 0
                      ? 'Mais ${Fmt.kz(s.deductibleMissing[n]!)} sem factura electrónica'
                      : null,
                  color: ink.missing,
                ),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  limit == null
                      ? 'Só contam despesas com factura electrónica. O limite anual está por confirmar nos parâmetros fiscais.'
                      : 'Com factura: ${Fmt.kz(s.deductibleTotal)}. Limite anual que indicaste: ${Fmt.kz(limit)}.',
                  style: text.bodySmall,
                ),
              ),
              if (s.pending.isNotEmpty) ...[
                SectionTitle('Por explicar (${s.pending.length})'),
                if (s.unexplained > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      '${Fmt.kz(s.unexplained)} de entradas sem prova completa.',
                      style: text.bodyLarge?.copyWith(color: ink.missing),
                    ),
                  ),
                const Divider(),
                for (final e in s.pending) EntryRow(entry: e),
              ],
              const SizedBox(height: 32),
              Builder(
                builder: (c) => FilledButton(
                  onPressed: entries.any((e) => e.date.year == _year)
                      ? () => _export(shareOrigin(c))
                      : null,
                  child: Text('Exportar dossiê de $_year'),
                ),
              ),
              TextButton(
                onPressed: () => context.push('/parametros'),
                child: const Text('Ver parâmetros fiscais'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
