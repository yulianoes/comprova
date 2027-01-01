import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'core/about.dart';
import 'core/theme.dart';
import 'session.dart';
import 'ui/alerts.dart';
import 'ui/appearance.dart';
import 'ui/attachment_view.dart';
import 'ui/brand.dart';
import 'ui/entry_detail.dart';
import 'ui/entry_form.dart';
import 'ui/home.dart';
import 'ui/irps.dart';
import 'ui/lock.dart';
import 'ui/onboarding.dart';
import 'ui/recovery.dart';
import 'ui/settings.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref
    ..listen(sessionProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);
  final router = GoRouter(
    initialLocation: '/registos',
    refreshListenable: refresh,
    redirect: (_, s) => guard(ref.read(sessionProvider), s.matchedLocation),
    routes: [
      GoRoute(path: '/comecar', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/conta', builder: (_, _) => const AccountScreen()),
      GoRoute(path: '/pin', builder: (_, _) => const LockScreen()),
      GoRoute(path: '/recuperar', builder: (_, _) => const RecoverScreen()),
      GoRoute(path: '/codigo', builder: (_, _) => const RecoveryCodeScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(shell: shell),
        branches: [
          for (final (path, page) in const [
            ('/registos', EntriesScreen()),
            ('/irps', IrpsScreen()),
            ('/definicoes', SettingsScreen()),
          ])
            StatefulShellBranch(
              routes: [GoRoute(path: path, builder: (_, _) => page)],
            ),
        ],
      ),
      GoRoute(path: '/novo', builder: (_, _) => const EntryForm()),
      GoRoute(
        path: '/registo/:id',
        builder: (_, s) => EntryDetail(id: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'editar',
            builder: (_, s) => EntryForm(id: s.pathParameters['id']),
          ),
          GoRoute(
            path: 'anexo/:file',
            builder: (_, s) => AttachmentView(
              entryId: s.pathParameters['id']!,
              fileId: s.pathParameters['file']!,
            ),
          ),
        ],
      ),
      GoRoute(path: '/aspecto', builder: (_, _) => const AppearanceScreen()),
      GoRoute(path: '/sobre', builder: (_, _) => const AboutScreen()),
      GoRoute(path: '/alertas', builder: (_, _) => const AlertsScreen()),
      GoRoute(path: '/parametros', builder: (_, _) => const TaxParamsScreen()),
      GoRoute(path: '/mudar-pin', builder: (_, _) => const ChangePinScreen()),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Nenhuma rota é acessível sem sessão aberta.
@visibleForTesting
String? guard(SessionState s, String at) {
  const closed = {'/comecar', '/pin', '/recuperar'};
  if (s.phase == Phase.setup) return at == '/comecar' ? null : '/comecar';
  if (s.phase != Phase.open) {
    return at == '/pin' || at == '/recuperar' ? null : '/pin';
  }
  if (s.recoveryToShow != null) return at == '/codigo' ? null : '/codigo';
  return closed.contains(at) || at == '/codigo' ? '/registos' : null;
}

class ComprovaApp extends ConsumerStatefulWidget {
  const ComprovaApp({super.key});
  @override
  ConsumerState<ComprovaApp> createState() => _ComprovaAppState();
}

class _ComprovaAppState extends ConsumerState<ComprovaApp>
    with WidgetsBindingObserver {
  bool _covered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref.read(sessionProvider.notifier).onLifecycle(state);
    // Tapa o ecrã antes de o sistema tirar a imagem do selector de apps.
    // Sem sessão aberta não há nada a esconder, e tapar apagaria o ecrã do
    // rosto durante a verificação.
    final open = ref.read(sessionProvider).phase == Phase.open;
    setState(() => _covered = open && state != AppLifecycleState.resumed);
  }

  @override
  Widget build(BuildContext context) {
    final look = ref.watch(appearanceProvider);
    return MaterialApp.router(
      title: appName,
      debugShowCheckedModeBanner: false,
      themeMode: look.mode,
      theme: buildTheme(Brightness.light, look),
      darkTheme: buildTheme(Brightness.dark, look),
      locale: const Locale('pt', 'PT'),
      supportedLocales: const [Locale('pt', 'PT')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => Stack(
        children: [
          child!,
          if (_covered)
            Positioned.fill(
              child: ColoredBox(
                color: Tinta.of(context).paper,
                child: const Center(child: Wordmark()),
              ),
            ),
        ],
      ),
    );
  }
}
