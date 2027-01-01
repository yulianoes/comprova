import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../domain/irps.dart';
import '../security/crypto.dart';
import 'database.dart';
import 'models.dart';

/// Junta a base de dados cifrada e os anexos cifrados em disco.
///
/// Regra de ordem: um ficheiro é gravado antes da linha que o refere e apagado
/// depois dela. Uma interrupção deixa, no máximo, um ficheiro órfão, que
/// [sweep] remove no arranque seguinte.
class Repository {
  Repository._(this.db, this._dir, this._fileKey);

  final AppDatabase db;
  final Directory _dir;
  final Uint8List _fileKey;

  static Future<Repository> open(Directory root, Uint8List dataKey) async {
    final dir = Directory(p.join(root.path, 'anexos'))
      ..createSync(recursive: true);
    final db = AppDatabase.open(
      p.join(root.path, 'comprova.db'),
      await Crypto.derive(dataKey, 'db'),
    );
    final repo = Repository._(db, dir, await Crypto.derive(dataKey, 'files'));
    repo.sweep();
    return repo;
  }

  static void wipe(Directory root) {
    for (final name in ['comprova.db', 'comprova.db-journal']) {
      final f = File(p.join(root.path, name));
      if (f.existsSync()) f.deleteSync();
    }
    final dir = Directory(p.join(root.path, 'anexos'));
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }

  void close() {
    _fileKey.fillRange(0, _fileKey.length, 0);
    db.close();
  }

  File _file(String id) => File(p.join(_dir.path, '$id.bin'));

  List<Entry> entries() => db.entries();

  Future<Uint8List> read(Attachment a) async =>
      Crypto.open(await _file(a.id).readAsBytes(), _fileKey, a.id);

  Future<Attachment> _store(DraftAttachment d) async {
    final id = Crypto.newId();
    final sealed = await Crypto.seal(d.bytes, _fileKey, id);
    final tmp = File('${_file(id).path}.tmp');
    await tmp.writeAsBytes(sealed, flush: true);
    await tmp.rename(_file(id).path);
    return Attachment(
      id: id,
      kind: d.kind,
      name: d.name,
      mime: d.mime,
      size: d.bytes.length,
      sha256: await Crypto.sha256Hex(d.bytes),
    );
  }

  /// Guarda [entry] com os anexos que já tem mais os [drafts].
  Future<Entry> save(Entry entry, List<DraftAttachment> drafts) async {
    final added = <Attachment>[];
    try {
      for (final d in drafts) {
        added.add(await _store(d));
      }
      final full = Entry.fromMap(entry.toMap(), [
        ...entry.attachments,
        ...added,
      ]);
      db.save(full);
      sweep();
      return full;
    } catch (_) {
      _deleteFiles(added.map((a) => a.id));
      rethrow;
    }
  }

  void delete(Entry e) {
    db.delete(e.id);
    _deleteFiles(e.attachments.map((a) => a.id));
  }

  /// Substitui tudo por uma cópia de segurança já validada.
  Future<void> replaceAll(
    List<(Entry, List<DraftAttachment>)> items,
    List<TaxParam> params,
  ) async {
    final added = <String>[];
    try {
      final entries = <Entry>[];
      for (final (e, drafts) in items) {
        final files = <Attachment>[];
        for (final d in drafts) {
          final a = await _store(d);
          added.add(a.id);
          files.add(a);
        }
        entries.add(Entry.fromMap(e.toMap(), files));
      }
      db.replaceAll(entries, params);
    } catch (_) {
      _deleteFiles(added);
      rethrow;
    }
    sweep();
  }

  void _deleteFiles(Iterable<String> ids) {
    for (final id in ids) {
      final f = _file(id);
      if (f.existsSync()) f.deleteSync();
    }
  }

  void sweep() {
    final known = {
      for (final e in db.entries())
        for (final a in e.attachments) '${a.id}.bin',
    };
    for (final f in _dir.listSync().whereType<File>()) {
      if (!known.contains(p.basename(f.path))) f.deleteSync();
    }
  }
}
