import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icons.dart';
import '../core/masks.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../session.dart';
import 'brand.dart';
import 'illustrations.dart';
import 'lock.dart';

enum _Step { welcome, account, pin, face }

/// Criação da conta: boas-vindas, dados, PIN e rosto. Nada é gravado até ao
/// último passo, por isso sair a meio não deixa restos.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingState();
}

class _OnboardingState extends ConsumerState<OnboardingScreen> {
  _Step _step = _Step.welcome;
  Profile _profile = const Profile();
  String? _pin;

  void _go(_Step s) {
    FocusScope.of(context).unfocus();
    setState(() => _step = s);
  }

  void _back() {
    if (_step == _Step.face) _pin = null;
    _go(_Step.values[_step.index - 1]);
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_step) {
      _Step.welcome => _Welcome(onStart: () => _go(_Step.account)),
      _Step.account => _Account(
        initial: _profile,
        onDone: (p) {
          _profile = p;
          _go(_Step.pin);
        },
      ),
      _Step.pin => _Centered(
        child: NewPinFlow(
          onPin: (p) {
            _pin = p;
            _go(_Step.face);
          },
        ),
      ),
      _Step.face => _Centered(
        child: FaceStep(
          onReady: (face) => ref
              .read(sessionProvider.notifier)
              .setup(_profile, _pin!, face: face),
        ),
      ),
    };
    final first = _step == _Step.welcome;
    return PopScope(
      canPop: first,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: first
            ? null
            : AppBar(
                leading: IconButton(
                  tooltip: 'Voltar',
                  icon: const Icon(Ph.back),
                  onPressed: _back,
                ),
                title: _Progress(step: _step.index, of: 3),
                actions: const [SizedBox(width: 56)],
              ),
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            child: KeyedSubtree(key: ValueKey(_step), child: body),
          ),
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.step, required this.of});
  final int step;
  final int of;
  @override
  Widget build(BuildContext context) {
    final ink = Tinta.of(context);
    return Semantics(
      label: 'Passo $step de $of',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= of; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: i <= step ? ink.stamp : ink.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: child,
      ),
    ),
  );
}

/// Conteúdo que rola, com a acção principal sempre ao alcance do polegar.
class _WithAction extends StatelessWidget {
  const _WithAction({
    required this.children,
    required this.action,
    required this.onAction,
    this.center = false,
    this.footer,
  });
  final List<Widget> children;
  final String action;
  final VoidCallback onAction;
  final bool center;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (_, box) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (box.maxHeight - 32).clamp(0, double.infinity),
                    minWidth: double.infinity,
                  ),
                  child: Column(
                    mainAxisAlignment: center
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.start,
                    crossAxisAlignment: center
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: children,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: onAction, child: Text(action)),
            ),
          ),
          if (footer != null)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: footer),
        ],
      ),
    ),
  );
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onStart});
  final VoidCallback onStart;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _WithAction(
      center: true,
      action: 'Criar conta',
      footer: const Signature(),
      onAction: onStart,
      children: [
        const Wordmark(),
        const SizedBox(height: 32),
        const StampedReceipt(),
        const SizedBox(height: 36),
        Text(
          'O teu dinheiro,\nbem explicado',
          textAlign: TextAlign.center,
          style: text.displaySmall,
        ),
        const SizedBox(height: 14),
        Text(
          'Guarda os comprovativos e chega ao IRPS com tudo em ordem. Sem internet e só no teu telemóvel.',
          textAlign: TextAlign.center,
          style: text.bodyLarge?.copyWith(color: Tinta.of(context).muted),
        ),
      ],
    );
  }
}

class _Account extends StatefulWidget {
  const _Account({required this.initial, required this.onDone});
  final Profile initial;
  final ValueChanged<Profile> onDone;
  @override
  State<_Account> createState() => _AccountState();
}

class _AccountState extends State<_Account> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial.name);
  late final _nif = TextEditingController(text: widget.initial.nif);

  @override
  void dispose() {
    _name.dispose();
    _nif.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    widget.onDone(
      Profile(name: _name.text.trim(), nif: Profile.cleanNif(_nif.text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Form(
      key: _form,
      child: _WithAction(
        action: 'Continuar',
        onAction: _submit,
        children: [
          Text('Cria a tua conta', style: text.headlineMedium),
          const SizedBox(height: 10),
          Text(
            'Estes dados ficam cifrados no telemóvel e aparecem no dossiê para o contabilista.',
            style: text.bodyLarge?.copyWith(color: Tinta.of(context).muted),
          ),
          const SizedBox(height: 32),
          ProfileFields(name: _name, nif: _nif, onSubmit: _submit),
        ],
      ),
    );
  }
}

class ProfileFields extends StatelessWidget {
  const ProfileFields({
    super.key,
    required this.name,
    required this.nif,
    required this.onSubmit,
  });
  final TextEditingController name, nif;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => AutofillGroup(
    child: Column(
      children: [
        TextFormField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          inputFormatters: Masks.personName,
          validator: Profile.nameError,
          // O erro sai assim que o valor fica certo.
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          decoration: const InputDecoration(labelText: 'Nome completo'),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: nif,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => onSubmit(),
          inputFormatters: Masks.nif,
          validator: Profile.nifError,
          // O erro sai assim que o valor fica certo.
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          decoration: const InputDecoration(
            labelText: 'NIF (opcional)',
            helperText: 'Para pessoas singulares, é o número do BI.',
          ),
        ),
      ],
    ),
  );
}
