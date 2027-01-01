import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icons.dart';
import '../alerts.dart';
import '../appearance.dart';
import '../core/about.dart';
import '../core/format.dart';
import '../core/masks.dart';
import '../core/theme.dart';
import '../data/backup.dart';
import '../data/models.dart';
import '../data/profile.dart';
import '../domain/irps.dart';
import '../security/secret_store.dart';
import '../security/vault.dart';
import '../session.dart';
import 'brand.dart';
import 'common.dart';
import 'lock.dart';
import 'onboarding.dart';

String pinError(Object e) => switch (e) {
  WrongPin() => 'PIN errado.',
  FaceCancelled() => 'Falta a verificação facial.',
  FaceSecretLost() => 'O rosto registado mudou. Bloqueia a app e usa o código.',
  TooManyAttempts() => 'Demasiadas tentativas. Espera um pouco.',
  _ => 'Não foi possível concluir. Tenta outra vez.',
};

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  Session get _session => ref.read(sessionProvider.notifier);

  Future<String?> _ask(
    String title,
    String label,
    String body, {
    required String action,
    String? Function(String)? check,
  }) => showDialog<String>(
    context: context,
    builder: (_) => _SecretDialog(
      title: title,
      label: label,
      body: body,
      action: action,
      check: check,
    ),
  );

  Future<void> _backup(Rect origin) async {
    final pass = await _ask(
      'Cópia de segurança cifrada',
      'Frase-passe',
      'Escolhe uma frase só para esta cópia. Sem ela, a cópia não se abre.',
      action: 'Criar cópia',
      check: (v) => v.trim().length < Backup.minPassphrase
          ? 'Usa pelo menos ${Backup.minPassphrase} caracteres.'
          : null,
    );
    if (pass == null || !mounted) return;
    final repo = ref.read(sessionProvider).repo!;
    final bytes = await busy(
      context,
      'A cifrar a cópia…',
      () => Backup.create(repo, pass),
    );
    if (bytes == null) return;
    await shareFile(
      ref,
      origin,
      bytes,
      'comprova-${dateKey(DateTime.now())}.cofre',
      'application/octet-stream',
    );
    if (ref.read(sessionProvider).repo != null) {
      ref.read(alertsProvider.notifier).backupDone();
    }
  }

  Future<void> _restore() async {
    final Uint8List bytes;
    try {
      final f = await _session.external(() => FilePicker.pickFile());
      if (f == null) return;
      bytes = await f.readAsBytes();
      await FilePicker.clearTemporaryFiles();
    } on PlatformException {
      if (mounted) toast(context, 'Não foi possível ler esse ficheiro.');
      return;
    }
    if (!mounted) return;
    final pass = await _ask(
      'Abrir cópia de segurança',
      'Frase-passe da cópia',
      'É a frase que escolheste quando criaste a cópia.',
      action: 'Abrir cópia',
    );
    if (pass == null || !mounted) return;
    final content = await busy(
      context,
      'A verificar a cópia…',
      () => Backup.read(bytes, pass),
      onError: (e) => e is InvalidBackup
          ? e.message
          : 'Não foi possível ler a cópia. Nada foi alterado.',
    );
    if (content == null || !mounted) return;
    final now = ref.read(entriesProvider).length;
    final sure = await confirm(
      context,
      title: 'Substituir os dados actuais?',
      body:
          'A cópia tem ${content.items.length} registos. Os $now registos que estão agora na app são apagados.',
      action: 'Substituir',
    );
    if (!sure || !mounted) return;
    final done = await busy(context, 'A repor os registos…', () async {
      await ref.read(entriesProvider.notifier).restore(content);
      return true;
    });
    if (done == true && mounted) toast(context, 'Cópia reposta.');
  }

  Future<void> _newCode() async {
    final pin = await _ask(
      'Novo código de recuperação',
      'PIN actual',
      'O código antigo deixa de funcionar.',
      action: 'Criar código novo',
    );
    if (pin == null || !mounted) return;
    await busy(
      context,
      'A verificar…',
      () => _session.renewRecovery(pin),
      onError: pinError,
    );
  }

  Future<void> _wipe() async {
    final pin = await _ask(
      'Apagar tudo',
      'PIN actual',
      'Todos os registos e documentos são apagados deste telemóvel, sem volta. Cria primeiro uma cópia se os quiseres guardar.',
      action: 'Apagar tudo',
    );
    if (pin == null || !mounted) return;
    await busy(context, 'A apagar…', () async {
      await _session.external(() => ref.read(vaultProvider).unlock(pin));
      await _session.wipe();
    }, onError: pinError);
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(profileProvider);
    final look = ref.watch(appearanceProvider);
    final ink = Tinta.of(context);
    final usesFace = ref.watch(vaultProvider).usesFace;
    final text = Theme.of(context).textTheme;
    Widget tile(
      IconData icon,
      String title,
      String? sub,
      void Function(Rect) onTap,
    ) => Column(
      children: [
        Builder(
          builder: (c) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(icon, size: 25, color: ink.text),
            title: Text(title),
            subtitle: sub == null ? null : Text(sub),
            onTap: () => onTap(shareOrigin(c)),
          ),
        ),
        const Divider(),
      ],
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Folha(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 48),
            children: [
              Text('Definições', style: text.displaySmall),
              const SizedBox(height: 20),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 26,
                  backgroundColor: ink.wash,
                  child: me.name.isEmpty
                      ? Icon(Ph.user, color: ink.stamp)
                      : Text(
                          me.initials,
                          textScaler: TextScaler.noScaling,
                          style: text.titleLarge?.copyWith(color: ink.stamp),
                        ),
                ),
                title: Text(
                  me.name.isEmpty ? 'Completa a tua conta' : me.name,
                  style: text.titleLarge,
                ),
                subtitle: Text(
                  me.nif.isEmpty ? 'Juntar o NIF' : 'NIF ${me.nif}',
                ),
                trailing: const Icon(Ph.next),
                onTap: () => context.push('/conta'),
              ),
              const SectionTitle('Aspecto'),
              const Divider(),
              tile(Ph.palette, 'Aparência', switch (look.mode) {
                ThemeMode.system =>
                  'Automático, ${look.accent.label.toLowerCase()}',
                ThemeMode.light => 'Claro, ${look.accent.label.toLowerCase()}',
                ThemeMode.dark => 'Escuro, ${look.accent.label.toLowerCase()}',
              }, (_) => context.push('/aspecto')),
              const SectionTitle('Segurança'),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Ph.face, size: 25, color: ink.text),
                title: const Text('Verificação facial'),
                subtitle: Text(
                  usesFace ? 'Activa. A app só abre com o PIN e o teu rosto.' : 'Inactiva. Para a activares, liga a biometria no telemóvel e usa "Mudar PIN".',
                ),
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Ph.timer, size: 25, color: ink.text),
                title: const Text('Bloquear ao sair'),
                trailing: DropdownButton<int>(
                  value: _session.lockAfter.inSeconds,
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('Logo')),
                    DropdownMenuItem(value: 60, child: Text('Após 1 minuto')),
                    DropdownMenuItem(value: 300, child: Text('Após 5 minutos')),
                  ],
                  onChanged: (v) => setState(
                    () => _session.setLockAfter(Duration(seconds: v!)),
                  ),
                ),
              ),
              const Divider(),
              tile(
                Ph.password,
                'Mudar PIN',
                null,
                (_) => context.push('/mudar-pin'),
              ),
              tile(
                Ph.key,
                'Novo código de recuperação',
                'Se perdeste o papel ou alguém o viu',
                (_) => _newCode(),
              ),
              tile(Ph.lock, 'Bloquear agora', null, (_) => _session.lock()),
              const SectionTitle('Alertas'),
              const Divider(),
              tile(
                Ph.bell,
                'Notificações',
                'Prazos, provas em falta e cópias',
                (_) => context.push('/alertas'),
              ),
              const SectionTitle('Cópia de segurança'),
              const Divider(),
              tile(
                Ph.backup,
                'Criar cópia cifrada',
                'Guarda-a fora do telemóvel, por exemplo no Drive',
                _backup,
              ),
              tile(Ph.restore, 'Repor uma cópia', null, (_) => _restore()),
              const SectionTitle('IRPS'),
              const Divider(),
              tile(
                Ph.scales,
                'Parâmetros fiscais',
                'Prazos, isenções e limites para confirmares',
                (_) => context.push('/parametros'),
              ),
              const SectionTitle('Dados'),
              const Divider(),
              tile(Ph.trash, 'Apagar tudo', null, (_) => _wipe()),
              const SizedBox(height: 40),
              Semantics(
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => context.push('/sobre'),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const AppLogo(size: 60),
                        const SizedBox(height: 12),
                        Text('$appName $appVersion', style: text.titleMedium),
                        const Signature(),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SecretDialog extends ConsumerStatefulWidget {
  const _SecretDialog({
    required this.title,
    required this.label,
    required this.body,
    required this.action,
    this.check,
  });
  final String title, label, body, action;
  final String? Function(String)? check;
  @override
  ConsumerState<_SecretDialog> createState() => _SecretDialogState();
}

class _SecretDialogState extends ConsumerState<_SecretDialog> {
  final _c = TextEditingController();
  String? _error;
  bool _hidden = true;
  bool get _isPin => widget.label.startsWith('PIN');
  late final _length = ref.read(vaultProvider).currentPinLength;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ok() {
    final e = _c.text.isEmpty
        ? 'Preenche este campo.'
        : _isPin && _c.text.length != _length
        ? 'O PIN tem $_length dígitos.'
        : widget.check?.call(_c.text);
    e == null ? Navigator.pop(context, _c.text) : setState(() => _error = e);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.body),
        const SizedBox(height: 16),
        TextField(
          controller: _c,
          autofocus: true,
          obscureText: _hidden,
          keyboardType: _isPin ? TextInputType.number : null,
          inputFormatters: _isPin ? Masks.digits(_length) : null,
          onSubmitted: (_) => _ok(),
          decoration: InputDecoration(
            labelText: widget.label,
            errorText: _error,
            suffixIcon: IconButton(
              tooltip: _hidden ? 'Mostrar' : 'Esconder',
              icon: Icon(_hidden ? Ph.eye : Ph.eyeOff),
              onPressed: () => setState(() => _hidden = !_hidden),
            ),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _ok, child: Text(widget.action)),
    ],
  );
}

