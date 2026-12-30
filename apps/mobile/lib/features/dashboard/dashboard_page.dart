import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';
import '../../data/dashboard.dart';
import '../auth/session.dart';
import '../balance/balance_page.dart';
import '../analysis/analysis_page.dart';
import '../profile/profile_page.dart';
import '../catalog/catalog_page.dart';
import '../history/history_page.dart';
import '../transactions/transaction_page.dart';
import 'dashboard_view.dart';

final dashboardProvider = FutureProvider.autoDispose.family<Dashboard, String>((
  ref,
  token,
) async {
  try {
    return await ref.watch(repositoryProvider).dashboard(token);
  } on ApiFailure catch (e) {
    if (e.code == 'INVALID_SESSION' && ref.mounted) {
      await ref.read(sessionProvider.notifier).invalidate(token);
    }
    rethrow;
  }
}, retry: (_, _) => null);

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key, required this.token});
  final String token;
  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  bool history = false, balance = false, analysis = false;
  bool profile = false;
  bool catalog = false, opening = false, savedBeforeRefresh = false;

  void showPendingPage(String name) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Halaman $name belum tersedia.')));
  }

  Future<void> openForm({String type = 'expense'}) async {
    if (opening) return;
    setState(() => opening = true);
    try {
      final rows = await ref.read(catalogProvider.future);
      if (!mounted) return;
      if (rows.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kategori belum tersedia.')),
        );
        return;
      }
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => TransactionPage(
            categories: rows,
            initialType: type,
            onChanged: () => ref.invalidate(dashboardProvider(widget.token)),
          ),
        ),
      );
      if (!mounted || saved != true) return;
      savedBeforeRefresh = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transaksi berhasil dicatat')),
      );
      ref.invalidate(dashboardProvider(widget.token));
    } on ApiFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (opening) {
      ref.watch(catalogProvider);
    }
    final provider = dashboardProvider(widget.token);
    ref.listen(provider, (_, next) {
      if (next is AsyncData<Dashboard> && !next.isLoading) {
        savedBeforeRefresh = false;
      }
    });
    final snapshot = ref.watch(provider);
    if (profile) {
      return ProfilePage(
        token: widget.token,
        onBack: () => setState(() => profile = false),
      );
    }
    if (analysis) {
      return AnalysisPage(
        token: widget.token,
        onHome: () => setState(() => analysis = false),
        onBalance: () => setState(() {
          analysis = false;
          balance = true;
        }),
        onHistory: () => setState(() {
          analysis = false;
          history = true;
        }),
      );
    }
    if (balance) {
      return BalancePage(
        token: widget.token,
        onBack: () => setState(() => balance = false),
        onHistory: () => setState(() {
          balance = false;
          history = true;
        }),
        onChanged: () => ref.invalidate(provider),
        onAnalysis: () => setState(() {
          balance = false;
          analysis = true;
        }),
      );
    }
    if (history) {
      void back() => setState(() => history = false);
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) back();
        },
        child: HistoryPage(
          token: widget.token,
          onBack: back,
          onAnalysis: () => setState(() {
            history = false;
            analysis = true;
          }),
          onBalance: () => setState(() {
            history = false;
            balance = true;
          }),
          onChanged: () => ref.invalidate(dashboardProvider(widget.token)),
        ),
      );
    }
    if (catalog) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => catalog = false);
        },
        child: CatalogPage(onBack: () => setState(() => catalog = false)),
      );
    }
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: 'Inter'),
      ),
      child: Scaffold(
        backgroundColor: dashboardBackground,
        appBar: AppBar(
          backgroundColor: dashboardBackground,
          surfaceTintColor: Colors.transparent,
          foregroundColor: dashboardGreen,
          elevation: 0,
          scrolledUnderElevation: 0,
          toolbarHeight: 70,
          titleSpacing: 16,
          title: const Text(
            'Artha Muda',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Profil',
              icon: const Icon(Icons.account_circle, size: 34),
              onPressed: () => setState(() => profile = true),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 9),
              child: PopupMenuButton<String>(
                tooltip: 'Menu Beranda',
                icon: const Icon(Icons.more_vert),
                onSelected: (value) {
                  switch (value) {
                    case 'catalog':
                      setState(() => catalog = true);
                    case 'refresh':
                      ref.invalidate(provider);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'catalog',
                    child: Text('Katalog kategori'),
                  ),
                  PopupMenuItem(value: 'refresh', child: Text('Muat ulang')),
                ],
              ),
            ),
          ],
        ),
        floatingActionButton: SizedBox.square(
          dimension: 60,
          child: FloatingActionButton(
            shape: const CircleBorder(),
            elevation: 0,
            backgroundColor: dashboardGreen,
            foregroundColor: Colors.white,
            tooltip: 'Catat Transaksi',
            onPressed: opening ? null : () => openForm(),
            child: const Icon(Icons.add, size: 28),
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            color: Colors.white,
            height: 62,
            child: Row(
              children: [
                for (final item in [
                  (label: 'Beranda', icon: Icons.space_dashboard_outlined),
                  (label: 'Saldo', icon: Icons.account_balance_wallet_outlined),
                  (label: 'Analisis', icon: Icons.show_chart),
                  (label: 'Riwayat', icon: Icons.receipt_long_outlined),
                ])
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        switch (item.label) {
                          case 'Beranda':
                            break;
                          case 'Analisis':
                            setState(() => analysis = true);
                          case 'Saldo':
                            setState(() => balance = true);
                          case 'Riwayat':
                            setState(() => history = true);
                          default:
                            showPendingPage(item.label);
                        }
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            item.icon,
                            size: 24,
                            color: item.label == 'Beranda'
                                ? dashboardGreen
                                : Colors.black,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.label,
                            style: TextStyle(
                              fontSize: 12,
                              color: item.label == 'Beranda'
                                  ? dashboardGreen
                                  : Colors.black,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        body: snapshot.when(
          skipLoadingOnRefresh: false,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  savedBeforeRefresh
                      ? 'Transaksi tersimpan. Beranda belum dapat dimuat.'
                      : 'Beranda belum dapat dimuat.',
                ),
                TextButton(
                  onPressed: () => ref.invalidate(provider),
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
          data: (data) => DashboardView(
            data: data,
            onHistory: () => setState(() => history = true),
            onBalance: () => setState(() => balance = true),
            onIncome: () => openForm(type: 'income'),
            onExpense: () => openForm(type: 'expense'),
            onExpenseCategories: () => setState(() => balance = true),
          ),
        ),
      ),
    );
  }
}
