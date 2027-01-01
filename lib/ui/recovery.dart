import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/masks.dart';
import '../core/theme.dart';
import '../security/vault.dart';
import '../session.dart';
import 'common.dart';
import 'lock.dart';

/// Mostra o código uma única vez e confirma que foi mesmo anotado.
class RecoveryCodeScreen extends ConsumerStatefulWidget {
  const RecoveryCodeScreen({super.key});
  @override
  ConsumerState<RecoveryCodeScreen> createState() => _RecoveryCodeState();
}

class _RecoveryCodeState extends ConsumerState<RecoveryCodeScreen> {
  final _check = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _check.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = ref.watch(sessionProvider).recoveryToShow;
    if (code == null) return const Scaffold();
    final groups = code.split('-');
    final text = Theme.of(context).textTheme;
    final ink = Tinta.of(context);
    return Scaffold(
      body: SafeArea(
        child: Folha(
          width: 440,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 16),
              Text('Anota o código de recuperação', style: text.headlineMedium),
              const SizedBox(height: 12),
              Text(
                'É a única forma de entrar se te esqueceres do PIN ou mudares de telemóvel. Não o podemos recuperar por ti. Escreve-o em papel e guarda-o fora do telemóvel.',
                style: text.bodyLarge,
              ),
              const SizedBox(height: 24),
              ReceiptSheet(
                child: GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 2.2,
                  children: [
                    for (final g in groups)
                      Center(
                        child: Text(
                          g,
                          style: TextStyle(
                            fontFamily: narrow,
                            fontWeight: FontWeight.w700,
                            fontSize: 26,
                            letterSpacing: 3,
                            color: ink.text,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _check,
                inputFormatters: Masks.recoveryTail,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Escreve os últimos 4 caracteres',
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (Vault.normalizeRecovery(_check.text) == groups.last) {
                    ref.read(sessionProvider.notifier).recoverySaved();
                  } else {
                    setState(
                      () =>
                          _error = 'Não coincide com o último grupo do código.',
                    );
                  }
                },
                child: const Text('Já anotei o código'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RecoverScreen extends ConsumerStatefulWidget {
  const RecoverScreen({super.key});
  @override
  ConsumerState<RecoverScreen> createState() => _RecoverScreenState();
}

class _RecoverScreenState extends ConsumerState<RecoverScreen> {
  final _code = TextEditingController();
  Uint8List? _key;
  String? _pin;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final key = await ref
          .read(sessionProvider.notifier)
          .checkRecovery(_code.text);
      if (mounted) setState(() => _key = key);
    } on WrongRecoveryCode {
      if (mounted) {
        setState(
          () => _error = 'Código errado. Confirma os 6 grupos de 4 caracteres.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _wipe() async {
    final sure = await confirm(
      context,
      title: 'Apagar tudo?',
      body: 'Sem o PIN e sem o código, os dados não podem ser abertos. Isto apaga todos os registos e documentos deste telemóvel, sem volta.',
      action: 'Apagar tudo',
    );
    if (sure) await ref.read(sessionProvider.notifier).wipe();
  }

  @override
  Widget build(BuildContext context) {
    final key = _key;
    final pin = _pin;
    if (key != null) {
      return PinScaffold(
        child: pin == null
            ? NewPinFlow(
                intro: 'O código está certo. Escolhe um PIN novo.',
                onPin: (p) => setState(() => _pin = p),
              )
            : FaceStep(
                onReady: (face) => ref
                    .read(sessionProvider.notifier)
                    .recover(key, pin, face: face),
              ),
      );
    }
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(),
      body: Folha(
        width: 440,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('Código de recuperação', style: text.headlineMedium),
            const SizedBox(height: 12),
            Text(
              'Escreve os 24 caracteres que anotaste. Depois escolhes um PIN novo e recebes um código novo.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _code,
              inputFormatters: Masks.recovery,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Código',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _verify,
              child: Text(_busy ? 'A verificar…' : 'Verificar código'),
            ),
            const SizedBox(height: 40),
            TextButton(
              onPressed: _busy ? null : _wipe,
              child: const Text('Não tenho o código, apagar tudo'),
            ),
          ],
        ),
      ),
    );
  }
}
