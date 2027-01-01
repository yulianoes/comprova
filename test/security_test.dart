import 'dart:io';
import 'dart:typed_data';

import 'package:comprovativos/data/backup.dart';
import 'package:comprovativos/data/database.dart';
import 'package:comprovativos/data/models.dart';
import 'package:comprovativos/data/profile.dart';
import 'package:comprovativos/data/repository.dart';
import 'package:comprovativos/domain/irps.dart';
import 'package:comprovativos/security/crypto.dart';
import 'package:comprovativos/security/secret_store.dart';
import 'package:comprovativos/security/vault.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const pin = '482059';

void main() {
  late Directory dir;
  late FakeStore store;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('comprova');
    store = FakeStore();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  group('cofre', () {
    test('abre com PIN e rosto certos', () async {
      final v = Vault(dir, store);
      final made = await v.create(pin, face: true);
      expect(await v.unlock(pin), made.key);
      final raw = File('${dir.path}/cofre.json').readAsStringSync();
      expect(raw.contains(pin), isFalse);
      expect(raw.contains(made.recovery), isFalse);
    });

    test('PIN certo não chega sem o segredo facial', () async {
      final v = Vault(dir, store);
      await v.create(pin, face: true);
      store.secret = Uint8List(32);
      await expectLater(v.unlock(pin), throwsA(isA<WrongPin>()));
      store.secret = null;
      await expectLater(v.unlock(pin), throwsA(isA<FaceSecretLost>()));
    });

    test('cancelar o rosto não gasta tentativas', () async {
      final v = Vault(dir, store);
      await v.create(pin, face: true);
      store.cancel = true;
      await expectLater(v.unlock(pin), throwsA(isA<FaceCancelled>()));
      expect(store.attempts, '{"n":0}');
    });

    test('bloqueia à quinta falha e liberta depois da espera', () async {
      var now = DateTime(2027);
      final v = Vault(dir, store, now: () => now);
      await v.create(pin, face: true);
      for (var i = 0; i < 5; i++) {
        await expectLater(v.unlock('112233'), throwsA(isA<WrongPin>()));
      }
      await expectLater(v.unlock(pin), throwsA(isA<TooManyAttempts>()));
      now = now.add(const Duration(seconds: 31));
      await v.unlock(pin);
      expect(await v.lockedUntil(), isNull);
    });

    test('recuperação recupera a chave e permite novo PIN', () async {
      final v = Vault(dir, store);
      final made = await v.create(pin, face: true);
      store.secret = null;
      final key = await v.openWithRecovery(
        made.recovery.toLowerCase().replaceAll('-', ' '),
      );
      expect(key, made.key);
      await v.setPin(key, '903172', face: true);
      expect(await v.unlock('903172'), made.key);
      await expectLater(v.unlock(pin), throwsA(isA<WrongPin>()));
      final renewed = await v.renewRecovery(key);
      await expectLater(
        v.openWithRecovery(made.recovery),
        throwsA(isA<WrongRecoveryCode>()),
      );
      expect(await v.openWithRecovery(renewed), made.key);
    });

    test('recusa PIN fracos', () {
      for (final bad in [
        '11111111', '12345678', '87654321', '12121212', '48204820',
        '25122000', '20001225', '111111', '123456', '121212', '251200', //
      ]) {
        expect(weakPinReason(bad), isNotNull, reason: bad);
      }
      expect(weakPinReason(pin), isNull);
    });
  });

  group('dados', () {
    final entry = Entry(
      id: 'e1',
      nature: Nature.salario,
      amount: 45000000,
      date: DateTime(2027, 1, 29),
      reason: 'Salário de Janeiro SEGREDO',
      counterparty: 'Empresa X',
    );
    final doc = DraftAttachment(
      kind: DocKind.comprovativo,
      name: 'talao.jpg',
      mime: 'image/jpeg',
      bytes: Uint8List.fromList(('CONTEUDO-DO-TALAO' * 50).codeUnits),
    );

    bool diskHas(String needle) => dir
        .listSync(recursive: true)
        .whereType<File>()
        .any((f) => String.fromCharCodes(f.readAsBytesSync()).contains(needle));

    test('nada fica legível em disco e a chave errada não abre', () async {
      final key = Crypto.randomBytes(32);
      final repo = await Repository.open(dir, key);
      final saved = await repo.save(entry, [doc]);
      expect(await repo.read(saved.attachments.single), doc.bytes);
      repo.close();
      expect(diskHas('SEGREDO'), isFalse);
      expect(diskHas('CONTEUDO-DO-TALAO'), isFalse);
      expect(diskHas('SQLite format 3'), isFalse);
      await expectLater(
        Repository.open(dir, Crypto.randomBytes(32)),
        throwsA(anything),
      );
      final again = await Repository.open(dir, key);
      expect(again.entries().single.reason, entry.reason);
      again.close();
    });

    test('remover um anexo ou o registo apaga os ficheiros', () async {
      final repo = await Repository.open(dir, Crypto.randomBytes(32));
      int files() => Directory('${dir.path}/anexos').listSync().length;
      final saved = await repo.save(entry, [doc, doc]);
      expect(files(), 2);
      final less = await repo.save(
        Entry.fromMap(saved.toMap(), [saved.attachments.first]),
        [],
      );
      expect(files(), 1);
      repo.delete(less);
      expect(files(), 0);
      expect(repo.entries(), isEmpty);
      repo.close();
    });

    test('a cópia de segurança abre noutro aparelho', () async {
      final a = await Repository.open(dir, Crypto.randomBytes(32));
      await a.save(entry, [doc]);
      a.db.saveTaxParam(
        defaultTaxParams.last.copyWith(value: '1.200.000', confirmed: true),
      );
      a.db.saveProfile(const Profile(name: 'Maria'));
      final file = await Backup.create(a, 'uma frase comprida');
      a.close();
      await expectLater(
        Backup.read(file, 'outra frase qualquer'),
        throwsA(isA<InvalidBackup>()),
      );
      final broken = Uint8List.fromList(file)..[file.length ~/ 2] ^= 1;
      await expectLater(
        Backup.read(broken, 'uma frase comprida'),
        throwsA(isA<InvalidBackup>()),
      );

      final other = Directory('${dir.path}/b')..createSync();
      final b = await Repository.open(other, Crypto.randomBytes(32));
      await b.save(Entry.fromMap({...entry.toMap(), 'id': 'velho'}), [doc]);
      final content = await Backup.read(file, 'uma frase comprida');
      expect(content.profile?.name, 'Maria');
      await b.replaceAll(content.items, content.params);
      final restored = b.entries().single;
      expect(restored.id, 'e1');
      expect(await b.read(restored.attachments.single), doc.bytes);
      expect(b.db.taxParams().last.value, '1.200.000');
      expect(Directory('${other.path}/anexos').listSync().length, 1);
      b.close();
    });

    test('a base de dados aceita alterações depois de migrada', () async {
      final key = await Crypto.derive(Crypto.randomBytes(32), 'db');
      final db = AppDatabase.open('${dir.path}/x.db', key)
        ..saveSetting('lock', '60');
      expect(db.setting('lock'), '60');
      db.close();
    });
  });

  test('tempos', () async {
    final sw = Stopwatch()..start();
    await Crypto.stretch(pin, Crypto.randomBytes(16));
    final kdf = sw.elapsedMilliseconds;
    sw.reset();
    await Crypto.seal(Uint8List(3000000), Crypto.randomBytes(32), 'x');
    // ignore: avoid_print
    print('argon2 $kdf ms, AES 3 MB ${sw.elapsedMilliseconds} ms');
  });
}
