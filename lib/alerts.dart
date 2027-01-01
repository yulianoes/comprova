import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import 'domain/alerts.dart';
import 'session.dart';

/// Ligação às notificações do telemóvel.
abstract interface class AlertSink {
  Future<bool> request();
  Future<bool> allowed();

  /// Troca todas as notificações agendadas por [alerts].
  Future<void> replace(List<PlannedAlert> alerts);

  /// Aviso de teste, daqui a cinco segundos.
  Future<void> test();
}

class DeviceAlertSink implements AlertSink {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  // A permissão não é pedida aqui, só quando o utilizador activa os alertas.
  Future<void> _init() => _ready ??= _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
      ),
    ),
  );

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();
  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> request() async {
    await _init();
    return await _ios?.requestPermissions(alert: true, sound: true) ??
        await _android?.requestNotificationsPermission() ??
        false;
  }

  @override
  Future<bool> allowed() async {
    await _init();
    return (await _ios?.checkPermissions())?.isEnabled ??
        await _android?.areNotificationsEnabled() ??
        false;
  }

  @override
  Future<void> replace(List<PlannedAlert> alerts) async {
    await _init();
    await _plugin.cancelAllPendingNotifications();
    for (final (i, a) in alerts.indexed) {
      await _schedule(i, a.when, a.title, a.body);
    }
  }

  @override
  Future<void> test() async {
    await _init();
    await _schedule(
      9999,
      DateTime.now().add(const Duration(seconds: 5)),
      'Os alertas funcionam',
      'É assim que o Comprova te vai avisar.',
    );
  }

  Future<void> _schedule(int id, DateTime when, String title, String body) =>
      _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        // Instante absoluto: não precisa da base de dados de fusos.
        scheduledDate: tz.TZDateTime.from(when, tz.UTC),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: const NotificationDetails(
          iOS: DarwinNotificationDetails(),
          android: AndroidNotificationDetails('alertas', 'Alertas'),
        ),
      );
}

final alertSinkProvider = Provider<AlertSink>((_) => DeviceAlertSink());

@immutable
class AlertSettings {
  const AlertSettings({this.enabled, this.kinds = const {}});

  /// null enquanto o utilizador ainda não decidiu.
  final bool? enabled;
  final Set<AlertKind> kinds;
}

final alertsProvider = NotifierProvider<Alerts, AlertSettings>(Alerts.new);

class Alerts extends Notifier<AlertSettings> {
  Future<void> _queue = Future.value();

  @override
  AlertSettings build() {
    final db = ref.watch(sessionProvider.select((s) => s.repo))?.db;
    // Com a app bloqueada não se mexe no que já está agendado.
    if (db == null) return const AlertSettings();
    ref
      ..listen(entriesProvider, (_, _) => sync())
      ..listen(taxParamsProvider, (_, _) => sync());
    final on = db.setting('alerts');
    final settings = AlertSettings(
      enabled: on == null ? null : on == '1',
      kinds: {
        for (final k in AlertKind.values)
          if (db.setting('alert.${k.name}') != '0') k,
      },
    );
    Future.microtask(sync);
    return settings;
  }

  /// Última cópia ou, se nunca houve, a criação da conta.
  DateTime get backupSince {
    final db = ref.read(sessionProvider).repo!.db;
    final saved = db.setting('lastBackup') ?? db.setting('since');
    if (saved != null) return DateTime.parse(saved);
    final now = DateTime.now();
    db.saveSetting('since', now.toIso8601String());
    return now;
  }

  void backupDone() {
    ref
        .read(sessionProvider)
        .repo!
        .db
        .saveSetting('lastBackup', DateTime.now().toIso8601String());
    sync();
  }

  String get _filing =>
      ref.read(taxParamsProvider).firstWhere((p) => p.key == 'filing').value;

  List<ActiveAlert> active([DateTime? now]) {
    // Ao bloquear, o ecrã ainda se redesenha uma vez já sem base de dados.
    if (ref.read(sessionProvider).repo == null) return const [];
    return activeAlerts(
      entries: ref.read(entriesProvider),
      now: now ?? DateTime.now(),
      backupSince: backupSince,
      filing: _filing,
    );
  }

  /// Devolve false se o telemóvel recusou a permissão.
  Future<bool> enable() async {
    final ok = await ref
        .read(sessionProvider.notifier)
        .external(ref.read(alertSinkProvider).request);
    if (ref.read(sessionProvider).repo == null) return ok;
    _save(ok);
    return ok;
  }

  void disable() => _save(false);

  void _save(bool on) {
    ref.read(sessionProvider).repo!.db.saveSetting('alerts', on ? '1' : '0');
    state = AlertSettings(enabled: on, kinds: state.kinds);
    sync();
  }

  void toggle(AlertKind k, bool on) {
    ref
        .read(sessionProvider)
        .repo!
        .db
        .saveSetting('alert.${k.name}', on ? '1' : '0');
    state = AlertSettings(
      enabled: state.enabled,
      kinds: on ? {...state.kinds, k} : ({...state.kinds}..remove(k)),
    );
    sync();
  }

  void sync() {
    if (!ref.mounted || ref.read(sessionProvider).repo == null) return;
    if (state.enabled == null) return;
    final plan = state.enabled!
        ? planAlerts(
            entries: ref.read(entriesProvider),
            kinds: state.kinds,
            now: DateTime.now(),
            backupSince: backupSince,
            filing: _filing,
          )
        : const <PlannedAlert>[];
    final sink = ref.read(alertSinkProvider);
    // Em fila, para duas actualizações seguidas não se misturarem.
    _queue = _queue.then((_) => sink.replace(plan)).catchError((Object e) {
      debugPrint('Alertas não agendados: $e');
    });
  }
}
