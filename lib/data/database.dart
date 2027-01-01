import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../domain/irps.dart';
import '../security/crypto.dart';
import 'models.dart';
import 'profile.dart';

class CipherUnavailable implements Exception {
  @override
  String toString() =>
      'O SQLite desta compilação não tem cifra. Ver "hooks" no pubspec.yaml.';
}

/// Acesso directo ao SQLite. O volume é pequeno (um utilizador), por isso as
/// chamadas síncronas chegam e evitam estados intermédios.
class AppDatabase {
  AppDatabase._(this._db);
  final Database _db;

  static AppDatabase open(String path, Uint8List key) {
    final db = sqlite3.open(path);
    try {
      // Sem cifra não se abre: o Dart pode cair em silêncio no SQLite do
      // sistema, que ignora PRAGMA key e gravaria tudo em claro.
      if (db.select('PRAGMA cipher').isEmpty) throw CipherUnavailable();
      db
        ..execute("PRAGMA key = '${Crypto.hex(key)}'")
        ..execute('PRAGMA foreign_keys = ON')
        ..execute('PRAGMA secure_delete = ON');
      final app = AppDatabase._(db);
      app._migrate();
      return app;
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  void close() => _db.close();

  void _migrate() {
    if (_db.userVersion < 1) {
      _tx(() {
        _db.execute('''
          CREATE TABLE entries(
            id TEXT PRIMARY KEY, nature TEXT NOT NULL,
            amount INTEGER NOT NULL CHECK(amount > 0),
            date TEXT NOT NULL, reason TEXT NOT NULL,
            counterparty TEXT NOT NULL DEFAULT '', nif TEXT NOT NULL DEFAULT '',
            bank TEXT NOT NULL DEFAULT '', reference TEXT NOT NULL DEFAULT '',
            gross INTEGER, withheld INTEGER);
          CREATE INDEX entries_date ON entries(date);
          CREATE TABLE attachments(
            id TEXT PRIMARY KEY,
            entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
            position INTEGER NOT NULL, kind TEXT NOT NULL, name TEXT NOT NULL,
            mime TEXT NOT NULL, size INTEGER NOT NULL, sha256 TEXT NOT NULL);
          CREATE INDEX attachments_entry ON attachments(entry_id);
          CREATE TABLE tax_params(
            key TEXT PRIMARY KEY, value TEXT NOT NULL, confirmed INTEGER NOT NULL);
          CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL);
        ''');
        _db.userVersion = 1;
      });
    }
  }

  void _tx(void Function() body) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      body();
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  List<Entry> entries() {
    final files = <String, List<Attachment>>{};
    for (final row in _db.select(
      'SELECT * FROM attachments ORDER BY entry_id, position',
    )) {
      files
          .putIfAbsent(row['entry_id'] as String, () => [])
          .add(Attachment.fromMap(row));
    }
    return [
      for (final row in _db.select(
        'SELECT * FROM entries ORDER BY date DESC, rowid DESC',
      ))
        Entry.fromMap(row, files[row['id']] ?? const []),
    ];
  }

  void _insert(String table, Map<String, Object?> m) => _db.execute(
    'INSERT INTO $table(${m.keys.join(',')}) '
    'VALUES(${List.filled(m.length, '?').join(',')})',
    m.values.toList(),
  );

  void _put(Entry e) {
    final m = e.toMap();
    _db.execute(
      'INSERT INTO entries(${m.keys.join(',')}) '
      'VALUES(${List.filled(m.length, '?').join(',')}) '
      'ON CONFLICT(id) DO UPDATE SET '
      '${m.keys.where((k) => k != 'id').map((k) => '$k=excluded.$k').join(',')}',
      m.values.toList(),
    );
    _db.execute('DELETE FROM attachments WHERE entry_id = ?', [e.id]);
    for (final (i, a) in e.attachments.indexed) {
      _insert('attachments', {...a.toMap(), 'entry_id': e.id, 'position': i});
    }
  }

  void save(Entry e) => _tx(() => _put(e));

  void delete(String id) =>
      _db.execute('DELETE FROM entries WHERE id = ?', [id]);

  void replaceAll(List<Entry> entries, List<TaxParam> params) => _tx(() {
    _db.execute('DELETE FROM entries');
    entries.forEach(_put);
    params.forEach(_putParam);
  });

  List<TaxParam> taxParams() {
    final rows = {
      for (final r in _db.select('SELECT * FROM tax_params')) r['key']: r,
    };
    return [
      for (final d in defaultTaxParams)
        if (rows[d.key] case final r?)
          d.copyWith(
            value: r['value'] as String,
            confirmed: r['confirmed'] == 1,
          )
        else
          d,
    ];
  }

  void _putParam(TaxParam p) => _db.execute(
    'INSERT OR REPLACE INTO tax_params(key,value,confirmed) VALUES(?,?,?)',
    [p.key, p.value, p.confirmed ? 1 : 0],
  );

  void saveTaxParam(TaxParam p) => _putParam(p);

  Profile profile() =>
      Profile(name: setting('name') ?? '', nif: setting('nif') ?? '');

  void saveProfile(Profile p) => _tx(() {
    saveSetting('name', p.name);
    saveSetting('nif', p.nif);
  });

  String? setting(String key) =>
      _db.select('SELECT value FROM settings WHERE key = ?', [
            key,
          ]).firstOrNull?['value']
          as String?;

  void saveSetting(String key, String value) => _db.execute(
    'INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)',
    [key, value],
  );
}
