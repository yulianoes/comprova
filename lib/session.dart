import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'alerts.dart';
import 'data/backup.dart';
import 'data/models.dart';
import 'data/profile.dart';
import 'data/repository.dart';
import 'domain/irps.dart';
import 'security/secret_store.dart';
import 'security/vault.dart';

/// Substituídos em main.dart (e nos testes).
final rootDirProvider = Provider<Directory>((_) => throw UnimplementedError());
final secretStoreProvider = Provider<SecretStore>((_) => DeviceSecretStore());
final vaultProvider = Provider(
  (ref) => Vault(ref.watch(rootDirProvider), ref.watch(secretStoreProvider)),
);

enum Phase { setup, locked, open }

@immutable
class SessionState {
  const SessionState(this.phase, {this.repo, this.recoveryToShow});
  final Phase phase;
  final Repository? repo;

  /// Código acabado de criar, que o utilizador ainda tem de anotar.
  final String? recoveryToShow;
}

final sessionProvider = NotifierProvider<Session, SessionState>(Session.new);

class Session extends Notifier<SessionState> {
  Vault get _vault => ref.read(vaultProvider);
  Directory get _root => ref.read(rootDirProvider);

  Uint8List? _key;
  DateTime? _leftAt;
  int _external = 0;

  @override
  SessionState build() =>
      SessionState(ref.read(vaultProvider).exists ? Phase.locked : Phase.setup);

  Future<void> _open(Uint8List key, {String? recovery}) async {
    final repo = await Repository.open(_root, key);
    _key = key;
    state = SessionState(Phase.open, repo: repo, recoveryToShow: recovery);
  }

  Future<void> setup(Profile me, String pin, {required bool face}) async {
    // Restos de uma configuração interrompida não têm chave que os abra.
    Repository.wipe(_root);
    final made = await _vault.create(pin, face: face);
    final repo = await Repository.open(_root, made.key);
    repo.db
      ..saveProfile(me)
      ..saveSetting('since', DateTime.now().toIso8601String());
    repo.close();
    await _open(made.key, recovery: made.recovery);
  }

  Future<void> unlock(String pin) async =>
      _open(await external(() => _vault.unlock(pin)));

  Future<Uint8List> checkRecovery(String code) => _vault.openWithRecovery(code);

  Future<void> recover(Uint8List key, String pin, {required bool face}) async {
    await _vault.setPin(key, pin, face: face);
    await _open(key, recovery: await _vault.renewRecovery(key));
  }

  Future<void> changePin(String current, String next) async {
    final key = await external(() => _vault.unlock(current));
    await _vault.setPin(key, next, face: _vault.usesFace);
  }

  Future<void> renewRecovery(String pin) async {
    final key = await external(() => _vault.unlock(pin));
    final code = await _vault.renewRecovery(key);
    state = SessionState(Phase.open, repo: state.repo, recoveryToShow: code);
  }

  void recoverySaved() => state = SessionState(Phase.open, repo: state.repo);

  void lock() {
    final repo = state.repo;
    _key?.fillRange(0, _key!.length, 0);
    _key = null;
    _leftAt = null;
    if (repo == null) return;
    state = const SessionState(Phase.locked);
    repo.close();
  }

  Future<void> wipe() async {
    final repo = state.repo;
    _key = null;
    // A chave vai primeiro: mesmo que algo falhe a seguir, os dados já não
    // podem ser lidos.
    await _vault.destroy();
    try {
      await ref.read(alertSinkProvider).replace(const []);
    } on Object {
      // Sem notificações no aparelho não há nada a cancelar.
    }
    state = const SessionState(Phase.setup);
    repo?.close();
    Repository.wipe(_root);
  }

  // ---- Bloqueio automático ----------------------------------------------

  Duration get lockAfter => Duration(
    seconds: int.tryParse(state.repo?.db.setting('lockAfter') ?? '') ?? 60,
  );

  void setLockAfter(Duration d) =>
      state.repo!.db.saveSetting('lockAfter', '${d.inSeconds}');

  /// Câmara, galeria, partilha e Face ID tiram a app do primeiro plano. Aí dá-se
  /// uma folga de cinco minutos em vez do tempo escolhido.
  Future<T> external<T>(Future<T> Function() body) async {
    _external++;
    try {
      return await body();
    } finally {
      _external--;
    }
  }

  void onLifecycle(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) {
      _leftAt ??= DateTime.now();
      if (_external == 0 && state.phase == Phase.open) {
        if (lockAfter == Duration.zero) lock();
      }
    } else if (s == AppLifecycleState.resumed && _leftAt != null) {
      final away = DateTime.now().difference(_leftAt!);
      _leftAt = null;
      final limit = _external > 0 ? const Duration(minutes: 5) : lockAfter;
      // Relógio atrasado entretanto: na dúvida, bloqueia.
      if (away >= limit || away.isNegative) lock();
    }
  }
}

final entriesProvider = NotifierProvider<Entries, List<Entry>>(Entries.new);

class Entries extends Notifier<List<Entry>> {
  Repository get _repo => ref.read(sessionProvider).repo!;

  @override
  List<Entry> build() =>
      ref.watch(sessionProvider.select((s) => s.repo))?.entries() ?? const [];

  Future<Entry> save(Entry e, List<DraftAttachment> drafts) async {
    final saved = await _repo.save(e, drafts);
    state = _repo.entries();
    return saved;
  }

  void delete(Entry e) {
    _repo.delete(e);
    state = _repo.entries();
  }

  Future<void> restore(BackupContent c) async {
    await _repo.replaceAll(c.items, c.params);
    if (c.profile case final p? when p.name.isNotEmpty) {
      ref.read(profileProvider.notifier).save(p);
    }
    state = _repo.entries();
    ref.invalidate(taxParamsProvider);
  }
}

final taxParamsProvider = NotifierProvider<TaxParams, List<TaxParam>>(
  TaxParams.new,
);

class TaxParams extends Notifier<List<TaxParam>> {
  @override
  List<TaxParam> build() =>
      ref.watch(sessionProvider.select((s) => s.repo))?.db.taxParams() ??
      defaultTaxParams;

  void save(TaxParam p) {
    final db = ref.read(sessionProvider).repo!.db..saveTaxParam(p);
    state = db.taxParams();
  }
}

final profileProvider = NotifierProvider<ProfileController, Profile>(
  ProfileController.new,
);

class ProfileController extends Notifier<Profile> {
  @override
  Profile build() =>
      ref.watch(sessionProvider.select((s) => s.repo))?.db.profile() ??
      const Profile();

  void save(Profile p) {
    ref.read(sessionProvider).repo!.db.saveProfile(p);
    state = p;
  }
}
