import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Falha de autenticação: chave errada ou conteúdo adulterado.
class DecryptException implements Exception {
  const DecryptException();
}

/// Primitivas usadas pela app. Nada aqui é inventado: Argon2id, HKDF-SHA256 e
/// AES-256-GCM, todos do pacote `cryptography`.
abstract final class Crypto {
  static final _random = Random.secure();

  static Uint8List randomBytes(int n) =>
      Uint8List.fromList(List.generate(n, (_) => _random.nextInt(256)));

  /// Argon2id com os parâmetros mínimos recomendados pela OWASP
  /// (19 MiB, 2 iterações, 1 via). Corre fora da thread da interface.
  static Future<Uint8List> stretch(String secret, Uint8List salt) =>
      Isolate.run(() async {
        final kdf = Argon2id(
          memory: 19456,
          iterations: 2,
          parallelism: 1,
          hashLength: 32,
        );
        final key = await kdf.deriveKeyFromPassword(
          password: secret,
          nonce: salt,
        );
        return Uint8List.fromList(await key.extractBytes());
      });

  static Future<Uint8List> derive(List<int> key, String purpose) async {
    final out = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: SecretKey(key),
      nonce: const [],
      info: utf8.encode('comprova/v1/$purpose'),
    );
    return Uint8List.fromList(await out.extractBytes());
  }

  /// Devolve nonce | texto cifrado | mac. [context] fica autenticado, para que
  /// um bloco cifrado não possa ser trocado por outro.
  static Future<Uint8List> seal(
    Uint8List plain,
    Uint8List key,
    String context,
  ) => Isolate.run(() async {
    final box = await AesGcm.with256bits().encrypt(
      plain,
      secretKey: SecretKey(key),
      aad: utf8.encode(context),
    );
    return box.concatenation();
  });

  static Future<Uint8List> open(
    Uint8List sealed,
    Uint8List key,
    String context,
  ) => Isolate.run(() async {
    if (sealed.length < 28) throw const DecryptException();
    try {
      final box = SecretBox.fromConcatenation(
        sealed,
        nonceLength: 12,
        macLength: 16,
      );
      return Uint8List.fromList(
        await AesGcm.with256bits().decrypt(
          box,
          secretKey: SecretKey(key),
          aad: utf8.encode(context),
        ),
      );
    } on SecretBoxAuthenticationError {
      throw const DecryptException();
    }
  });

  static Future<String> sha256Hex(Uint8List bytes) =>
      Isolate.run(() async => hex((await Sha256().hash(bytes)).bytes));

  static String hex(List<int> b) =>
      b.map((e) => e.toRadixString(16).padLeft(2, '0')).join();

  static String newId() => hex(randomBytes(16));
}