class ChangePinScreen extends ConsumerStatefulWidget {
  const ChangePinScreen({super.key});
  @override
  ConsumerState<ChangePinScreen> createState() => _ChangePinState();
}

class _ChangePinState extends ConsumerState<ChangePinScreen> {
  String? _current;
  String? _error;

  Future<void> _apply(String next) async {
    final current = _current!;
    final done = await busy(context, 'A mudar o PIN…', () async {
      await ref.read(sessionProvider.notifier).changePin(current, next);
      return true;
    }, onError: pinError);
    if (!mounted) return;
    if (done == true) {
      toast(context, 'PIN mudado.');
      context.pop();
    } else {
      setState(() {
        _current = null;
        _error = 'O PIN não foi mudado. Escreve outra vez o PIN actual.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PinScaffold(
    showMark: false,
    child: _current == null
        ? PinPad(
            key: const ValueKey('actual'),
            length: ref.read(vaultProvider).currentPinLength,
            title: 'Escreve o PIN actual',
            message: _error,
            isError: _error != null,
            onDone: (p) => setState(() => _current = p),
          )
        : NewPinFlow(onPin: _apply),
  );
}

class TaxParamsScreen extends ConsumerWidget {
  const TaxParamsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final params = ref.watch(taxParamsProvider);
    final text = Theme.of(context).textTheme;
    final ink = Tinta.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Parâmetros fiscais')),
      body: Folha(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
          children: [
            Text(
              'Valores recolhidos a 1 de Janeiro de 2027 em fontes secundárias. Confirma-os com a lei publicada e corrige o que for preciso. A app não calcula o imposto a pagar.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 16),
            const Divider(),
            for (final p in params) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.label),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.value.isEmpty ? 'Em branco' : p.value,
                      style: text.titleLarge,
                    ),
                    Text(
                      p.confirmed ? 'Confirmado por ti' : 'Por confirmar',
                      style: text.bodySmall?.copyWith(
                        color: p.confirmed ? ink.stamp : ink.missing,
                      ),
                    ),
                    Text(p.note, style: text.bodySmall),
                  ],
                ),
                trailing: const Icon(Ph.edit),
                onTap: () async {
                  final saved = await showDialog<TaxParam>(
                    context: context,
                    builder: (_) => _ParamDialog(param: p),
                  );
                  if (saved != null) {
                    ref.read(taxParamsProvider.notifier).save(saved);
                  }
                },
              ),
              const Divider(),
            ],
          ],
        ),
      ),
    );
  }
}

