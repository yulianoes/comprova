import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icons.dart';
import '../core/format.dart';
import '../core/masks.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../data/profile.dart';
import '../domain/irps.dart';
import '../security/crypto.dart';
import '../session.dart';
import 'common.dart';
import 'natures.dart';

/// Tipo real do ficheiro pelos primeiros bytes; a extensão pode enganar.
String? sniffMime(Uint8List b) {
  bool starts(List<int> sig) {
    if (b.length < sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (b[i] != sig[i]) return false;
    }
    return true;
  }

  if (starts([0x25, 0x50, 0x44, 0x46])) return 'application/pdf';
  if (starts([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (starts([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  return null;
}

class EntryForm extends ConsumerStatefulWidget {
  const EntryForm({super.key, this.id});
  final String? id;
  @override
  ConsumerState<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends ConsumerState<EntryForm> {
  static const _maxBytes = 20 * 1024 * 1024;

  final _form = GlobalKey<FormState>();
  late final Entry? _old = widget.id == null
      ? null
      : ref.read(entriesProvider).firstWhere((e) => e.id == widget.id);

  late Nature _nature = _old?.nature ?? Nature.salario;
  late DateTime _date = _old?.date ?? DateUtils.dateOnly(DateTime.now());
  late final List<Attachment> _kept = [...?_old?.attachments];
  final List<DraftAttachment> _drafts = [];

  TextEditingController _c(String? v) => TextEditingController(text: v ?? '');
  String? _n(int? v) => v == null ? null : Fmt.number(v);
  late final _amount = _c(_n(_old?.amount));
  late final _reason = _c(_old?.reason);
  late final _who = _c(_old?.counterparty);
  late final _nif = _c(_old?.nif);
  late final _bank = _c(_old?.bank);
  late final _reference = _c(_old?.reference);
  late final _gross = _c(_n(_old?.gross));
  late final _withheld = _c(_n(_old?.withheld));
  late final _all = [
    _amount, _reason, _who, _nif, _bank, _reference, _gross, _withheld, //
  ];

  bool _dirty = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final c in _all) {
      c.addListener(_touch);
    }
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  void _touch() => setState(() => _dirty = true);

  Iterable<DocKind> get _kinds => [
    for (final a in _kept) a.kind,
    for (final d in _drafts) d.kind,
  ];

  Entry _current() => Entry(
    id: _old?.id ?? Crypto.newId(),
    nature: _nature,
    amount: Fmt.parse(_amount.text) ?? 0,
    date: _date,
    reason: _reason.text.trim(),
    counterparty: _who.text.trim(),
    nif: _nif.text.trim(),
    bank: _bank.text.trim(),
    reference: _reference.text.trim(),
    gross: _nature.hasTax ? Fmt.parse(_gross.text) : null,
    withheld: _nature.hasTax ? Fmt.parse(_withheld.text) : null,
    attachments: _kept,
  );

  /// Propõe o primeiro documento que ainda falta.
  DocKind _suggestKind() {
    final have = _kinds.toSet();
    for (final p in _nature.proofs) {
      if (!p.anyOf.any(have.contains)) return p.anyOf.first;
    }
    return DocKind.outro;
  }

  Future<void> _photo(ImageSource source) async {
    final session = ref.read(sessionProvider.notifier);
    try {
      final x = await session.external(
        () => ImagePicker().pickImage(
          source: source,
          maxWidth: 2200,
          maxHeight: 2200,
          imageQuality: 82,
          requestFullMetadata: false,
        ),
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      // O selector deixa uma cópia em claro na pasta temporária.
      await File(x.path).delete().catchError((_) => File(x.path));
      // O nome que o sistema dá às fotografias não diz nada a ninguém.
      _add('Fotografia de ${Fmt.date(DateTime.now())}', bytes);
    } on PlatformException {
      if (mounted) {
        toast(
          context,
          'Sem acesso à câmara ou às fotografias. Autoriza nas Definições do telemóvel.',
        );
      }
    }
  }

  Future<void> _file() async {
    try {
      final f = await ref
          .read(sessionProvider.notifier)
          .external(
            () => FilePicker.pickFile(
              type: FileType.custom,
              allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
            ),
          );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      await FilePicker.clearTemporaryFiles();
      _add(f.name, bytes);
    } on PlatformException {
      if (mounted) toast(context, 'Não foi possível ler esse ficheiro.');
    }
  }

  void _add(String name, Uint8List bytes) {
    if (!mounted) return;
    final mime = sniffMime(bytes);
    if (mime == null) {
      return toast(context, 'Só são aceites PDF, JPG e PNG.');
    }
    if (bytes.length > _maxBytes) {
      return toast(context, 'O ficheiro tem mais de 20 MB.');
    }
    setState(() {
      _dirty = true;
      _drafts.add(
        DraftAttachment(
          kind: _suggestKind(),
          name: name,
          mime: mime,
          bytes: bytes,
        ),
      );
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_form.currentState!.validate()) {
      return toast(context, 'Há campos por corrigir.');
    }
    setState(() => _saving = true);
    try {
      await ref.read(entriesProvider.notifier).save(_current(), _drafts);
      if (!mounted) return;
      setState(() => _dirty = false);
      context.pop();
    } on Object {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, 'O registo não foi guardado. Verifica o espaço livre.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ink = Tinta.of(context);
    final income = _nature.direction == Direction.entrada;
    final missing = missingProof(_current(), _kinds);

    String? money(String? v, {bool required = false}) {
      if (v == null || v.trim().isEmpty) {
        return required ? 'Escreve o valor.' : null;
      }
      return Fmt.parse(v) == null ? 'Escreve assim: 150.000,00' : null;
    }

    Widget input(
      TextEditingController c,
      String label, {
      TextInputType? type,
      String? Function(String?)? validator,
      String? suffix,
      String? helper,
      List<TextInputFormatter>? mask,
    }) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: TextFormField(
        controller: c,
        keyboardType: type,
        textCapitalization: TextCapitalization.sentences,
        validator: validator,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        inputFormatters: mask ?? Masks.text(120),
        decoration: InputDecoration(
          labelText: label,
          suffixText: suffix,
          helperText: helper,
          helperMaxLines: 2,
        ),
      ),
    );
    const number = TextInputType.number;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await confirm(
          context,
          title: 'Sair sem guardar?',
          body: 'As alterações e os documentos novos perdem-se.',
          action: 'Sair sem guardar',
        );
        if (leave && context.mounted) {
          setState(() => _dirty = false);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.pop();
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_old == null ? 'Novo registo' : 'Editar registo'),
        ),
        bottomNavigationBar: SafeArea(
          child: Folha(
            fit: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (missing.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Podes guardar já. Falta: ${missing.join(', ').toLowerCase()}',
                        style: text.bodySmall?.copyWith(color: ink.missing),
                      ),
                    ),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'A guardar…' : 'Guardar registo'),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: Form(
          key: _form,
          child: Folha(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<Direction>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: Direction.entrada,
                        label: Text('Recebi'),
                      ),
                      ButtonSegment(
                        value: Direction.saida,
                        label: Text('Paguei'),
                      ),
                    ],
                    selected: {_nature.direction},
                    onSelectionChanged: (s) => setState(() {
                      _dirty = true;
                      _nature = s.single == Direction.entrada
                          ? Nature.salario
                          : Nature.educacao;
                    }),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    income
                        ? 'Quanto recebeste, em kwanzas?'
                        : 'Quanto pagaste, em kwanzas?',
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(color: ink.muted),
                  ),
                  TextFormField(
                    key: const Key('valor'),
                    controller: _amount,
                    keyboardType: number,
                    textAlign: TextAlign.center,
                    style: text.displaySmall?.copyWith(fontFeatures: tabular),
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (v) => money(v, required: true),
                    inputFormatters: Masks.money,
                    decoration: InputDecoration(
                      filled: false,
                      hintText: '0,00',
                      hintStyle: TextStyle(color: ink.muted),
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                  const SectionTitle('Documentos'),
                  for (final (i, a) in _kept.indexed)
                    _DocRow(
                      name: a.name,
                      kind: a.kind,
                      isPdf: a.isPdf,
                      onKind: (k) => setState(() {
                        _dirty = true;
                        _kept[i] = Attachment.fromMap({
                          ...a.toMap(),
                          'kind': k.name,
                        });
                      }),
                      onRemove: () => setState(() {
                        _dirty = true;
                        _kept.removeAt(i);
                      }),
                    ),
                  for (final (i, d) in _drafts.indexed)
                    _DocRow(
                      name: d.name,
                      kind: d.kind,
                      isPdf: d.isPdf,
                      preview: d.isPdf ? null : d.bytes,
                      onKind: (k) => setState(() => _drafts[i] = d.withKind(k)),
                      onRemove: () => setState(() => _drafts.removeAt(i)),
                    ),
                  Material(
                    color: ink.wash,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _photo(ImageSource.camera),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Column(
                          children: [
                            Icon(Ph.camera, size: 32, color: ink.stamp),
                            const SizedBox(height: 8),
                            Text(
                              'Fotografar ${_suggestKind().label.toLowerCase()}',
                              textAlign: TextAlign.center,
                              style: text.labelLarge?.copyWith(
                                color: ink.stamp,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => _photo(ImageSource.gallery),
                          child: const Text('Da galeria'),
                        ),
                      ),
                      Expanded(
                        child: TextButton(
                          onPressed: _file,
                          child: const Text('PDF ou ficheiro'),
                        ),
                      ),
                    ],
                  ),
                  const SectionTitle('Movimento'),
                  input(
                    _reason,
                    'Motivo',
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Escreve o motivo.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(2015),
                        lastDate: DateUtils.dateOnly(
                          DateTime.now().isAfter(_date)
                              ? DateTime.now()
                              : _date,
                        ),
                      );
                      if (d != null) {
                        setState(() {
                          _dirty = true;
                          _date = d;
                        });
                      }
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Data do movimento',
                        suffixIcon: Icon(Ph.calendar),
                      ),
                      child: Text(Fmt.date(_date), style: text.bodyLarge),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Semantics(
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final n = await pickNature(context, _nature);
                        if (n != null) {
                          setState(() {
                            _dirty = true;
                            _nature = n;
                          });
                        }
                      },
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: income
                              ? 'De onde veio o dinheiro'
                              : 'Para que foi o dinheiro',
                          helperText: _nature.hint,
                          prefixIcon: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Icon(
                              _nature.icon,
                              size: 23,
                              color: ink.text,
                            ),
                          ),
                          suffixIcon: const Icon(Ph.down),
                        ),
                        child: Text(_nature.label, style: text.bodyLarge),
                      ),
                    ),
                  ),
                  input(_who, income ? 'Quem pagou' : 'Quem recebeu'),
                  const SizedBox(height: 10),
                  Theme(
                    data: Theme.of(context)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.zero,
                      maintainState: true,
                      initiallyExpanded: [
                        _old?.gross, _old?.withheld, //
                      ].any((v) => v != null),
                      title: const Text('Mais detalhes'),
                      subtitle: Text(
                        _nature.hasTax
                            ? 'Valor bruto, imposto retido e dados bancários'
                            : 'Banco, referência e NIF',
                      ),
                      children: [
                        if (_nature.hasTax) ...[
                          input(
                            _gross,
                            'Valor bruto',
                            type: number,
                            suffix: 'Kz',
                            mask: Masks.money,
                            validator: (v) {
                              final gross = Fmt.parse(v ?? '');
                              final net = Fmt.parse(_amount.text);
                              return money(v) ??
                                  (gross != null && net != null && gross < net
                                      ? 'O bruto não pode ser menor do que o recebido.'
                                      : null);
                            },
                          ),
                          input(
                            _withheld,
                            'Imposto retido',
                            type: number,
                            suffix: 'Kz',
                            mask: Masks.money,
                            validator: (v) {
                              final tax = Fmt.parse(v ?? '');
                              final gross = Fmt.parse(_gross.text);
                              return money(v) ??
                                  (tax != null && gross != null && tax >= gross
                                      ? 'O imposto tem de ser menor do que o bruto.'
                                      : null);
                            },
                          ),
                        ],
                        input(_bank, 'Banco'),
                        input(
                          _reference,
                          'Referência da operação',
                          mask: Masks.reference,
                        ),
                        input(
                          _nif,
                          'NIF da outra parte',
                          mask: Masks.nif,
                          validator: Profile.nifError,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DocRow extends StatelessWidget {
  const _DocRow({
    required this.name,
    required this.kind,
    required this.isPdf,
    required this.onKind,
    required this.onRemove,
    this.preview,
  });
  final String name;
  final DocKind kind;
  final bool isPdf;
  final Uint8List? preview;
  final ValueChanged<DocKind> onKind;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        SizedBox(
          width: 48,
          height: 56,
          child: preview == null
              ? Center(
                  child: Icon(
                    kind.icon,
                    size: 26,
                    color: Tinta.of(context).text,
                  ),
                )
              : Image.memory(preview!, fit: BoxFit.cover, cacheWidth: 150),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButtonFormField<DocKind>(
            initialValue: kind,
            isExpanded: true,
            decoration: InputDecoration(labelText: name),
            items: [
              for (final k in DocKind.values)
                DropdownMenuItem(value: k, child: Text(k.label)),
            ],
            onChanged: (k) => onKind(k!),
          ),
        ),
        IconButton(
          tooltip: 'Tirar documento',
          icon: const Icon(Ph.close),
          onPressed: onRemove,
        ),
      ],
    ),
  );
}
