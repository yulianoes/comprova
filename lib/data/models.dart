import 'dart:typed_data';

enum Direction { entrada, saida }

/// Categorias de rendimento do Código do IRPS.
enum IrpsCategory {
  a('A', 'Trabalho por conta de outrem'),
  b('B', 'Actividade profissional ou empresarial'),
  c('C', 'Capitais'),
  d('D', 'Rendas de imóveis'),
  e('E', 'Incrementos patrimoniais');

  const IrpsCategory(this.letter, this.label);
  final String letter;
  final String label;
}

enum DocKind {
  comprovativo('Comprovativo bancário'),
  reciboVencimento('Recibo de vencimento'),
  facturaElectronica('Factura electrónica'),
  contrato('Contrato'),
  declaracao('Declaração assinada'),
  extracto('Extracto bancário'),
  outro('Outro documento');

  const DocKind(this.label);
  final String label;
}

/// Um requisito fica cumprido com qualquer um dos documentos indicados.
class Proof {
  const Proof(this.label, this.anyOf);
  final String label;
  final List<DocKind> anyOf;
}

const _pago = Proof('Comprovativo bancário', [
  DocKind.comprovativo,
  DocKind.extracto,
]);
const _factura = Proof('Factura electrónica', [DocKind.facturaElectronica]);

/// A natureza de um movimento decide a categoria e as provas recomendadas.
enum Nature {
  salario(
    'Salário',
    Direction.entrada,
    category: IrpsCategory.a,
    proofs: [
      _pago,
      Proof('Recibo de vencimento', [DocKind.reciboVencimento]),
    ],
  ),
  servicos(
    'Serviços prestados',
    Direction.entrada,
    category: IrpsCategory.b,
    proofs: [_pago, _factura],
  ),
  juros(
    'Juros ou dividendos',
    Direction.entrada,
    category: IrpsCategory.c,
    proofs: [_pago],
  ),
  rendaRecebida(
    'Renda recebida',
    Direction.entrada,
    category: IrpsCategory.d,
    proofs: [
      _pago,
      Proof('Contrato de arrendamento', [DocKind.contrato]),
    ],
  ),
  venda(
    'Venda de um bem',
    Direction.entrada,
    category: IrpsCategory.e,
    proofs: [
      _pago,
      Proof('Contrato ou declaração de venda', [
        DocKind.contrato,
        DocKind.declaracao,
      ]),
    ],
  ),
  apoioFamiliar(
    'Apoio de familiar',
    Direction.entrada,
    proofs: [
      _pago,
      Proof('Declaração de quem enviou', [DocKind.declaracao]),
    ],
  ),
  emprestimoRecebido(
    'Empréstimo recebido',
    Direction.entrada,
    proofs: [
      _pago,
      Proof('Contrato ou declaração de dívida', [
        DocKind.contrato,
        DocKind.declaracao,
      ]),
    ],
  ),
  contaPropria('Entre contas minhas', Direction.entrada, proofs: [_pago]),
  reembolso('Reembolso', Direction.entrada, proofs: [_pago]),
  porExplicar('Ainda não sei', Direction.entrada, proofs: [_pago]),

  educacao('Educação', Direction.saida, deductible: true, proofs: [_factura]),
  saude('Saúde', Direction.saida, deductible: true, proofs: [_factura]),
  habitacao(
    'Renda de casa',
    Direction.saida,
    deductible: true,
    proofs: [_factura],
  ),
  emprestimoConcedido(
    'Empréstimo que fiz',
    Direction.saida,
    proofs: [
      _pago,
      Proof('Contrato ou declaração de dívida', [
        DocKind.contrato,
        DocKind.declaracao,
      ]),
    ],
  ),
  contaPropriaSaida('Para outra conta minha', Direction.saida, proofs: [_pago]),
  outraDespesa('Outra despesa', Direction.saida, proofs: [_pago]);

  const Nature(
    this.label,
    this.direction, {
    this.category,
    this.deductible = false,
    required this.proofs,
  });

  final String label;
  final Direction direction;
  final IrpsCategory? category;
  final bool deductible;
  final List<Proof> proofs;

  bool get hasTax => category != null;
}

class Attachment {
  const Attachment({
    required this.id,
    required this.kind,
    required this.name,
    required this.mime,
    required this.size,
    required this.sha256,
  });

  final String id;
  final DocKind kind;
  final String name;
  final String mime;
  final int size;
  final String sha256;

  bool get isPdf => mime == 'application/pdf';

  Map<String, Object?> toMap() => {
    'id': id,
    'kind': kind.name,
    'name': name,
    'mime': mime,
    'size': size,
    'sha256': sha256,
  };

  factory Attachment.fromMap(Map<String, Object?> m) => Attachment(
    id: m['id'] as String,
    kind: DocKind.values.byName(m['kind'] as String),
    name: m['name'] as String,
    mime: m['mime'] as String,
    size: m['size'] as int,
    sha256: m['sha256'] as String,
  );
}

/// Ficheiro escolhido mas ainda não guardado. Vive só em memória.
class DraftAttachment {
  const DraftAttachment({
    required this.kind,
    required this.name,
    required this.mime,
    required this.bytes,
  });

  final DocKind kind;
  final String name;
  final String mime;
  final Uint8List bytes;

  bool get isPdf => mime == 'application/pdf';

  DraftAttachment withKind(DocKind kind) =>
      DraftAttachment(kind: kind, name: name, mime: mime, bytes: bytes);
}

class Entry {
  const Entry({
    required this.id,
    required this.nature,
    required this.amount,
    required this.date,
    required this.reason,
    this.counterparty = '',
    this.nif = '',
    this.bank = '',
    this.reference = '',
    this.gross,
    this.withheld,
    this.attachments = const [],
  });

  final String id;
  final Nature nature;

  /// Valores em cêntimos de kwanza, sempre inteiros.
  final int amount;
  final DateTime date;
  final String reason;

  /// Quem pagou (entrada) ou quem recebeu (saída).
  final String counterparty;
  final String nif;
  final String bank;
  final String reference;
  final int? gross;
  final int? withheld;
  final List<Attachment> attachments;

  bool get isIncome => nature.direction == Direction.entrada;

  Map<String, Object?> toMap() => {
    'id': id,
    'nature': nature.name,
    'amount': amount,
    'date': dateKey(date),
    'reason': reason,
    'counterparty': counterparty,
    'nif': nif,
    'bank': bank,
    'reference': reference,
    'gross': gross,
    'withheld': withheld,
  };

  factory Entry.fromMap(
    Map<String, Object?> m, [
    List<Attachment> attachments = const [],
  ]) => Entry(
    id: m['id'] as String,
    nature: Nature.values.byName(m['nature'] as String),
    amount: m['amount'] as int,
    date: DateTime.parse(m['date'] as String),
    reason: m['reason'] as String,
    counterparty: m['counterparty'] as String,
    nif: m['nif'] as String,
    bank: m['bank'] as String,
    reference: m['reference'] as String,
    gross: m['gross'] as int?,
    withheld: m['withheld'] as int?,
    attachments: attachments,
  );
}

/// AAAA-MM-DD, sem horas nem fuso: uma data de movimento é só um dia.
String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
