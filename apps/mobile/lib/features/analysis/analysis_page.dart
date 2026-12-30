import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';
import '../../data/analysis.dart';
import '../../data/dashboard.dart';
import '../auth/session.dart';
import '../dashboard/dashboard_view.dart';
import '../transactions/category_picker.dart';

class AnalysisPage extends ConsumerStatefulWidget {
  const AnalysisPage({
    super.key,
    required this.token,
    required this.onHome,
    required this.onBalance,
    required this.onHistory,
  });
  final String token;
  final VoidCallback onHome, onBalance, onHistory;
  @override
  ConsumerState<AnalysisPage> createState() => _AnalysisState();
}

class _AnalysisState extends ConsumerState<AnalysisPage> {
  final chartScroll = ScrollController(), pageScroll = ScrollController();
  List<ExpenseMonth> series = [];
  MonthlyAnalysis? report;
  String? selected, error;
  bool loading = true, changing = false, all = false;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    chartScroll.dispose();
    pageScroll.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final request = ++generation;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final repository = ref.read(repositoryProvider);
      final results = await Future.wait<Object>([
        repository.expenseMonths(widget.token),
        repository.monthlyAnalysis(widget.token),
      ]);
      if (!mounted || request != generation) return;
      setState(() {
        series = results[0] as List<ExpenseMonth>;
        report = results[1] as MonthlyAnalysis;
        selected = report!.month;
        loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && chartScroll.hasClients) {
          chartScroll.jumpTo(chartScroll.position.maxScrollExtent);
        }
      });
    } on ApiFailure catch (e) {
      await failed(e, request);
    }
  }

  Future<void> selectMonth(String month) async {
    final request = ++generation;
    setState(() {
      selected = month;
      changing = true;
      error = null;
    });
    try {
      final next = await ref
          .read(repositoryProvider)
          .monthlyAnalysis(widget.token, month: month);
      if (!mounted || request != generation) return;
      setState(() {
        report = next;
        changing = false;
      });
    } on ApiFailure catch (e) {
      await failed(e, request);
    }
  }

  Future<void> failed(ApiFailure e, int request) async {
    if (!mounted || request != generation) return;
    if (e.code == 'INVALID_SESSION') {
      await ref.read(sessionProvider.notifier).invalidate(widget.token);
      return;
    }
    setState(() {
      loading = changing = false;
      error = 'Analisis belum dapat dimuat. Periksa koneksi lalu coba lagi.';
    });
  }

  void back() {
    if (all) {
      setState(() => all = false);
    } else {
      widget.onHome();
    }
  }

  String period(String month) {
    final value = DateTime.parse('$month-01');
    return '${months[value.month - 1]} ${value.year}';
  }

  String updatedAt(String iso) {
    final date = DateTime.parse(iso).toLocal();
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '${date.day} ${months[date.month - 1].substring(0, 3)} ${date.year}, $hour:$minute';
  }

  Widget comparison(MonthlyAnalysis value) {
    if (value.comparison != 'available') {
      return Text(
        value.comparison == 'no_expense'
            ? 'Tidak ada pengeluaran'
            : 'Belum ada pembanding',
        style: const TextStyle(fontSize: 12, color: dashboardMuted),
      );
    }
    final change = double.parse(value.change!);
    final color = change > 0
        ? const Color(0xFFD43D32)
        : const Color(0xFF227C46);
    return Row(
      children: [
        Icon(
          change > 0
              ? Icons.arrow_upward
              : change < 0
              ? Icons.arrow_downward
              : Icons.remove,
          size: 15,
          color: color,
        ),
        Text(
          '${value.change!.replaceFirst('-', '').replaceAll('.', ',')}%',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
        const SizedBox(width: 8),
        const Text(
          'vs. bulan lalu',
          style: TextStyle(fontSize: 12, color: dashboardMuted),
        ),
      ],
    );
  }

  Widget categoryRows(List<ExpenseGroup> groups) => Column(
    children: [
      for (final group in groups)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 34,
                child: CategoryBadge(name: group.name),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${group.percent.replaceAll('.', ',')}%',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF85918B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      rupiah(group.amount),
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );

  Widget chart() {
    final largest = series.fold<double>(
      0,
      (value, row) => math.max(value, double.parse(row.amount)),
    );
    final power = largest == 0
        ? 1.0
        : math.pow(10, (math.log(largest) / math.ln10).floor()).toDouble();
    final maximum = largest == 0 ? 1.0 : (largest / power).ceil() * power;
    String axis(double value) => value >= 1000000
        ? '${(value / 1000000).toStringAsFixed(1).replaceAll('.', ',')} jt'
        : value >= 1000
        ? '${(value / 1000).toStringAsFixed(0)} rb'
        : value.toStringAsFixed(0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (largest == 0)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Belum ada pengeluaran pada riwayat ini.',
              style: TextStyle(fontSize: 12, color: dashboardMuted),
            ),
          ),
        SizedBox(
          height: 252,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 40,
                child: Padding(
                  padding: const EdgeInsets.only(top: 34, bottom: 38),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 4; i >= 0; i--)
                        Text(
                          largest == 0 ? '0' : axis(maximum * i / 4),
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF85918B),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    controller: chartScroll,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: math.max(
                        constraints.maxWidth,
                        series.length * 56.0,
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            top: 40,
                            left: 0,
                            right: 0,
                            height: 168,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: List.generate(
                                5,
                                (_) => const Divider(
                                  height: 1,
                                  thickness: .5,
                                  color: Color(0xFFD8DFD8),
                                ),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              for (final item in series)
                                Expanded(
                                  child: Semantics(
                                    button: true,
                                    selected: selected == item.month,
                                    label:
                                        '${period(item.month)}, ${rupiah(item.amount)}',
                                    child: InkWell(
                                      onTap: () => selectMonth(item.month),
                                      child: Column(
                                        children: [
                                          SizedBox(
                                            height: 40,
                                            child: selected == item.month
                                                ? Center(
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 4,
                                                            vertical: 5,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: dashboardGreen,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              8,
                                                            ),
                                                      ),
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        child: Text(
                                                          rupiah(item.amount),
                                                          maxLines: 1,
                                                          style:
                                                              const TextStyle(
                                                                fontSize: 11,
                                                                color: Colors
                                                                    .white,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                  )
                                                : null,
                                          ),
                                          SizedBox(
                                            height: 168,
                                            child: Align(
                                              alignment: Alignment.bottomCenter,
                                              child: Container(
                                                width: 22,
                                                height:
                                                    largest == 0 ||
                                                        item.amount == '0'
                                                    ? 2
                                                    : double.parse(
                                                            item.amount,
                                                          ) /
                                                          maximum *
                                                          168,
                                                decoration: BoxDecoration(
                                                  color: selected == item.month
                                                      ? dashboardGreen
                                                      : const Color(0xFF378653),
                                                  borderRadius:
                                                      BorderRadius.circular(7),
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            months[int.parse(
                                                      item.month.substring(5),
                                                    ) -
                                                    1]
                                                .substring(0, 3),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: selected == item.month
                                                  ? FontWeight.w700
                                                  : FontWeight.w400,
                                              color: dashboardMuted,
                                            ),
                                          ),
                                          Text(
                                            item.month.substring(0, 4),
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: dashboardMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = report;
    final valid =
        value != null && selected == value.month && !changing && error == null;
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(
          fontFamily: 'Inter',
          bodyColor: dashboardInk,
          displayColor: dashboardInk,
        ),
      ),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) back();
        },
        child: Scaffold(
          backgroundColor: dashboardBackground,
          appBar: AppBar(
            toolbarHeight: 64,
            centerTitle: true,
            backgroundColor: dashboardBackground,
            surfaceTintColor: Colors.transparent,
            leading: IconButton(
              tooltip: 'Kembali',
              onPressed: back,
              icon: const Icon(Icons.arrow_back),
            ),
            title: const Text(
              'Analisis Pengeluaran',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Container(
              height: 62,
              color: Colors.white,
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
                          if (item.$1 == 0) widget.onHome();
                          if (item.$1 == 1) widget.onBalance();
                          if (item.$1 == 2 && all) setState(() => all = false);
                          if (item.$1 == 3) widget.onHistory();
                        },
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              item.$2.$1,
                              size: 24,
                              color: item.$1 == 2
                                  ? dashboardGreen
                                  : Colors.black,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.$2.$2,
                              style: TextStyle(
                                fontSize: 12,
                                color: item.$1 == 2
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
          body: loading
              ? const Center(child: CircularProgressIndicator())
              : IndexedStack(
                  index: all ? 1 : 0,
                  children: [
                    ListView(
                      controller: pageScroll,
                      padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
                      children: [
                        const Text(
                          'Total Pengeluaran Bulanan',
                          style: TextStyle(fontSize: 14, color: dashboardMuted),
                        ),
                        const SizedBox(height: 8),
                        if (selected != null)
                          Text(
                            period(selected!),
                            style: const TextStyle(
                              fontSize: 12,
                              color: dashboardMuted,
                            ),
                          ),
                        const SizedBox(height: 20),
                        if (valid) ...[
                          const Text(
                            'Total Pengeluaran',
                            style: TextStyle(
                              fontSize: 12,
                              color: dashboardMuted,
                            ),
                          ),
                          Text(
                            rupiah(value.expense),
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          comparison(value),
                          if (value.current)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text(
                                'Bulan ini belum selesai',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: dashboardMuted,
                                ),
                              ),
                            ),
                        ],
                        if (changing) const LinearProgressIndicator(),
                        if (error != null) ...[
                          Text(error!),
                          TextButton(
                            onPressed: () => series.isEmpty
                                ? load()
                                : selectMonth(selected!),
                            child: const Text('Coba lagi'),
                          ),
                        ],
                        const SizedBox(height: 24),
                        if (series.isNotEmpty) chart(),
                        const SizedBox(height: 32),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Kategori Terbanyak',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: valid
                                  ? () => setState(() => all = true)
                                  : null,
                              child: const Row(
                                children: [
                                  Text(
                                    'Lihat Semua',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: dashboardGreen,
                                    ),
                                  ),
                                  SizedBox(width: 5),
                                  Icon(
                                    Icons.arrow_forward,
                                    size: 16,
                                    color: dashboardGreen,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (valid)
                          categoryRows(
                            value.groups
                                .where(
                                  (g) => BigInt.parse(g.amount) > BigInt.zero,
                                )
                                .take(5)
                                .toList(),
                          ),
                        if (valid && BigInt.parse(value.expense) == BigInt.zero)
                          const Text('Belum ada pengeluaran pada bulan ini.'),
                        if (valid)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Text(
                              'Diperbarui ${updatedAt(value.asOf)}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: dashboardMuted,
                              ),
                            ),
                          ),
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
                      children: [
                        const Text(
                          'Total Pengeluaran Bulanan',
                          style: TextStyle(fontSize: 14, color: dashboardMuted),
                        ),
                        const SizedBox(height: 8),
                        if (value != null)
                          Text(
                            period(value.month),
                            style: const TextStyle(
                              fontSize: 12,
                              color: dashboardMuted,
                            ),
                          ),
                        const SizedBox(height: 20),
                        const Text(
                          'Kategori Terbanyak',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (value != null) categoryRows(value.groups),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
