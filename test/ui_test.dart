import 'dart:io';
import 'dart:ui' as ui;

import 'package:comprovativos/alerts.dart';
import 'package:comprovativos/app.dart';
import 'package:comprovativos/appearance.dart';
import 'package:comprovativos/core/theme.dart';
import 'package:comprovativos/data/dossier.dart';
import 'package:comprovativos/data/models.dart';
import 'package:comprovativos/data/profile.dart';
import 'package:comprovativos/session.dart';
import 'package:comprovativos/ui/entry_form.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const pin = '482059';
final shots = Platform.environment['SHOTS'];

Future<void> loadFonts() async {
  for (final (family, files) in [
    ('Archivo', ['400Regular', '500Medium', '600SemiBold', '700Bold']),
    ('ArchivoNarrow', ['600SemiBold', '700Bold']),
  ]) {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(rootBundle.load('assets/fonts/${family}_$f.ttf'));
    }
    await l.load();
  }
  for (final (family, file) in [
    ('Phosphor', 'Phosphor'),
    ('PhosphorFill', 'Phosphor-Fill'),
  ]) {
    final l = FontLoader(family)
      ..addFont(rootBundle.load('assets/fonts/$file.ttf'));
    await l.load();
  }
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')
      ..addFont(icons.readAsBytes().then(ByteData.sublistView));
    await l.load();
  }
}

/// Deixa correr isolates e ficheiros, que o relógio falso dos testes não vê.
Future<void> settle(WidgetTester t, [int ms = 900]) async {
  for (var i = 0; i < ms ~/ 30; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump();
  }
  await t.pumpAndSettle();
}

