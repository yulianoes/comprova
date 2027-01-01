import '../data/models.dart';

/// O IRPS entrou em vigor a 1 de Janeiro de 2027.
const irpsFirstYear = 2027;

/// Provas que ainda faltam para o movimento ficar explicado.
List<String> missingProof(Entry e, [Iterable<DocKind>? kinds]) {
  final have = (kinds ?? e.attachments.map((a) => a.kind)).toSet();
  return [
    if (e.nature == Nature.porExplicar) 'Origem do dinheiro',
    if (e.isIncome &&
        e.nature != Nature.contaPropria &&
        e.counterparty.trim().isEmpty)
      'Quem pagou',
    for (final proof in e.nature.proofs)
      if (!proof.anyOf.any(have.contains)) proof.label,
  ];
}

bool isExplained(Entry e) => missingProof(e).isEmpty;

enum FilingHint {
  /// Ainda não há rendimentos registados no ano.
  noIncome,

  /// Só salário de uma entidade: o Código dispensa a declaração.
  singleEmployer,

  /// Há salários sem indicação de quem pagou; não dá para concluir.
  unknownEmployer,

  /// Há mais do que um empregador ou outra categoria de rendimento.
  likelyRequired,
}

class CategoryTotal {
  int received = 0;
  int gross = 0;
  int withheld = 0;
  int count = 0;
}

class YearSummary {
  YearSummary._(this.year);

  final int year;
  final Map<IrpsCategory, CategoryTotal> categories = {};
  final List<Entry> pending = [];

  /// Entradas ainda sem explicação completa, em cêntimos.
  int unexplained = 0;

  /// Despesas dedutíveis com e sem factura electrónica.
  final Map<Nature, int> deductibleOk = {};
  final Map<Nature, int> deductibleMissing = {};
  FilingHint hint = FilingHint.noIncome;

  int get deductibleTotal => deductibleOk.values.fold(0, (a, b) => a + b);

  factory YearSummary.from(int year, Iterable<Entry> all) {
    final s = YearSummary._(year);
    final employers = <String>{};
    var anonymousEmployer = false;

    for (final e in all.where((e) => e.date.year == year)) {
      final ok = isExplained(e);
      if (!ok) {
        s.pending.add(e);
        if (e.isIncome) s.unexplained += e.amount;
      }
      final category = e.nature.category;
      if (category != null) {
        final t = s.categories.putIfAbsent(category, CategoryTotal.new);
        t
          ..count += 1
          ..received += e.amount
          // Sem valor bruto indicado, assume-se o recebido mais o retido.
          ..gross += e.gross ?? e.amount + (e.withheld ?? 0)
          ..withheld += e.withheld ?? 0;
      }
      if (category == IrpsCategory.a) {
        final who = _identity(e);
        who == null ? anonymousEmployer = true : employers.add(who);
      }
      if (e.nature.deductible) {
        final map = ok ? s.deductibleOk : s.deductibleMissing;
        map[e.nature] = (map[e.nature] ?? 0) + e.amount;
      }
    }
    s.pending.sort((a, b) => b.date.compareTo(a.date));

    final onlySalary =
        s.categories.length == 1 && s.categories.containsKey(IrpsCategory.a);
    s.hint = switch (null) {
      _ when s.categories.isEmpty => FilingHint.noIncome,
      _ when !onlySalary || employers.length > 1 => FilingHint.likelyRequired,
      _ when anonymousEmployer => FilingHint.unknownEmployer,
      _ => FilingHint.singleEmployer,
    };
    return s;
  }

  static String? _identity(Entry e) {
    final name = e.counterparty.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    return name.isEmpty ? null : name;
  }
}

/// Entrega da declaração do ano [year]: 15 de Março do ano seguinte, salvo
/// alteração feita pelo utilizador nos parâmetros (formato "DD/MM").
DateTime filingDeadline(int year, [String? dayMonth]) {
  final m = RegExp(r'^(\d{1,2})/(\d{1,2})$').firstMatch(dayMonth ?? '');
  final day = int.tryParse(m?[1] ?? '') ?? 15;
  final month = int.tryParse(m?[2] ?? '') ?? 3;
  return DateTime(year + 1, month, day);
}

/// Último dia útil de Março do ano seguinte. Não conta feriados.
DateTime paymentDeadline(int year) {
  var d = DateTime(year + 1, 3, 31);
  while (d.weekday > DateTime.friday) {
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return d;
}

class TaxParam {
  const TaxParam(this.key, this.label, this.value, this.note, this.confirmed);
  final String key;
  final String label;
  final String value;
  final String note;
  final bool confirmed;

  TaxParam copyWith({String? value, bool? confirmed}) => TaxParam(
    key,
    label,
    value ?? this.value,
    note,
    confirmed ?? this.confirmed,
  );
}

/// Valores iniciais, recolhidos a 1 de Janeiro de 2027 em fontes secundárias.
/// Nascem por confirmar: o utilizador valida-os com a lei publicada.
const defaultTaxParams = [
  TaxParam(
    'filing',
    'Entrega da declaração (DD/MM)',
    '15/03',
    'Do ano seguinte ao dos rendimentos. Fonte: RVA Advogados e revista Mercado.',
    false,
  ),
  TaxParam(
    'exempt',
    'Isenção mensal do salário (Kz)',
    '150.000,00',
    'Fonte: Ministério das Finanças.',
    false,
  ),
  TaxParam(
    'unexplained',
    'Taxa sobre acréscimos não justificados (%)',
    '25',
    'Taxa máxima da categoria A. Fonte: RVA Advogados, sobre a versão de Janeiro de 2026; a revista Mercado indica 30 como taxa máxima.',
    false,
  ),
  TaxParam(
    'deductions',
    'Limite anual de deduções (Kz)',
    '',
    'As fontes não coincidem: umas indicam 1.200.000 por ano, outras 43.000 a 100.000 por tipo de despesa.',
    false,
  ),
];
