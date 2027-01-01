import '../core/format.dart';
import '../data/models.dart';
import 'irps.dart';

enum AlertKind {
  prazos('Prazos do IRPS', 'Antes de entregar a declaração e de pagar'),
  provas(
    'Provas em falta',
    'Uma vez por mês, se houver movimentos por explicar',
  ),
  mensal('Registo do mês', 'No dia 1, para registares o mês que passou'),
  copia('Cópia de segurança', 'Quando passar um mês sem nova cópia');

  const AlertKind(this.label, this.description);
  final String label;
  final String description;
}

/// Notificação a agendar. O texto aparece no ecrã bloqueado, por isso nunca
/// inclui valores, nomes nem quantidades.
class PlannedAlert {
  const PlannedAlert(this.kind, this.when, this.title, this.body);
  final AlertKind kind;
  final DateTime when;
  final String title;
  final String body;
}

/// Alerta mostrado dentro da app, onde já se pode dizer tudo.
class ActiveAlert {
  const ActiveAlert(this.kind, this.title, this.body);
  final AlertKind kind;
  final String title;
  final String body;
}

const _backupEvery = Duration(days: 30);

bool _mustFile(YearSummary s) =>
    s.hint == FilingHint.likelyRequired || s.hint == FilingHint.unknownEmployer;

Iterable<YearSummary> _openYears(List<Entry> entries, DateTime now) sync* {
  for (final y in [now.year - 1, now.year]) {
    if (y < irpsFirstYear) continue;
    final s = YearSummary.from(y, entries);
    if (_mustFile(s)) yield s;
  }
}

int _daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day, //
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

List<PlannedAlert> planAlerts({
  required List<Entry> entries,
  required Set<AlertKind> kinds,
  required DateTime now,
  required DateTime backupSince,
  String? filing,
}) {
  final out = <PlannedAlert>[];
  void add(AlertKind k, DateTime when, String title, String body) {
    if (kinds.contains(k) && when.isAfter(now)) {
      out.add(PlannedAlert(k, when, title, body));
    }
  }

  String left(int days) => days == 1 ? 'É amanhã' : 'Faltam $days dias';

  for (final s in _openYears(entries, now)) {
    final file = filingDeadline(s.year, filing);
    for (final n in [30, 7, 1]) {
      add(
        AlertKind.prazos,
        DateTime(file.year, file.month, file.day - n, 9),
        'Declaração de IRPS',
        '${left(n)} para entregares a declaração de ${s.year}.',
      );
    }
    final pay = paymentDeadline(s.year);
    for (final n in [7, 1]) {
      add(
        AlertKind.prazos,
        DateTime(pay.year, pay.month, pay.day - n, 9),
        'Pagamento do IRPS',
        '${left(n)} para o fim do prazo de pagamento.',
      );
    }
  }

  // Seis meses à frente: a lista é refeita sempre que a app é aberta.
  final pending = entries.any((e) => !isExplained(e));
  for (var i = 0; i < 6; i++) {
    if (pending) {
      add(
        AlertKind.provas,
        DateTime(now.year, now.month + i, 25, 18),
        'Provas em falta',
        'Há movimentos que ainda precisam de comprovativo.',
      );
    }
    final first = DateTime(now.year, now.month + i, 1, 9);
    final last = DateTime(first.year, first.month - 1);
    add(
      AlertKind.mensal,
      first,
      'Mês novo, contas em dia',
      'Regista os movimentos de ${Fmt.months[last.month - 1]}.',
    );
  }

  if (entries.isNotEmpty) {
    final due = backupSince.add(_backupEvery);
    // Em atraso, lembra no domingo seguinte: no máximo uma vez por semana.
    final sunday = now.day + (7 - now.weekday % 7);
    add(
      AlertKind.copia,
      due.isAfter(now)
          ? DateTime(due.year, due.month, due.day, 18)
          : DateTime(now.year, now.month, sunday, 18),
      'Cópia de segurança',
      'Já passou um mês. Cria uma cópia nova para não perderes nada.',
    );
  }
  out.sort((a, b) => a.when.compareTo(b.when));
  return out;
}

List<ActiveAlert> activeAlerts({
  required List<Entry> entries,
  required DateTime now,
  required DateTime backupSince,
  String? filing,
}) {
  final pending = entries.where((e) => !isExplained(e)).length;
  return [
    for (final s in _openYears(entries, now))
      for (final (what, date) in [
        ('Entregar a declaração de ${s.year}', filingDeadline(s.year, filing)),
        ('Pagar o IRPS de ${s.year}', paymentDeadline(s.year)),
      ])
        if (_daysBetween(now, date) case final n when n >= 0 && n <= 60)
          ActiveAlert(
            AlertKind.prazos,
            what,
            n == 0
                ? 'O prazo acaba hoje.'
                : n == 1
                ? 'O prazo acaba amanhã.'
                : 'Faltam $n dias, até ${Fmt.date(date)}.',
          ),
    if (pending > 0)
      ActiveAlert(
        AlertKind.provas,
        pending == 1
            ? '1 movimento por explicar'
            : '$pending movimentos por explicar',
        'Junta os documentos enquanto é fácil encontrá-los.',
      ),
    if (entries.isNotEmpty && now.difference(backupSince) >= _backupEvery)
      const ActiveAlert(
        AlertKind.copia,
        'Cópia de segurança em atraso',
        'Se perderes o telemóvel, perdes os registos.',
      ),
  ];
}