Future<void> shot(WidgetTester t, String name) async {
  if (shots == null) return;
  // As imagens só são descodificadas fora do relógio falso.
  await t.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await t.pumpAndSettle();
  await t.runAsync(() async {
    final b = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('shot')),
    );
    final img = await b.toImage(pixelRatio: 2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> type(WidgetTester t, String pin) async {
  for (final d in pin.split('')) {
    await t.tap(find.text(d).last);
    await t.pump(const Duration(milliseconds: 20));
  }
  await t.pump(const Duration(milliseconds: 200));
}

void main() {
  late Directory dir;
  late FakeStore store;
  late FakeSink sink;
  late ProviderContainer box;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ui');
    store = FakeStore();
    sink = FakeSink();
    box = ProviderContainer(
      overrides: [
        rootDirProvider.overrideWithValue(dir),
        secretStoreProvider.overrideWithValue(store),
        alertSinkProvider.overrideWithValue(sink),
      ],
    );
  });
  tearDown(() {
    box.dispose();
    dir.deleteSync(recursive: true);
  });

  Future<void> start(
    WidgetTester t, {
    Size size = const Size(390, 844),
    bool dark = false,
  }) async {
    await t.runAsync(loadFonts);
    t.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    t.platformDispatcher.platformBrightnessTestValue = dark
        ? Brightness.dark
        : Brightness.light;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(
      RepaintBoundary(
        key: const Key('shot'),
        child: UncontrolledProviderScope(
          container: box,
          child: const ComprovaApp(),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> seed(WidgetTester t) => t.runAsync(() async {
    await box
        .read(sessionProvider.notifier)
        .setup(
          const Profile(name: 'Maria Exemplo', nif: '001234567LA012'),
          pin,
          face: true,
        );
    box.read(sessionProvider.notifier).recoverySaved();
    final list = box.read(entriesProvider.notifier);
    DraftAttachment doc(DocKind k) => DraftAttachment(
      kind: k,
      name: '${k.name}.jpg',
      mime: 'image/jpeg',
      bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, ...List.filled(184000, 7)]),
    );
    Future<void> add(
      String id,
      Nature n,
      int kz,
      DateTime d,
      String why,
      String who,
      List<DocKind> docs, {
      int? gross,
      int? tax, //
    }) => list.save(
      Entry(
        id: id,
        nature: n,
        amount: kz * 100,
        date: d,
        reason: why,
        counterparty: who,
        bank: 'Banco Exemplo',
        reference: '000123987',
        gross: gross == null ? null : gross * 100,
        withheld: tax == null ? null : tax * 100, //
      ),
      [for (final k in docs) doc(k)],
    );
    await add(
      '1',
      Nature.salario,
      412500,
      DateTime(2027, 1, 29),
      'Salário de Janeiro',
      'Entidade Exemplo',
      [DocKind.comprovativo, DocKind.reciboVencimento],
      gross: 480000,
      tax: 53100,
    );
    await add(
      '2',
      Nature.servicos,
      180000,
      DateTime(2027, 1, 22),
      'Website para loja',
      'Loja Modelo, Lda.',
      [DocKind.comprovativo],
    );
    await add(
      '3',
      Nature.apoioFamiliar,
      60000,
      DateTime(2027, 1, 15),
      'Ajuda para a mudança',
      'Tio Manuel',
      [DocKind.comprovativo],
    );
    await add(
      '4',
      Nature.educacao,
      95000,
      DateTime(2027, 1, 11),
      'Propina do colégio',
      'Colégio Modelo',
      [DocKind.facturaElectronica],
    );
    await add(
      '5',
      Nature.saude,
      22500,
      DateTime(2027, 1, 8),
      'Consulta',
      'Clínica Modelo',
      [DocKind.comprovativo],
    );
    await add(
      '6',
      Nature.porExplicar,
      35000,
      DateTime(2027, 2, 3),
      'Transferência recebida',
      '',
      [],
    );
  });

  void go(String path) => box.read(routerProvider).go(path);

  testWidgets('primeira utilização até guardar um registo', (t) async {
    await start(t);
    await shot(t, '00_boas_vindas');
    await t.tap(find.text('Criar conta'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continuar'));
    await t.pumpAndSettle();
    expect(find.text('Escreve o teu nome.'), findsOneWidget);
    await t.enterText(
      find.widgetWithText(TextFormField, 'Nome completo'),
      'Maria Exemplo',
    );
    await t.enterText(
      find.widgetWithText(TextFormField, 'NIF (opcional)'),
      '123',
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Continuar'));
    await t.pumpAndSettle();
    expect(find.textContaining('Confirma o NIF'), findsOneWidget);
    await t.enterText(
      find.widgetWithText(TextFormField, 'NIF (opcional)'),
      '001234567la012',
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Confirma o NIF'), findsNothing);
    await shot(t, '00b_conta');
    await t.tap(find.text('Continuar'));
    await t.pumpAndSettle();
    await type(t, '123456');
    await t.pumpAndSettle();
    expect(find.textContaining('sequência'), findsOneWidget);
    await type(t, pin);
    await t.pumpAndSettle();
    await type(t, pin);
    await t.pumpAndSettle();
    await shot(t, '01_rosto');
    await t.tap(find.text('Verificar o meu rosto'));
    await settle(t, 1500);
    expect(find.text('Anota o código de recuperação'), findsOneWidget);
    await shot(t, '02_codigo');
    // Não se sai daqui sem provar que o código foi anotado.
    go('/registos');
    await t.pumpAndSettle();
    expect(find.text('Anota o código de recuperação'), findsOneWidget);
    final code = box.read(sessionProvider).recoveryToShow!;
    await t.enterText(find.byType(TextField), code.substring(code.length - 4));
    await t.tap(find.text('Já anotei o código'));
    await t.pumpAndSettle();
    await shot(t, '03_vazio');

    await t.tap(find.text('Novo registo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar registo'));
    await t.pumpAndSettle();
    expect(find.text('Escreve o valor.'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('valor')), '412.500');
    await t.enterText(find.widgetWithText(TextFormField, 'Motivo'), 'Salário');
    await t.tap(find.text('Guardar registo'));
    await settle(t);
    expect(find.text('+412.500,00'), findsOneWidget);
    expect(find.text('Olá, Maria'), findsOneWidget);
    expect(box.read(profileProvider).nif, '001234567LA012');
    expect(find.text('Falta explicar\n1 movimento'), findsOneWidget);
  });

  testWidgets('bloqueio, PIN errado e rotas protegidas', (t) async {
    await seed(t);
    await start(t);
    box.read(sessionProvider.notifier).lock();
    await t.pumpAndSettle();
    expect(find.text('Escreve o teu PIN'), findsOneWidget);
    for (final p in [
      '/irps',
      '/registo/1',
      '/definicoes',
      '/novo',
      '/codigo',
    ]) {
      go(p);
      await t.pumpAndSettle();
      expect(find.text('Escreve o teu PIN'), findsOneWidget, reason: p);
    }
    await type(t, '903172');
    await settle(t);
    expect(find.textContaining('PIN errado'), findsOneWidget);
    await shot(t, '04_pin');
    await type(t, pin);
    await settle(t);
    expect(find.text('Falta explicar\n4 movimentos'), findsOneWidget);
  });

  testWidgets('uma conta antiga com PIN de 8 dígitos continua a abrir', (
    t,
  ) async {
    const old = '48205917';
    await t.runAsync(() async {
      await box
          .read(sessionProvider.notifier)
          .setup(const Profile(name: 'Maria'), old, face: true);
      box.read(sessionProvider.notifier)
        ..recoverySaved()
        ..lock();
      // As primeiras versões não guardavam o comprimento.
      final f = File('${dir.path}/cofre.json');
      f.writeAsStringSync(
        f.readAsStringSync().replaceFirst('"pinLength":8,', ''),
      );
    });
    await start(t);
    await type(t, old);
    await settle(t);
    expect(find.text('Guarda o primeiro comprovativo'), findsOneWidget);
  });

  testWidgets('sair da app tapa o ecrã e bloqueia', (t) async {
    await seed(t);
    await start(t);
    box.read(sessionProvider.notifier).setLockAfter(Duration.zero);
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused, //
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
      await t.pump();
    }
    expect(box.read(sessionProvider).phase, Phase.locked);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed, //
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(find.text('Escreve o teu PIN'), findsOneWidget);
  });

  testWidgets('percorre os ecrãs com dados', (t) async {
    await seed(t);
    await start(t);
    await shot(t, '05_registos');
    await t.enterText(find.byType(TextField), 'colegio');
    await t.pumpAndSettle();
    expect(find.text('Propina do colégio'), findsOneWidget);
    expect(find.text('Consulta'), findsNothing);
    await t.enterText(find.byType(TextField), '');
    await t.pumpAndSettle();
    go('/registo/1');
    await t.pumpAndSettle();
    await shot(t, '06_explicado');
    go('/registo/2');
    await t.pumpAndSettle();
    await shot(t, '07_em_falta');
    go('/novo');
    await t.pumpAndSettle();
    await shot(t, '08_novo');
    go('/irps');
    await t.pumpAndSettle();
    expect(find.text('Conta com entregar declaração'), findsOneWidget);
    await shot(t, '09_irps');
    await t.drag(find.byType(ListView), const Offset(0, -620));
    await t.pumpAndSettle();
    await shot(t, '10_irps_2');
    go('/definicoes');
    await t.pumpAndSettle();
    await shot(t, '11_definicoes');
    go('/parametros');
    await t.pumpAndSettle();
    await shot(t, '12_parametros');
  });

  testWidgets('sair do formulário com alterações pede confirmação', (t) async {
    await seed(t);
    await start(t);
    box.read(routerProvider).push('/registo/2/editar');
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Motivo'), 'Outro');
    await t.pumpAndSettle();
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Sair sem guardar?'), findsOneWidget);
    await t.tap(find.text('Sair sem guardar'));
    await t.pumpAndSettle();
    expect(find.byType(EntryForm), findsNothing);
    expect(
      box.read(entriesProvider).firstWhere((e) => e.id == '2').reason,
      'Website para loja',
    );
  });

  testWidgets('alertas: convite, permissão recusada e tipos', (t) async {
    await seed(t);
    await start(t);
    sink.grant = false;
    await t.tap(find.text('Activar alertas'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('notificações estão desligadas'),
      findsOneWidget,
    );
    expect(sink.planned, isEmpty);
    expect(find.text('Activar alertas'), findsNothing);
    sink.grant = true;
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Alertas, 1 por ver'));
    await t.pumpAndSettle();
    expect(find.text('4 movimentos por explicar'), findsOneWidget);
    await t.tap(find.text('Avisar-me no telemóvel'));
    await t.pumpAndSettle();
    expect(sink.planned, isNotEmpty);
    final all = sink.planned.length;
    await shot(t, '12b_alertas');
    await t.ensureVisible(find.text('Registo do mês'));
    await t.tap(find.text('Registo do mês'));
    await t.pumpAndSettle();
    expect(sink.planned.length, lessThan(all));
    // Bloquear não apaga o que está agendado; apagar tudo, sim.
    box.read(sessionProvider.notifier).lock();
    await t.pumpAndSettle();
    expect(sink.planned, isNotEmpty);
    await t.runAsync(box.read(sessionProvider.notifier).wipe);
    await t.pumpAndSettle();
    expect(sink.planned, isEmpty);
  });

  testWidgets('os campos numéricos recusam letras', (t) async {
    await seed(t);
    await start(t);
    go('/novo');
    await t.pumpAndSettle();
    final field = find.byKey(const Key('valor'));
    String value() => t
        .widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        )
        .controller
        .text;
    await t.enterText(field, 'abc');
    expect(value(), '');
    var typed = '';
    for (final d in '41250000x'.split('')) {
      typed = value() + d;
      await t.enterText(field, typed);
    }
    expect(value(), '412.500,00');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Mais detalhes'));
    await t.tap(find.text('Mais detalhes'));
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextFormField, 'Valor bruto'),
      '100,00',
    );
    await t.pumpAndSettle();
    expect(find.textContaining('não pode ser menor'), findsOneWidget);
  });

  testWidgets('a aparência muda, mantém-se e vale no ecrã do PIN', (t) async {
    await seed(t);
    await start(t);
    go('/aspecto');
    await t.pumpAndSettle();
    await shot(t, '15_aspecto');
    await t.tap(find.text('Escuro'));
    await t.pumpAndSettle();
    await t.tap(find.text('Fundo totalmente preto'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Verde'));
    await t.tap(find.text('Verde'));
    await t.pumpAndSettle();
    await shot(t, '16_aspecto_preto');
    go('/registos');
    await t.pumpAndSettle();
    await shot(t, '17_inicio_preto');
    box.read(sessionProvider.notifier).lock();
    await t.pumpAndSettle();
    final ink = Tinta.of(t.element(find.text('Escreve o teu PIN')));
    expect(ink.paper, const Color(0xFF000000));
    expect(ink.stamp, Accent.verde.dark);
    expect(find.text('Criado por Yuliano Silva'), findsOneWidget);
    // Lida de novo do disco, como num arranque.
    box.invalidate(appearanceProvider);
    expect(box.read(appearanceProvider).accent, Accent.verde);
    expect(box.read(appearanceProvider).black, isTrue);
  });

  testWidgets('sobre a app', (t) async {
    await seed(t);
    await start(t);
    go('/sobre');
    await t.pumpAndSettle();
    expect(find.text('Yuliano Silva'), findsOneWidget);
    await shot(t, '18_sobre');
    go('/definicoes');
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView), const Offset(0, -2000));
    await t.pumpAndSettle();
    await shot(t, '19_definicoes_fim');
  });

  testWidgets('apagar um registo', (t) async {
    await seed(t);
    await start(t);
    box.read(routerProvider).push('/registo/3');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Apagar registo'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Apagar registo'));
    await t.pumpAndSettle();
    expect(box.read(entriesProvider).any((e) => e.id == '3'), isFalse);
    expect(find.text('Falta explicar\n3 movimentos'), findsOneWidget);
  });

  testWidgets('iPad e modo escuro', (t) async {
    await seed(t);
    await start(t, size: const Size(1032, 1376), dark: true);
    await shot(t, '13_ipad');
    go('/registo/1');
    await t.pumpAndSettle();
    await shot(t, '14_ipad_detalhe');
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('ecrã pequeno com letra x$scale não transborda', (t) async {
      await seed(t);
      t.platformDispatcher.textScaleFactorTestValue = scale;
      await start(t, size: const Size(320, 568));
      t.platformDispatcher.textScaleFactorTestValue = scale;
      await t.pumpAndSettle();
      for (final p in [
        '/registos',
        '/registo/1',
        '/novo',
        '/irps',
        '/definicoes',
        '/parametros',
        '/mudar-pin', '/conta', '/alertas', '/aspecto', '/sobre', //
      ]) {
        go(p);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: p);
      }
    });
  }

  testWidgets('dossiê com PDF, CSV e documentos', (t) async {
    await seed(t);
    await t.runAsync(() async {
      final zip = await Dossier.build(box.read(sessionProvider).repo!, 2027);
      expect(zip.length, greaterThan(1000));
      if (shots != null) File('$shots/dossie.zip').writeAsBytesSync(zip);
    });
    final csv = Dossier.csv([
      Entry(
        id: 'x',
        nature: Nature.outraDespesa,
        amount: 100,
        date: DateTime(2027),
        reason: '=HYPERLINK("x")',
      ),
    ]);
    expect(csv, contains('"\'=HYPERLINK(""x"")"'));
  });

  test('contraste suficiente nos dois temas', () {
    double l(Color c) => c.computeLuminance();
    double ratio(Color a, Color b) {
      final (x, y) = (l(a) + .05, l(b) + .05);
      return x > y ? x / y : y / x;
    }

    for (final c in [
      for (final a in Accent.values)
        for (final black in [false, true])
          for (final b in Brightness.values)
            Tinta.resolve(b, Appearance(accent: a, black: black)),
    ]) {
      // Texto dos botões, que assenta sobre a cor escolhida.
      expect(
        ratio(c.isDark ? c.paper : Colors.white, c.stamp),
        greaterThan(4.5),
      );
      for (final bg in [c.paper, c.sheet]) {
        for (final fg in [c.text, c.muted, c.stamp, c.missing]) {
          expect(ratio(fg, bg), greaterThan(4.5), reason: '$fg sobre $bg');
        }
      }
    }
  });
}
