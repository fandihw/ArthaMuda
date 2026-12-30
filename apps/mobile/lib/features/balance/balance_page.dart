import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';
import '../../data/dashboard.dart';
import '../auth/session.dart';
import '../analysis/analysis_page.dart';
import '../dashboard/dashboard_view.dart';

class BalancePage extends ConsumerStatefulWidget {
  const BalancePage({
    super.key,
    required this.token,
    required this.onBack,
    required this.onHistory,
    required this.onChanged,
    this.onAnalysis,
  });
  final String token;
  final VoidCallback? onAnalysis;
  final VoidCallback onBack, onHistory, onChanged;
  @override
  ConsumerState<BalancePage> createState() => _BalanceState();
}

class _BalanceState extends ConsumerState<BalancePage> {
  final amount = TextEditingController();
  Dashboard? data;
  String? error, version, key;
  String original = '';
  Map<String, String>? pending;
  bool loading = true, busy = false, editing = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  void openAnalysis() {
    leave(() {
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
            onBalance: () => Navigator.pop(routeContext),
            onHistory: () {
              Navigator.pop(routeContext);
              widget.onHistory();
            },
          ),
        ),
      );
    });
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final next = await ref.read(repositoryProvider).dashboard(widget.token);
      if (mounted) {
        setState(() {
          data = next;
          loading = false;
        });
      }
    } on ApiFailure catch (e) {
      await failure(e);
    }
  }

  Future<void> failure(ApiFailure e) async {
    if (!mounted) return;
    if (e.code == 'INVALID_SESSION') {
      await ref.read(sessionProvider.notifier).invalidate(widget.token);
      return;
    }
    setState(() {
      loading = busy = false;
      error = e.message;
    });
  }

  Future<void> beginEdit() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final value = await ref.read(repositoryProvider).balance(widget.token);
      if (!mounted) return;
      setState(() {
        version = value.version;
        original = value.amount;
        amount.text = original;
        editing = true;
        busy = false;
      });
    } on ApiFailure catch (e) {
      await failure(e);
    }
  }

  Future<bool> discard() async {
    if (busy) return false;
    if (editing && amount.text != original && pending == null) {
      final answer = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Buang perubahan saldo?'),
          content: const Text('Saldo belum disimpan.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Lanjut edit'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Buang perubahan'),
            ),
          ],
        ),
      );
      if (!mounted || answer != true) return false;
    }
    if (!mounted) return false;
    if (pending != null) widget.onChanged();
    setState(() {
      editing = false;
      pending = null;
      key = null;
      error = null;
    });
    return true;
  }

  Future<void> leave(VoidCallback destination) async {
    if (await discard() && mounted) destination();
  }

  Future<void> save() async {
    if (busy) return;
    final raw = amount.text.trim().replaceAll('.', '');
    final number = int.tryParse(raw);
    if (!RegExp(r'^-?\d+$').hasMatch(raw) ||
        number == null ||
        number.abs() > 999999999999) {
      setState(
        () => error = 'Isi saldo antara −Rp999.999.999.999 dan Rp999.999.999.999. Nol diperbolehkan.',
      );
      return;
    }
    pending ??= {
      'target_balance_idr': number.toString(),
      'expected_version': version!,
    };
    if (key == null) {
      final random = math.Random.secure();
      final bytes = List.generate(16, (_) => random.nextInt(256));
      bytes[6] = (bytes[6] & 15) | 64;
      bytes[8] = (bytes[8] & 63) | 128;
      final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      key =
          '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(repositoryProvider)
          .adjustBalance(widget.token, key!, pending!);
      if (!mounted) return;
      setState(() {
        busy = editing = false;
        pending = null;
        key = null;
      });
      widget.onChanged();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saldo berhasil disimpan.')));
      await load();
    } on ApiFailure catch (e) {
      if (!mounted) return;
      if (e.code == 'BALANCE_VERSION_CONFLICT') {
        setState(() {
          busy = false;
          pending = null;
          key = null;
          editing = false;
        });
        await load();
        if (mounted) {
          setState(
            () => error = 'Saldo telah berubah. Tekan Ubah, periksa nilai terbaru, lalu simpan kembali.',
          );
        }
      } else if (e.code == 'VALIDATION_ERROR') {
        setState(() {
          busy = false;
          pending = null;
          key = null;
          error = 'Periksa nominal saldo.';
        });
      } else if (e.code == 'INVALID_SESSION') {
        await failure(e);
      } else {
        setState(() {
          busy = false;
          error = 'Penyimpanan belum terkonfirmasi. Tekan Simpan untuk mencoba lagi dengan nilai yang sama.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = data;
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
          if (!didPop) leave(widget.onBack);
        },
        child: Scaffold(
          backgroundColor: dashboardBackground,
          appBar: AppBar(
            backgroundColor: dashboardBackground,
            surfaceTintColor: Colors.transparent,
            centerTitle: true,
            toolbarHeight: 64,
            leading: IconButton(
              tooltip: 'Kembali',
              onPressed: busy ? null : () => leave(widget.onBack),
              icon: const Icon(Icons.arrow_back),
            ),
            title: const Text(
              'Saldo',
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
                        onTap: busy
                            ? null
                            : () {
                                if (item.$1 == 0) leave(widget.onBack);
                                if (item.$1 == 3) leave(widget.onHistory);
                                if (item.$1 == 2) openAnalysis();
                              },
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              item.$2.$1,
                              color: item.$1 == 1
                                  ? dashboardGreen
                                  : Colors.black,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.$2.$2,
                              style: TextStyle(
                                fontSize: 12,
                                color: item.$1 == 1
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
              : snapshot == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(error ?? 'Saldo belum tersedia.'),
                      TextButton(
                        onPressed: load,
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
                  children: [
                    Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: dashboardGreen,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: CustomPaint(
                        painter: const BalanceLeaves(),
                        child: Padding(
                          padding: const EdgeInsets.all(23),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'TOTAL SALDO',
                                      style: TextStyle(
                                        color: Color(0xFF91BDAC),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        letterSpacing: .6,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : editing
                                        ? save
                                        : beginEdit,
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      backgroundColor: Colors.white.withValues(
                                        alpha: .06,
                                      ),
                                      side: BorderSide(
                                        color: Colors.white.withValues(
                                          alpha: .26,
                                        ),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 6,
                                      ),
                                      minimumSize: const Size(60, 32),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      textStyle: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        height: 1.2,
                                      ),
                                    ),
                                    child: Text(
                                      busy
                                          ? 'Tunggu…'
                                          : editing
                                          ? 'Simpan'
                                          : 'Ubah',
                                    ),
                                  ),
                                  if (editing)
                                    TextButton(
                                      onPressed: busy || pending != null
                                          ? null
                                          : () => discard(),
                                      child: const Text(
                                        'Batal',
                                        style: TextStyle(color: Colors.white),
                                      ),
                                    ),
                                ],
                              ),
                              if (editing)
                                TextField(
                                  controller: amount,
                                  autofocus: true,
                                  readOnly: busy || pending != null,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        signed: true,
                                      ),
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                  decoration: const InputDecoration(
                                    prefixText: 'Rp ',
                                    prefixStyle: TextStyle(
                                      color: Colors.white,
                                      fontSize: 26,
                                    ),
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                  ),
                                )
                              else
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    rupiah(snapshot.balance),
                                    maxLines: 1,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 26,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 28),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${rupiah(snapshot.expense)} terpakai',
                                      style: const TextStyle(
                                        color: Color(0xFFD3E3DC),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      '${rupiah(editing ? original : snapshot.balance)} tersisa',
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(
                                        color: Color(0xFFD3E3DC),
                                        fontSize: 12,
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
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          error!,
                          style: const TextStyle(color: Color(0xFFB44738)),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text(
                      'Ringkasan ${months[snapshot.month.month - 1]} ${snapshot.month.year}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: dashboardInk,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _PeriodSummaryCard(
                            label: 'Pemasukan',
                            amount: snapshot.income,
                            color: const Color(0xFF267044),
                            icon: Icons.arrow_downward,
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: _PeriodSummaryCard(
                            label: 'Pengeluaran',
                            amount: snapshot.expense,
                            color: const Color(0xFFB44738),
                            icon: Icons.arrow_upward,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                    const Text(
                      'Rincian Pengeluaran',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${months[snapshot.month.month - 1]} ${snapshot.month.year}',
                      style: const TextStyle(
                        color: dashboardMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (snapshot.groups.isEmpty ||
                        BigInt.parse(snapshot.expense) == BigInt.zero)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text('Belum ada pengeluaran bulan ini.'),
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final donut = SizedBox.square(
                            dimension: 160,
                            child: CustomPaint(
                              painter: _BalanceDonut(snapshot),
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(22),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          rupiah(snapshot.expense),
                                          maxLines: 1,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      const Text(
                                        'terpakai',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                          final legend = Column(
                            children: [
                              for (final group in snapshot.groups)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: _color(group),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          group.name,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${group.percent.replaceAll('.', ',')}%',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: dashboardMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          );
                          return constraints.maxWidth < 340 ||
                                  MediaQuery.textScalerOf(context).scale(13) >
                                      17
                              ? Column(
                                  children: [
                                    donut,
                                    const SizedBox(height: 24),
                                    legend,
                                  ],
                                )
                              : Row(
                                  children: [
                                    donut,
                                    const SizedBox(width: 24),
                                    Expanded(child: legend),
                                  ],
                                );
                        },
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _PeriodSummaryCard extends StatelessWidget {
  const _PeriodSummaryCard({
    required this.label,
    required this.amount,
    required this.color,
    required this.icon,
  });
  final String label, amount;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 82),
    padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: dashboardMuted,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  rupiah(amount),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          width: 27,
          height: 27,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: .12),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
      ],
    ),
  );
}

Color _color(ExpenseGroup group) => switch (group.icon) {
  'more' => const Color(0xFFBD603A),
  'home' => const Color(0xFF47BDDB),
  'money_plus' => const Color(0xFF65C76A),
  _ => categoryAppearance(group.icon).ink,
};

class _BalanceDonut extends CustomPainter {
  const _BalanceDonut(this.data);
  final Dashboard data;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    var start = -math.pi / 2;
    for (final group in data.groups) {
      final sweep =
          double.parse(group.amount) / double.parse(data.expense) * math.pi * 2;
      canvas.drawArc(
        rect.deflate(10),
        start,
        sweep,
        false,
        Paint()
          ..color = _color(group)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 20,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_BalanceDonut oldDelegate) => oldDelegate.data != data;
}
