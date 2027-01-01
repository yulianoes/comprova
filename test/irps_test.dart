import 'package:comprovativos/core/format.dart';
import 'package:comprovativos/data/models.dart';
import 'package:comprovativos/domain/irps.dart';
import 'package:flutter_test/flutter_test.dart';

var _n = 0;
Entry make(
  Nature nature, {
  int amount = 1000,
  String who = 'A',
  int year = 2027,
  List<DocKind> docs = const [],
  int? gross,
  int? withheld,
}) => Entry(
  id: '${_n++}',
  nature: nature,
  amount: amount,
  date: DateTime(year, 5, 2),
  reason: 'x',
  counterparty: who,
  gross: gross,
  withheld: withheld,
  attachments: [
    for (final d in docs)
      Attachment(
        id: '${_n++}',
        kind: d,
        name: '',
        mime: '',
        size: 0,
        sha256: '',
      ),
  ],
);

void main() {
  FilingHint hint(List<Entry> e) => YearSummary.from(2027, e).hint;

  test('indicação sobre a declaração', () {
    final s = make(Nature.salario, who: 'Empresa Exemplo');
    expect(hint([]), FilingHint.noIncome);
    expect(hint([make(Nature.apoioFamiliar)]), FilingHint.noIncome);
    expect(
      hint([s, make(Nature.salario, who: ' empresa exemplo ')]),
      FilingHint.singleEmployer,
    );
    expect(
      hint([s, make(Nature.salario, who: '')]),
      FilingHint.unknownEmployer,
    );
    expect(
      hint([s, make(Nature.salario, who: 'Outra')]),
      FilingHint.likelyRequired,
    );
    expect(hint([s, make(Nature.servicos)]), FilingHint.likelyRequired);
    expect(
      hint([s, make(Nature.servicos, year: 2026)]),
      FilingHint.singleEmployer,
    );
  });

  test('provas em falta', () {
    expect(missingProof(make(Nature.salario, docs: [DocKind.comprovativo])), [
      'Recibo de vencimento',
    ]);
    expect(
      isExplained(
        make(
          Nature.salario,
          docs: [DocKind.extracto, DocKind.reciboVencimento],
        ),
      ),
      isTrue,
    );
    expect(
      isExplained(make(Nature.porExplicar, docs: DocKind.values)),
      isFalse,
    );
    expect(missingProof(make(Nature.saude, docs: [DocKind.comprovativo])), [
      'Factura electrónica',
    ]);
  });

  test('totais do ano', () {
    final s = YearSummary.from(2027, [
      make(Nature.salario, amount: 900, gross: 1200, withheld: 200),
      make(Nature.servicos, amount: 935, withheld: 65),
      make(Nature.educacao, amount: 70, docs: [DocKind.facturaElectronica]),
      make(Nature.saude, amount: 30),
    ]);
    expect(s.categories[IrpsCategory.a]!.gross, 1200);
    expect(s.categories[IrpsCategory.b]!.gross, 1000);
    expect(s.unexplained, 1835);
    expect(s.deductibleTotal, 70);
    expect(s.deductibleMissing[Nature.saude], 30);
  });

  test('prazos', () {
    expect(filingDeadline(2027), DateTime(2028, 3, 15));
    expect(filingDeadline(2027, '30/04'), DateTime(2028, 4, 30));
    expect(paymentDeadline(2027), DateTime(2028, 3, 31)); // sexta-feira
    expect(paymentDeadline(2028), DateTime(2029, 3, 30)); // 31 é sábado
  });

  test('valores', () {
    expect(Fmt.kz(123456789), '1.234.567,89 Kz');
    expect(Fmt.kz(5), '0,05 Kz');
    for (final (text, cents) in [
      ('150000', 15000000), ('150.000', 15000000), ('1.500,5', 150050),
      ('150000.50', 15000050), ('12,30 Kz', 1230), ('0', null),
      ('1.5000', null), ('abc', null), ('-5', null), ('', null), //
    ]) {
      expect(Fmt.parse(text), cents, reason: text);
    }
  });
}
