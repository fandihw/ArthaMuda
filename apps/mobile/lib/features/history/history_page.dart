import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';
import '../../data/dashboard.dart';
import '../auth/session.dart';
import '../balance/balance_page.dart';
import '../analysis/analysis_page.dart';
import '../transactions/transaction_page.dart';
import '../transactions/category_picker.dart';
import '../dashboard/dashboard_view.dart' show rupiah, months;

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({
    super.key,
    required this.token,
    required this.onBack,
    this.onChanged,
    this.onBalance,
    this.onAnalysis,
  });
  final String token;
  final VoidCallback onBack;
  final VoidCallback? onChanged;
  final VoidCallback? onBalance, onAnalysis;

  @override
  ConsumerState<HistoryPage> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<HistoryPage> {
  void openAnalysis() {
    if (widget.onAnalysis != null) {
      widget.onAnalysis!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (routeContext) => AnalysisPage(
          token: widget.token,
          onHome: () {
            Navigator.pop(routeContext);
            widget.onBack();
          },
          onBalance: () {
            Navigator.pop(routeContext);
            openBalance();
          },
          onHistory: () => Navigator.pop(routeContext),
        ),
      ),
    );
  }

  void openBalance() {
    if (widget.onBalance != null) {
      widget.onBalance!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => BalancePage(
          token: widget.token,
          onBack: () {
            Navigator.pop(routeContext);
            widget.onBack();
          },
          onHistory: () => Navigator.pop(routeContext),
          onChanged: () {
            widget.onChanged?.call();
          },
        ),
      ),
    );
  }

  final scroll = ScrollController();
  final entries = <String, RecentTransaction>{};
  String type = 'all', range = '7d';
  String? cursor, from, to, error;
  int generation = 0;
  bool loading = false, opening = false;

  @override
  void initState() {
    super.initState();
    scroll.addListener(nearEnd);
    load();
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void nearEnd() {
    if (scroll.position.extentAfter < 100 &&
        cursor != null &&
        error == null &&
        !loading) {
      load();
    }
  }

  void restart() {
    generation++;
    cursor = from = to = error = null;
    loading = false;
    entries.clear();
    if (scroll.hasClients) scroll.jumpTo(0);
    load();
  }

  Future<void> load() async {
    if (loading) return;
    final version = generation;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final page = await ref
          .read(repositoryProvider)
          .history(widget.token, type, range, cursor: cursor);
      if (!mounted || version != generation) return;
      setState(() {
        entries.addAll(page.rows);
        cursor = page.cursor;
        from = page.from;
        to = page.to;
        loading = false;
      });
    } on ApiFailure catch (e) {
      if (!mounted || version != generation) return;
      if (e.code == 'INVALID_SESSION') {
        await ref.read(sessionProvider.notifier).invalidate(widget.token);
        return;
      }
      setState(() {
        error = e.code;
        loading = false;
      });
    }
  }

  String dateLabel(String iso) {
    final date = DateTime.parse(iso);
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String groupLabel(String date) {
    if (date == to) return 'Hari ini';
    final yesterday = DateTime.parse('${to}T00:00:00Z')
        .subtract(const Duration(days: 1));
    if (yesterday.toIso8601String().startsWith(date)) {
      return 'Kemarin · ${dateLabel(date)}';
    }
    return dateLabel(date);
  }

  Future<void> edit(String id) async {
    if (opening) return;
    setState(() => opening = true);
    try {
      final repository = ref.read(repositoryProvider);
      final original = await repository.transaction(widget.token, id);
      final catalog = await repository.catalog(widget.token);
      if (!mounted) return;
      final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => TransactionPage(
            categories: original.includeStoredCategories(catalog),
            original: original,
            onHome: widget.onBack,
            onChanged: widget.onChanged,
          ),
        ),
      );
      if (!mounted) return;
      if (changed == true) {
        restart();
      }
    } on ApiFailure catch (e) {
      if (!mounted) return;
      if (e.code == 'INVALID_SESSION') {
        await ref.read(sessionProvider.notifier).invalidate(widget.token);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.code == 'NOT_FOUND'
                  ? 'Transaksi sudah dihapus. Daftar dimuat ulang.'
                  : 'Gagal membuka transaksi. Coba lagi.',
            ),
          ),
        );
        if (e.code == 'NOT_FOUND') restart();
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = entries.entries.toList(growable: false);
    final expired = error == 'INVALID_CURSOR' || error == 'CURSOR_EXPIRED';
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(
          fontFamily: 'Inter',
          bodyColor: transactionInk,
          displayColor: transactionInk,
        ),
        colorScheme: theme.colorScheme.copyWith(primary: transactionGreen),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F8F5),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF7F8F5),
          surfaceTintColor: Colors.transparent,
          toolbarHeight: 64,
          centerTitle: true,
          leading: BackButton(onPressed: widget.onBack),
          title: const Text(
            'Riwayat Transaksi',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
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
                  (Icons.space_dashboard_outlined, 'Beranda'),
                  (Icons.account_balance_wallet_outlined, 'Saldo'),
                  (Icons.show_chart, 'Analisis'),
                  (Icons.receipt_long_outlined, 'Riwayat'),
                ].indexed)
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        if (item.$1 == 0) {
                          widget.onBack();
                        } else if (item.$1 == 1) {
                          openBalance();
                        } else if (item.$1 == 2) {
                          openAnalysis();
                        } else if (item.$1 != 3) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Halaman ${item.$2.$2} belum tersedia.',
                              ),
                            ),
                          );
                        }
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            item.$2.$1,
                            color: item.$1 == 3
                                ? transactionGreen
                                : Colors.black,
                            size: 24,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.$2.$2,
                            style: TextStyle(
                              fontSize: 12,
                              color: item.$1 == 3
                                  ? transactionGreen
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
        body: SafeArea(
          top: false,
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Row(
                  children: [
                    for (final option in {
                      'all': 'Semua Jenis',
                      'income': 'Pemasukan',
                      'expense': 'Pengeluaran',
                    }.entries)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: SizedBox(
                            height: 44,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                backgroundColor: type == option.key
                                    ? transactionGreen
                                    : Colors.white,
                                foregroundColor: type == option.key
                                    ? Colors.white
                                    : transactionMuted,
                              ),
                              onPressed: () {
                                if (type != option.key) {
                                  type = option.key;
                                  restart();
                                }
                              },
                              child: Text(
                                option.value,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        switch (range) {
                          '30d' => '30 Hari Terakhir',
                          '12w' => '12 Minggu Terakhir',
                          '6m' => '6 Bulan Terakhir',
                          _ => '7 Hari Terakhir',
                        },
                        style: const TextStyle(
                          fontSize: 14,
                          color: transactionMuted,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDECEA),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          for (final r in ['7d', '30d', '12w', '6m'])
                            Material(
                              color: range == r
                                  ? transactionGreen
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(20),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () {
                                  if (range != r) {
                                    range = r;
                                    restart();
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    r.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: range == r
                                          ? Colors.white
                                          : transactionMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (opening) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: ListView.builder(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: rows.length + 1,
                  itemBuilder: (context, index) {
                    if (index == rows.length) {
                      if (loading) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (error != null) {
                        return Column(
                          children: [
                            Text(
                              expired
                                  ? 'Halaman lanjutan sudah tidak berlaku.'
                                  : 'Gagal memuat riwayat.',
                            ),
                            TextButton(
                              onPressed: expired ? restart : load,
                              child: Text(
                                expired ? 'Muat dari awal' : 'Coba lagi',
                              ),
                            ),
                          ],
                        );
                      }
                      if (rows.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: Text('Belum ada transaksi pada filter ini.'),
                          ),
                        );
                      }
                      if (cursor != null) {
                        return TextButton(
                          onPressed: load,
                          child: const Text('Muat berikutnya'),
                        );
                      }
                      return const SizedBox.shrink();
                    }
                    final t = rows[index].value;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (index == 0 || rows[index - 1].value.date != t.date)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 6),
                            child: Text(
                              groupLabel(t.date),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: opening
                                  ? null
                                  : () => edit(rows[index].key),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    CategoryBadge(
                                      name: t.subcategory ?? t.category,
                                      parentName: t.subcategory == null
                                          ? null
                                          : t.category,
                                      square: true,
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            t.subcategory ?? t.category,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (t.note?.trim().isNotEmpty ==
                                              true) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              t.note!,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                height: 1.5,
                                                color: transactionMuted,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 24),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerRight,
                                            child: Text(
                                              '${t.income ? '+' : '−'}${rupiah(t.amount)}',
                                              maxLines: 1,
                                              softWrap: false,
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                                color: t.income
                                                    ? const Color(0xFF227C46)
                                                    : const Color(0xFFD43D32),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            t.time.substring(0, 5),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF85918B),
                                            ),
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
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
