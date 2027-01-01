import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../domain/irps.dart';
import '../security/crypto.dart';
import 'models.dart';
import 'profile.dart';
import 'repository.dart';

class InvalidBackup implements Exception {
  const InvalidBackup(this.message);
  final String message;
}

typedef BackupContent = ({
  List<(Entry, List<DraftAttachment>)> items,
  List<TaxParam> params,
  Profile? profile,
});

/// Cópia cifrada com frase-passe própria: abre-se noutro telemóvel, sem
/// depender do PIN nem do Face ID deste.
///
/// Formato: "CMPV1" | sal (16) | AES-GCM(zip). O zip tem `dados.json` e os
/// anexos em `f/<id>`.
abstract final class Backup {
  static final _magic = ascii.encode('CMPV1');
  static const minPassphrase = 10;

  static Future<Uint8List> create(Repository repo, String passphrase) async {
    final entries = repo.entries();
    final archive = Archive();
    final me = repo.db.profile();
    final json = {
      'profile': {'name': me.name, 'nif': me.nif},
      'entries': [
        for (final e in entries)
          {
            ...e.toMap(),
            'attachments': [for (final a in e.attachments) a.toMap()],
          },
      ],
      'params': [
        for (final t in repo.db.taxParams())
          {'key': t.key, 'value': t.value, 'confirmed': t.confirmed},
      ],
    };
    final data = utf8.encode(jsonEncode(json));
    archive.add(ArchiveFile.bytes('dados.json', data));
    for (final e in entries) {
      for (final a in e.attachments) {
        archive.add(ArchiveFile.bytes('f/${a.id}', await repo.read(a)));
      }
    }
    final zip = await _zip(archive);
    final salt = Crypto.randomBytes(16);
    final key = await Crypto.stretch(passphrase, salt);
    final sealed = await Crypto.seal(zip, key, 'backup');
    return (BytesBuilder(copy: false)
          ..add(_magic)
          ..add(salt)
          ..add(sealed))
        .takeBytes();
  }

  /// Decifra e valida tudo antes de devolver; quem chama só substitui os dados
  /// se isto terminar sem erro.
  static Future<BackupContent> read(Uint8List file, String passphrase) async {
    final head = _magic.length;
    if (file.length < head + 44 ||
        ascii.decode(file.sublist(0, head), allowInvalid: true) != 'CMPV1') {
      throw const InvalidBackup('Este ficheiro não é uma cópia do Comprova.');
    }
    final key = await Crypto.stretch(
      passphrase,
      Uint8List.sublistView(file, head, head + 16),
    );
    final Uint8List zip;
    try {
      zip = await Crypto.open(
        Uint8List.sublistView(file, head + 16),
        key,
        'backup',
      );
    } on DecryptException {
      throw const InvalidBackup(
        'Frase-passe errada ou ficheiro danificado. Nada foi alterado.',
      );
    }
    try {
      final archive = ZipDecoder().decodeBytes(zip);
      Uint8List bytes(String name) => archive.findFile(name)!.readBytes()!;
      final json =
          jsonDecode(utf8.decode(bytes('dados.json'))) as Map<String, dynamic>;
      final items = <(Entry, List<DraftAttachment>)>[];
      for (final raw in (json['entries'] as List).cast<Map>()) {
        final m = raw.cast<String, Object?>();
        final drafts = <DraftAttachment>[];
        for (final r in (m['attachments'] as List).cast<Map>()) {
          final a = Attachment.fromMap(r.cast<String, Object?>());
          final content = bytes('f/${a.id}');
          if (await Crypto.sha256Hex(content) != a.sha256) {
            throw const FormatException('sha256');
          }
          drafts.add(
            DraftAttachment(
              kind: a.kind,
              name: a.name,
              mime: a.mime,
              bytes: content,
            ),
          );
        }
        items.add((Entry.fromMap(m), drafts));
      }
      final saved = {
        for (final t in (json['params'] as List).cast<Map>()) t['key']: t,
      };
      // Ausente nas cópias feitas antes de existir conta.
      final me = json['profile'] as Map?;
      return (
        profile: me == null
            ? null
            : Profile(name: me['name'] as String, nif: me['nif'] as String),
        items: items,
        params: [
          for (final d in defaultTaxParams)
            if (saved[d.key] case final t?)
              d.copyWith(
                value: t['value'] as String,
                confirmed: t['confirmed'] as bool,
              ),
        ],
      );
    } catch (_) {
      throw const InvalidBackup(
        'A cópia está incompleta ou é de outra versão. Nada foi alterado.',
      );
    }
  }

  static Future<Uint8List> _zip(Archive archive) =>
      Isolate.run(() => ZipEncoder().encodeBytes(archive));
}