class _ParamDialog extends StatefulWidget {
  const _ParamDialog({required this.param});
  final TaxParam param;
  @override
  State<_ParamDialog> createState() => _ParamDialogState();
}

class _ParamDialogState extends State<_ParamDialog> {
  // Valores antigos como "150.000" passam a ter cêntimos, ou a máscara lia-os
  // mal assim que se escrevesse mais um algarismo.
  late final _c = TextEditingController(
    text: _isMoney
        ? switch (Fmt.parse(widget.param.value)) {
            final v? => Fmt.number(v),
            null => '',
          }
        : widget.param.value,
  );
  String? _error;

  bool get _isMoney =>
      widget.param.key == 'exempt' || widget.param.key == 'deductions';

  String? _check(String v) => switch (widget.param.key) {
    'filing' => Masks.dayMonthError(v),
    'unexplained' when (int.tryParse(v) ?? 101) > 100 =>
      'Escreve uma percentagem de 0 a 100.',
    _ => null,
  };
  late bool _confirmed = widget.param.confirmed;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.param.label),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _c,
          keyboardType: TextInputType.number,
          inputFormatters: switch (widget.param.key) {
            'filing' => Masks.dayMonth,
            'unexplained' => Masks.digits(3),
            _ => Masks.money,
          },
          decoration: InputDecoration(
            labelText: 'Valor',
            errorText: _error,
            suffixText: _isMoney
                ? 'Kz'
                : widget.param.key == 'unexplained'
                ? '%'
                : null,
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _confirmed,
          onChanged: (v) => setState(() => _confirmed = v!),
          title: const Text('Confirmei na lei ou com um contabilista'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          final v = _c.text.trim();
          final e = _check(v);
          if (e != null) return setState(() => _error = e);
          Navigator.pop(
            context,
            widget.param.copyWith(value: v, confirmed: _confirmed),
          );
        },
        child: const Text('Guardar'),
      ),
    ],
  );
}

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});
  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _form = GlobalKey<FormState>();
  late final Profile _me = ref.read(profileProvider);
  late final _name = TextEditingController(text: _me.name);
  late final _nif = TextEditingController(text: _me.nif);

  @override
  void dispose() {
    _name.dispose();
    _nif.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    ref
        .read(profileProvider.notifier)
        .save(
          Profile(name: _name.text.trim(), nif: Profile.cleanNif(_nif.text)),
        );
    context.pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('A tua conta')),
    body: Form(
      key: _form,
      child: Folha(
        width: 440,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            ProfileFields(name: _name, nif: _nif, onSubmit: _save),
            const SizedBox(height: 28),
            FilledButton(onPressed: _save, child: const Text('Guardar conta')),
          ],
        ),
      ),
    ),
  );
}
