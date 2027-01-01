import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// O utilizador cancelou ou falhou a verificação facial.
class FaceCancelled implements Exception {
  const FaceCancelled();
}

/// O segredo já não existe: normalmente porque o Face ID foi reposto no
/// telemóvel, o que invalida o item do Keychain de propósito.
class FaceSecretLost implements Exception {
  const FaceSecretLost();
}

/// Guarda o segundo factor e o contador de tentativas.
abstract interface class SecretStore {
  Future<bool> faceAvailable();

  /// Pede a verificação uma vez, antes de criar o cofre.
  Future<bool> confirmFace();
  Future<void> writeFaceSecret(Uint8List secret, {required bool protected});
  Future<Uint8List> readFaceSecret({required bool protected});
  Future<String?> readAttempts();
  Future<void> writeAttempts(String value);
  Future<void> clear();
}

class DeviceSecretStore implements SecretStore {
  final _auth = LocalAuthentication();

  /// Nenhuma verificação facial real acaba em menos tempo do que isto.
  static const _fastestFace = Duration(milliseconds: 300);

  static const _faceKey = 'comprova.face';
  static const _attemptsKey = 'comprova.attempts';

  /// Só legível com a biometria inscrita neste momento; nunca sai do aparelho.
  static const _protected = FlutterSecureStorage(
    iOptions: IOSOptions(
      accountName: 'comprova.protected',
      accessibility: KeychainAccessibility.unlocked_this_device,
      accessControlFlags: [AccessControlFlag.biometryCurrentSet],
    ),
    aOptions: AndroidOptions.biometric(
      enforceBiometrics: true,
      requireBiometricsPerOperation: true,
      biometricType: AndroidBiometricType.strongBiometricOnly,
      storageNamespace: 'comprova_protected',
      biometricPromptTitle: 'Abrir o Comprova',
      biometricPromptSubtitle: 'Segundo factor de segurança',
      biometricPromptNegativeButton: 'Cancelar',
    ),
  );

  static const _plain = FlutterSecureStorage(
    iOptions: IOSOptions(
      accountName: 'comprova.plain',
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
    aOptions: AndroidOptions(storageNamespace: 'comprova_plain'),
  );

  FlutterSecureStorage _for(bool protected) => protected ? _protected : _plain;

  @override
  Future<bool> faceAvailable() async {
    try {
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } on Exception {
      return false;
    }
  }

  @override
  Future<bool> confirmFace() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Confirmar que és tu',
        biometricOnly: true,
      );
    } on LocalAuthException {
      return false;
    }
  }

  @override
  Future<void> writeFaceSecret(
    Uint8List secret, {
    required bool protected,
  }) async {
    final store = _for(protected);
    await store.delete(key: _faceKey);
    await store.write(key: _faceKey, value: base64Encode(secret));
  }

  @override
  Future<Uint8List> readFaceSecret({required bool protected}) async {
    final clock = Stopwatch()..start();
    final String? value;
    try {
      value = await _for(protected).read(key: _faceKey);
    } on PlatformException {
      throw const FaceCancelled();
    }
    if (value == null) throw const FaceSecretLost();
    // Num aparelho real é o Keychain que exige o rosto. Se respondeu logo, não
    // o exigiu (acontece no simulador): a app pede-o, em vez de confiar. No
    // pior caso o utilizador é verificado duas vezes, nunca nenhuma.
    if (protected && clock.elapsed < _fastestFace && !await confirmFace()) {
      throw const FaceCancelled();
    }
    return base64Decode(value);
  }

  @override
  Future<String?> readAttempts() => _plain.read(key: _attemptsKey);

  @override
  Future<void> writeAttempts(String value) =>
      _plain.write(key: _attemptsKey, value: value);

  @override
  Future<void> clear() async {
    await _protected.delete(key: _faceKey);
    await _plain.delete(key: _faceKey);
    await _plain.delete(key: _attemptsKey);
  }
}
