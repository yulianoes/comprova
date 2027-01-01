import 'package:comprovativos/core/masks.dart';
import 'package:comprovativos/data/models.dart';
import 'package:comprovativos/data/profile.dart';
import 'package:comprovativos/domain/alerts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Escreve tecla a tecla; '<' apaga.
String typing(List<TextInputFormatter> mask, String keys) {
  var v = TextEditingValue.empty;
  for (final k in keys.split('')) {
    final t = k == '<' ? v.text.substring(0, v.text.length - 1) : v.text + k;
    var next = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
    for (final f in mask) {
      next = f.formatEditUpdate(v, next);
    }
    v = next;
  }
  return v.text;
}

Entry entry(Nature n, DateTime d, {String who = 'Segredo Lda'}) => Entry(
  id: '$n$d',
  nature: n,
  amount: 99900,
  date: d,
  reason: 'Motivo privado',
  counterparty: who,
);

void main() {
  test('máscara de valores', () {
    String m(String k) => typing(Masks.money, k);
    expect(m('5'), '0,05');
    expect(m('150'), '1,50');
    expect(m('41250000'), '412.500,00');
    expect(m('4a1b2,5.0000'), '412.500,00');
    expect(m('41250000<<'), '4.125,00');
    expect(m('5<'), '');
    expect(m('000'), '');
    String paste(String s) => const MoneyMask()
        .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: s))
        .text;
    expect(paste('412500'), '412.500,00');
    expect(paste('412.500,75 Kz'), '412.500,75');
  });

  test('máscaras de NIF, nome, data e código', () {
    expect(typing(Masks.nif, '00123x4567la0123'), '001234567LA012');
    expect(typing(Masks.nif, '5417000123999'), '5417000123');
    expect(typing(Masks.nif, '001234567LA012<<<<<'), '001234567');
    expect(Profile.nifError('001234567LA012'), isNull);
    expect(Profile.nifError('5417000123'), isNull);
    expect(Profile.nifError('12345'), isNotNull);
    expect(typing(Masks.personName, 'José 3D’Ávila-Sá9'), 'José D’Ávila-Sá');
    expect(typing(Masks.dayMonth, '15a03'), '15/03');
    expect(typing(Masks.dayMonth, '1503<<<'), '1');
    expect(typing(Masks.recovery, 'abcd1234'), 'ABCD-1234');
    expect(Masks.dayMonthError('31/02'), isNotNull);
    expect(Masks.dayMonthError('15/03'), isNull);
  });

  group('alertas', () {
    final now = DateTime(2028, 2, 1, 12);
    final needs = [
      entry(Nature.salario, DateTime(2027, 5, 2)),
      entry(Nature.servicos, DateTime(2027, 6, 2)),
    ];
    List<PlannedAlert> plan(
      List<Entry> e, {
      Set<AlertKind>? kinds,
      DateTime? backup,
    }) => planAlerts(
      entries: e,
      kinds: kinds ?? AlertKind.values.toSet(),
      now: now,
      backupSince: backup ?? now,
    );

    test('prazos só para quem deve entregar', () {
      final p = plan(needs, kinds: {AlertKind.prazos});
      expect(p.map((a) => a.when), [
        DateTime(2028, 2, 14, 9),
        DateTime(2028, 3, 8, 9),
        DateTime(2028, 3, 14, 9),
        DateTime(2028, 3, 24, 9),
        DateTime(2028, 3, 30, 9),
      ]);
      expect(plan([needs.first], kinds: {AlertKind.prazos}), isEmpty);
    });

    test('nada no passado, nem dados privados no ecrã bloqueado', () {
      for (final a in plan(needs, backup: DateTime(2027))) {
        expect(a.when.isAfter(now), isTrue);
        for (final secret in ['Segredo', 'Motivo', '999']) {
          expect('${a.title} ${a.body}', isNot(contains(secret)));
        }
      }
      expect(plan(needs).length, lessThan(64)); // limite do iOS
    });

    test('cópia em atraso lembra no domingo seguinte', () {
      final a = plan(needs, kinds: {AlertKind.copia}, backup: DateTime(2027));
      expect(a.single.when, DateTime(2028, 2, 6, 18));
      expect(a.single.when.weekday, DateTime.sunday);
      final ok = plan(needs, kinds: {AlertKind.copia});
      expect(ok.single.when, DateTime(2028, 3, 2, 18));
    });

    test('alertas dentro da app', () {
      final a = activeAlerts(
        entries: needs,
        now: now,
        backupSince: DateTime(2027),
      );
      expect(a.map((x) => x.kind), [
        AlertKind.prazos,
        AlertKind.prazos,
        AlertKind.provas,
        AlertKind.copia,
      ]);
      expect(activeAlerts(entries: [], now: now, backupSince: now), isEmpty);
    });
  });
}
