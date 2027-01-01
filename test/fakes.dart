import 'dart:typed_data';

import 'package:comprovativos/alerts.dart';
import 'package:comprovativos/domain/alerts.dart';
import 'package:comprovativos/security/secret_store.dart';

class FakeStore implements SecretStore {
  Uint8List? secret;
  String? attempts;
  bool face = true;
  bool cancel = false;

  @override
  Future<bool> faceAvailable() async => face;
  @override
  Future<bool> confirmFace() async => !cancel;
  @override
  Future<void> writeFaceSecret(Uint8List s, {required bool protected}) async =>
      secret = s;
  @override
  Future<Uint8List> readFaceSecret({required bool protected}) async {
    if (cancel) throw const FaceCancelled();
    return secret ?? (throw const FaceSecretLost());
  }

  @override
  Future<String?> readAttempts() async => attempts;
  @override
  Future<void> writeAttempts(String v) async => attempts = v;
  @override
  Future<void> clear() async => secret = attempts = null;
}

class FakeSink implements AlertSink {
  bool grant = true;
  List<PlannedAlert> planned = [];
  @override
  Future<bool> request() async => grant;
  @override
  Future<bool> allowed() async => grant;
  @override
  Future<void> replace(List<PlannedAlert> a) async => planned = a;
  @override
  Future<void> test() async {}
}
