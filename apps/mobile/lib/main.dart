import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/session.dart';
import 'features/auth/login_page.dart';
import 'features/dashboard/dashboard_page.dart';

void main() => runApp(const ProviderScope(child: ArthaMuda()));
final routerProvider = Provider((ref) {
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, _) => const SessionGate())],
  );
  ref.onDispose(router.dispose);
  return router;
});

class ArthaMuda extends ConsumerWidget {
  const ArthaMuda({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'ArthaMuda',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: Colors.teal),
    routerConfig: ref.watch(routerProvider),
  );
}

class SessionGate extends ConsumerWidget {
  const SessionGate({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(sessionProvider)
      .when(
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (_, _) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => ref.invalidate(sessionProvider),
              child: const Text('Coba buka sesi lagi'),
            ),
          ),
        ),
        data: (token) => token == null
            ? const LoginPage()
            : DashboardPage(key: ValueKey(token), token: token),
      );
}
