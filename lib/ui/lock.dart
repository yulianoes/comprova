import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icons.dart';
import '../core/theme.dart';
import '../security/secret_store.dart';
import '../security/vault.dart';
import '../session.dart';
import 'brand.dart';
import 'illustrations.dart';

/// Teclado do PIN. Chama [onDone] e limpa-se; quem usa decide o passo.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.title,
    required this.onDone,
    this.message,
    this.isError = false,
    this.enabled = true,
    this.footer,
    this.length = pinLength,
  });

  final String title;
  final String? message;
  final bool isError;
  final bool enabled;
  final ValueChanged<String> onDone;
  final Widget? footer;
  final int length;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _pin = '';
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void didUpdateWidget(PinPad old) {
    super.didUpdateWidget(old);
    final failed =
        widget.isError && (!old.isError || widget.message != old.message);
    if (failed) {
      HapticFeedback.heavyImpact();
      if (!MediaQuery.disableAnimationsOf(context)) _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _tap(String d) {
    if (!widget.enabled || _pin.length == widget.length) return;
    HapticFeedback.selectionClick();
    setState(() => _pin += d);
    if (_pin.length == widget.length) {
      final done = _pin;
      // Deixa ver o último ponto preenchido antes de avançar.
      Future.delayed(const Duration(milliseconds: 140), () {
        if (!mounted) return;
        setState(() => _pin = '');
        widget.onDone(done);
      });
    }
  }

  void _back() {
    if (_pin.isNotEmpty) {
      setState(() => _pin = _pin.substring(0, _pin.length - 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ink = Tinta.of(context);
    final text = Theme.of(context).textTheme;
    Widget key(
      Widget child,
      VoidCallback? onTap,
      String label, {
      bool filled = true,
    }) => Padding(
      padding: const EdgeInsets.all(7),
      child: Center(
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Material(
            color: filled ? ink.sheet : Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox.square(
                dimension: 74,
                child: Center(child: child),
              ),
            ),
          ),
        ),
      ),
    );
    Widget digit(String d) => key(
      // O tamanho da tecla é fixo, por isso o algarismo não cresce com o texto.
      Text(
        d,
        textScaler: TextScaler.noScaling,
        style: text.headlineMedium?.copyWith(
          fontWeight: FontWeight.w500,
          color: widget.enabled ? ink.text : ink.muted,
        ),
      ),
      () => _tap(d),
      d,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.title,
          style: text.headlineMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Semantics(
            liveRegion: true,
            child: Text(
              widget.message ?? '',
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(
                color: widget.isError ? ink.missing : ink.muted,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        AnimatedBuilder(
          animation: _shake,
          builder: (_, child) => Transform.translate(
            offset: Offset(
              math.sin(_shake.value * math.pi * 5) * 9 * (1 - _shake.value),
              0,
            ),
            child: child,
          ),
          child: Semantics(
            label: '${_pin.length} de $widget.length dígitos',
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < widget.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: 12,
                    height: 12,
                    margin: EdgeInsets.only(
                      left: i == widget.length ~/ 2 ? 20 : 6,
                      right: 6,
                    ),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _pin.length ? ink.stamp : ink.line,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 32),
        Table(
          children: [
            for (final row in const ['123', '456', '789'])
              TableRow(children: [for (final d in row.split('')) digit(d)]),
            TableRow(
              children: [
                const SizedBox(),
                digit('0'),
                key(
                  Icon(
                    Ph.backspace,
                    size: 24,
                    color: _pin.isEmpty ? ink.line : ink.text,
                  ),
                  _pin.isEmpty ? null : _back,
                  'Apagar',
                  filled: false,
                ),
              ],
            ),
          ],
        ),
        ?widget.footer,
      ],
    );
  }
}

class PinScaffold extends StatelessWidget {
  const PinScaffold({super.key, required this.child, this.showMark = true});
  final Widget child;
  final bool showMark;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: showMark ? null : AppBar(),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Column(
              children: [
                if (showMark) ...[
                  const Wordmark(logo: 56),
                  const SizedBox(height: 28),
                ],
                child,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Criar e confirmar um PIN. Usado no registo, recuperação e mudança.
class NewPinFlow extends StatefulWidget {
  const NewPinFlow({super.key, required this.onPin, this.intro});
  final ValueChanged<String> onPin;
  final String? intro;
  @override
  State<NewPinFlow> createState() => _NewPinFlowState();
}

class _NewPinFlowState extends State<NewPinFlow> {
  String? _first;
  String? _error;

  void _done(String pin) {
    final first = _first;
    if (first == null) {
      final weak = weakPinReason(pin);
      setState(() {
        _error = weak;
        if (weak == null) _first = pin;
      });
    } else if (first == pin) {
      widget.onPin(pin);
    } else {
      setState(() {
        _first = null;
        _error = 'Os dois PIN não são iguais. Começa de novo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PinPad(
    title: _first == null ? 'Cria o teu PIN' : 'Repete o PIN',
    message:
        _error ??
        (_first == null
            ? widget.intro ?? 'São $pinLength dígitos.'
            : 'Para termos a certeza de que é este.'),
    isError: _error != null,
    onDone: _done,
  );
}

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});
  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String? _message;
  bool _error = false;
  bool _busy = false;
  DateTime? _until;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refreshLock();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refreshLock() async {
    final until = await ref.read(vaultProvider).lockedUntil();
    if (!mounted) return;
    setState(() => _until = until);
    _timer?.cancel();
    if (until != null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (DateTime.now().isAfter(until)) {
          t.cancel();
          setState(() {
            _until = null;
            _message = null;
            _error = false;
          });
        } else {
          setState(() {});
        }
      });
    }
  }

  Future<void> _unlock(String pin) async {
    setState(() {
      _busy = true;
      _error = false;
      _message = 'A verificar…';
    });
    String? message;
    try {
      await ref.read(sessionProvider.notifier).unlock(pin);
      return;
    } on WrongPin catch (e) {
      final left = Vault.freeAttempts - e.failures;
      message = left >= 1
          ? 'PIN errado. Podes tentar mais ${left + 1} vezes antes de uma pausa.'
          : 'PIN errado. A próxima falha obriga a esperar.';
    } on FaceCancelled {
      message = 'Falta a verificação facial. Volta a escrever o PIN.';
    } on FaceSecretLost {
      message = 'O rosto registado neste telemóvel mudou. Usa o código de recuperação.';
    } on TooManyAttempts {
      // A contagem é mostrada por _refreshLock.
    } on Object {
      message =
          'Não foi possível abrir os dados. Reinicia a app e tenta outra vez.';
    }
    await _refreshLock();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = true;
      _message = message;
    });
  }

  String get _wait {
    final s = _until!.difference(DateTime.now()).inSeconds + 1;
    final time = s < 60 ? '$s s' : '${s ~/ 60} min ${s % 60} s';
    return 'Demasiadas tentativas. Espera $time.';
  }

  @override
  Widget build(BuildContext context) {
    // Durante a saída para outra fase o cofre pode já não existir.
    final face =
        ref.watch(sessionProvider).phase == Phase.locked &&
        ref.watch(vaultProvider).usesFace;
    return PinScaffold(
      child: PinPad(
        length: ref.watch(vaultProvider).currentPinLength,
        title: 'Escreve o teu PIN',
        message: _until != null
            ? _wait
            : _message ?? (face ? 'Depois confirmamos o teu rosto.' : null),
        isError: _until != null || _error,
        enabled: !_busy && _until == null,
        onDone: _unlock,
        footer: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            children: [
              TextButton(
                onPressed: _busy ? null : () => context.push('/recuperar'),
                child: const Text('Esqueci-me do PIN'),
              ),
              const Signature(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Segundo factor. Só é dispensado quando o aparelho não tem biometria.
class FaceStep extends ConsumerStatefulWidget {
  const FaceStep({super.key, required this.onReady});
  final Future<void> Function(bool face) onReady;
  @override
  ConsumerState<FaceStep> createState() => _FaceStepState();
}

class _FaceStepState extends ConsumerState<FaceStep> {
  bool? _available;
  FaceState _face = FaceState.idle;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final ok = await ref.read(secretStoreProvider).faceAvailable();
    if (mounted) setState(() => _available = ok);
  }

  Future<void> _go(bool face) async {
    setState(() {
      _busy = true;
      _error = null;
      _face = face ? FaceState.scanning : FaceState.idle;
    });
    try {
      if (face) {
        final session = ref.read(sessionProvider.notifier);
        final ok = await session.external(
          ref.read(secretStoreProvider).confirmFace,
        );
        if (!mounted) return;
        if (!ok) {
          setState(
            () => _error = 'O rosto não foi confirmado. Tenta outra vez.',
          );
          return;
        }
        HapticFeedback.mediumImpact();
        setState(() => _face = FaceState.done);
      }
      await widget.onReady(face);
    } on Object {
      if (mounted) {
        setState(() => _error = 'Não foi possível guardar. Tenta outra vez.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (_face != FaceState.done || _error != null) _face = FaceState.idle;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ink = Tinta.of(context);
    final available = _available;
    if (available == null) return const SizedBox(height: 320);
    return Column(
      children: [
        FaceFrame(state: _face),
        const SizedBox(height: 40),
        Text(
          available ? 'Regista o teu rosto' : 'Sem verificação facial',
          textAlign: TextAlign.center,
          style: text.headlineMedium,
        ),
        const SizedBox(height: 10),
        Text(
          available
              ? 'Para abrir a app vais precisar do PIN e do teu rosto. É o telemóvel que o verifica: a tua imagem nunca chega à app.'
              : 'Não há Face ID nem Touch ID activo neste aparelho. Activa-o nas Definições e volta aqui, ou continua só com o PIN, que é menos seguro.',
          textAlign: TextAlign.center,
          style: text.bodyLarge?.copyWith(color: ink.muted),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 24),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: ink.missing),
            ),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _busy
                ? null
                : available
                ? () => _go(true)
                : _check,
            child: Text(switch (_face) {
              FaceState.scanning => 'A verificar…',
              FaceState.done => 'Rosto confirmado',
              _ when available => 'Verificar o meu rosto',
              _ => 'Verificar outra vez',
            }),
          ),
        ),
        if (!available)
          TextButton(
            onPressed: _busy ? null : () => _go(false),
            child: const Text('Continuar só com o PIN'),
          ),
      ],
    );
  }
}
