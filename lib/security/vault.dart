import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'crypto.dart';
import 'secret_store.dart';

class WrongPin implements Exception {
  const WrongPin(this.failures);
  final int failures;
}

class WrongRecoveryCode implements Exception {
  const WrongRecoveryCode();
}

class TooManyAttempts implements Exception {
  const TooManyAttempts(this.until);
  final DateTime until;
}

/// Cofre da chave de dados.
///
/// A chave que cifra tudo é aleatória. É guardada em `cofre.json` embrulhada
/// duas vezes:
///  * por PIN + segredo do Keychain libertado pelo Face ID (uso diário);
///  * pelo código de recuperação (PIN esquecido, Face ID reposto, telemóvel
///    novo com cópia do sistema).
/// O ficheiro, sozinho, não permite testar PINs: falta sempre o segredo facial.
class Vault {
  Vault(this.dir, this.store, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final Directory dir;
  final SecretStore store;
  final DateTime Function() _now;

  File get _file => File(p.join(dir.path, 'cofre.json'));

  bool get exists => _file.existsSync();

  Map<String, dynamic> _load() =>
      jsonDecode(_file.readAsStringSync()) as Map<String, dynamic>;

  void _save(Map<String, dynamic> data) {
    final tmp = File('${_file.path}.tmp')
      ..writeAsStringSync(jsonEncode(data), flush: true);
    tmp.renameSync(_file.path);
  }

  /// Comprimento do PIN desta conta. As primeiras contas tinham 8 dígitos e
  /// não o guardavam.
  int get currentPinLength =>
      exists ? _load()['pinLength'] as int? ?? 8 : pinLength;

  bool get usesFace => exists && _load()['face'] == true;

  /// Cria o cofre e devolve a chave e o código de recuperação.
  Future<({Uint8List key, String recovery})> create(
    String pin, {
    required bool face,
  }) async {
    final key = Crypto.randomBytes(32);
    final data = <String, dynamic>{'v': 1};
    final recovery = await _wrapRecovery(data, key);
    await _wrapPin(data, key, pin, face: face);
    await _resetAttempts();
    _save(data);
    return (key: key, recovery: recovery);
  }

  Future<Uint8List> unlock(String pin) async {
    await _checkLock();
    final data = _load();
    final face = await store.readFaceSecret(protected: data['face'] == true);
    final kek = await _pinKek(pin, base64Decode(data['pinSalt']), face);
    try {
      final key = await Crypto.open(base64Decode(data['pinBlob']), kek, 'pin');
      await _resetAttempts();
      return key;
    } on DecryptException {
      throw WrongPin(await _registerFailure());
    }
  }

  Future<Uint8List> openWithRecovery(String code) async {
    final data = _load();
    final stretched = await Crypto.stretch(
      normalizeRecovery(code),
      base64Decode(data['recSalt']),
    );
    try {
      return await Crypto.open(
        base64Decode(data['recBlob']),
        stretched,
        'recovery',
      );
    } on DecryptException {
      throw const WrongRecoveryCode();
    }
  }

  /// Novo PIN e novo segredo facial. A chave de dados não muda, por isso nada
  /// precisa de ser cifrado outra vez.
  Future<void> setPin(Uint8List key, String pin, {required bool face}) async {
    final data = _load();
    await _wrapPin(data, key, pin, face: face);
    await _resetAttempts();
    _save(data);
  }

  Future<String> renewRecovery(Uint8List key) async {
    final data = _load();
    final code = await _wrapRecovery(data, key);
    _save(data);
    return code;
  }

  Future<void> destroy() async {
    if (exists) _file.deleteSync();
    await store.clear();
  }

  Future<void> _wrapPin(
    Map<String, dynamic> data,
    Uint8List key,
    String pin, {
    required bool face,
  }) async {
    final secret = Crypto.randomBytes(32);
    final salt = Crypto.randomBytes(16);
    final blob = await Crypto.seal(
      key,
      await _pinKek(pin, salt, secret),
      'pin',
    );
    await store.writeFaceSecret(secret, protected: face);
    data
      ..['face'] = face
      ..['pinLength'] = pin.length
      ..['pinSalt'] = base64Encode(salt)
      ..['pinBlob'] = base64Encode(blob);
  }

  Future<String> _wrapRecovery(Map<String, dynamic> data, Uint8List key) async {
    final code = _newRecoveryCode();
    final salt = Crypto.randomBytes(16);
    final kek = await Crypto.stretch(normalizeRecovery(code), salt);
    data
      ..['recSalt'] = base64Encode(salt)
      ..['recBlob'] = base64Encode(await Crypto.seal(key, kek, 'recovery'));
    return code;
  }

  Future<Uint8List> _pinKek(String pin, Uint8List salt, Uint8List face) async {
    final stretched = await Crypto.stretch(pin, salt);
    return Crypto.derive([...stretched, ...face], 'pin+face');
  }

  // ---- Tentativas -------------------------------------------------------

  static const freeAttempts = 4;

  static Duration penalty(int failures) => switch (failures) {
    <= freeAttempts => Duration.zero,
    5 => const Duration(seconds: 30),
    6 => const Duration(minutes: 2),
    7 => const Duration(minutes: 10),
    8 => const Duration(minutes: 30),
    _ => const Duration(hours: 2),
  };

  Future<(int, DateTime?)> _attempts() async {
    final raw = await store.readAttempts();
    if (raw == null) return (0, null);
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final until = json['until'] as int?;
    return (
      json['n'] as int,
      until == null ? null : DateTime.fromMillisecondsSinceEpoch(until),
    );
  }

  Future<DateTime?> lockedUntil() async {
    final (_, until) = await _attempts();
    return until != null && until.isAfter(_now()) ? until : null;
  }

  Future<void> _checkLock() async {
    final until = await lockedUntil();
    if (until != null) throw TooManyAttempts(until);
  }

  Future<int> _registerFailure() async {
    final n = (await _attempts()).$1 + 1;
    final wait = penalty(n);
    await store.writeAttempts(
      jsonEncode({
        'n': n,
        if (wait > Duration.zero)
          'until': _now().add(wait).millisecondsSinceEpoch,
      }),
    );
    return n;
  }

  Future<void> _resetAttempts() => store.writeAttempts(jsonEncode({'n': 0}));

  // ---- Código de recuperação --------------------------------------------

  // Sem I, L, O e U: não se confundem quando copiados à mão.
  static const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// 24 caracteres de 5 bits: 120 bits, impossível de adivinhar offline.
  static String _newRecoveryCode() {
    final chars = Crypto.randomBytes(24).map((b) => _alphabet[b & 31]).join();
    return [for (var i = 0; i < 24; i += 4) chars.substring(i, i + 4)]
        .join('-');
  }

  static String normalizeRecovery(String code) => code
      .toUpperCase()
      .replaceAll('O', '0')
      .replaceAll(RegExp('[IL]'), '1')
      .replaceAll(RegExp('[^0-9A-Z]'), '');
}

/// Comprimento dos PIN novos. As contas existentes mantêm o seu até o PIN ser
/// mudado. São só 6 dígitos porque o PIN nunca vale sozinho: falta o rosto.
const pinLength = 6;

/// Motivo para recusar um PIN fraco, ou null se for aceitável.
String? weakPinReason(String pin) {
  if (RegExp(r'^(\d)\1+$').hasMatch(pin)) {
    return 'Escolhe um PIN que não repita sempre o mesmo número.';
  }
  final d = pin.codeUnits;
  final steps = {for (var i = 1; i < d.length; i++) (d[i] - d[i - 1]) % 10};
  if (steps.length == 1) return 'Escolhe um PIN que não seja uma sequência.';
  for (final n in [2, 3, 4]) {
    if (pin.length % n == 0 &&
        pin.length > n &&
        pin == pin.substring(0, n) * (pin.length ~/ n)) {
      return 'Escolhe um PIN que não repita o mesmo bloco.';
    }
  }
  if (_looksLikeDate(pin)) {
    return 'Evita datas: são as primeiras a ser testadas.';
  }
  return null;
}

bool _looksLikeDate(String s) {
  int n(int a, int b) => int.parse(s.substring(a, b));
  bool day(int d, int m) => d >= 1 && d <= 31 && m >= 1 && m <= 12;
  bool year(int y) => y >= 1940 && y <= 2035;
  return switch (s.length) {
    6 => day(n(0, 2), n(2, 4)) || day(n(4, 6), n(2, 4)),
    8 =>
      (day(n(0, 2), n(2, 4)) && year(n(4, 8))) ||
          (day(n(6, 8), n(4, 6)) && year(n(0, 4))),
    _ => false,
  };
}
