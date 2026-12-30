import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/dashboard.dart';
import '../transactions/category_picker.dart';

String rupiah(String value) {
  final digits = value.replaceFirst('-', '');
  final grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return '${value.startsWith('-') ? '−' : ''}Rp$grouped';
}

const months = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];
const dashboardGreen = Color(0xff234d40);
const dashboardInk = Color(0xff172820);
const dashboardMuted = Color(0xff56645d);
const dashboardBackground = Color(0xfff7f8f5);

({Color ink, Color background, IconData icon}) categoryAppearance(
  String? key,
) => switch (key) {
  'food' => (
    ink: const Color(0xffb83134),
    background: const Color(0xffffc3c4),
    icon: Icons.restaurant,
  ),
  'car' => (
    ink: const Color(0xff5b656d),
    background: const Color(0xffdbdbdb),
    icon: Icons.directions_car_filled,
  ),
  'bag' => (
    ink: const Color(0xffb18bff),
    background: const Color(0xffece3ff),
    icon: Icons.shopping_bag,
  ),
  'document' => (
    ink: const Color(0xffb09300),
    background: const Color(0xfffff6a7),
    icon: Icons.receipt_long,
  ),
  'clapperboard' => (
    ink: const Color(0xffffb819),
    background: const Color(0xfffff3d7),
    icon: Icons.movie,
  ),
  'money' || 'money_plus' => (
    ink: const Color(0xff5b6aa9),
    background: const Color(0xffc5ccff),
    icon: Icons.payments,
  ),
  'heart' => (
    ink: const Color(0xffad456b),
    background: const Color(0xfffbe3eb),
    icon: Icons.favorite,
  ),
  'book' => (
    ink: const Color(0xff7860a5),
    background: const Color(0xffece3ff),
    icon: Icons.menu_book,
  ),
  'home' => (
    ink: const Color(0xff367f88),
    background: const Color(0xffdff1f3),
    icon: Icons.home,
  ),
  _ => (
    ink: dashboardGreen,
    background: const Color(0xffe8f4eb),
    icon: Icons.category,
  ),
};

class DashboardView extends StatelessWidget {
  const DashboardView({
    super.key,
    required this.data,
    this.onHistory,
    this.onBalance,
    this.onIncome,
    this.onExpense,
    this.onExpenseCategories,
  });
  final Dashboard data;
  final VoidCallback? onHistory,
      onBalance,
      onIncome,
      onExpense,
      onExpenseCategories;

  String transactionDate(String iso) {
    final date = DateTime.parse(iso);
    return '${date.day} ${months[date.month - 1].substring(0, 3)} ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    const heading = TextStyle(
      fontSize: 16,
      height: 1.5,
      fontWeight: FontWeight.w600,
      color: dashboardInk,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        GestureDetector(
          onTap: onBalance,
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: 118,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: dashboardGreen,
              borderRadius: BorderRadius.circular(26),
            ),
            child: CustomPaint(
              painter: const BalanceLeaves(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(23, 23, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'TOTAL SALDO',
                            style: TextStyle(
                              color: Color(0xff91bdac),
                              fontSize: 12,
                              height: 16 / 12,
                              fontWeight: FontWeight.w500,
                              letterSpacing: .6,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: onBalance,
                          borderRadius: BorderRadius.circular(8),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Text(
                                  'Buka Saldo',
                                  style: TextStyle(
                                    color: Color(0xff91bdac),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                SizedBox(width: 3),
                                Icon(
                                  Icons.chevron_right,
                                  size: 16,
                                  color: Color(0xff91bdac),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Flexible(
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          rupiah(data.balance),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            height: 34 / 26,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.65,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 21),
        Row(
          children: [
            Expanded(
              child: _SummaryCard(
                label: 'Pemasukan',
                amount: data.income,
                income: true,
                onTap: onIncome,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: _SummaryCard(
                label: 'Pengeluaran',
                amount: data.expense,
                income: false,
                onTap: onExpense,
              ),
            ),
          ],
        ),
        const SizedBox(height: 21),
        Semantics(
          button: onExpenseCategories != null,
          label: onExpenseCategories == null
              ? null
              : 'Pengeluaran per kategori, buka Saldo',
          child: GestureDetector(
            onTap: onExpenseCategories,
            behavior: HitTestBehavior.opaque,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Pengeluaran per kategori', style: heading),
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 9),
                  child: Text(
                    '${months[data.month.month - 1]} ${data.month.year}',
                    style: const TextStyle(
                      fontSize: 10,
                      height: 14 / 10,
                      color: dashboardMuted,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.only(top: 35),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    children: [
                      if (data.groups.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 30),
                          child: Text(
                            'Belum ada pengeluaran bulan ini.',
                            style: TextStyle(
                              color: dashboardMuted,
                              fontSize: 12,
                            ),
                          ),
                        )
                      else ...[
                        SizedBox.square(
                          dimension: 168,
                          child: CustomPaint(
                            painter: _Donut(data),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 22,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'Total Keluar',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: dashboardMuted,
                                        height: 1.5,
                                      ),
                                    ),
                                    const SizedBox(height: 7),
                                    FittedBox(
                                      child: Text(
                                        rupiah(data.expense),
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: dashboardInk,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      '${data.groups.length} Kategori',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xff08362a),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 26),
                        for (final group in data.groups)
                          _DashboardRow(
                            padding: const EdgeInsets.all(16),
                            name: group.name,
                            detail:
                                '${group.percent.replaceAll('.', ',')}% dari pengeluaran',
                            amount: '- ${rupiah(group.amount)}',
                            minimumHeight: 70,
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 19),
        Row(
          children: [
            const Expanded(child: Text('Transaksi terbaru', style: heading)),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xff08362a),
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 48),
              ),
              onPressed: onHistory,
              child: const Row(
                children: [
                  Text(
                    'Lihat Semua',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  Icon(Icons.chevron_right, size: 16),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 1),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: data.recent.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Belum ada transaksi.',
                    style: TextStyle(fontSize: 12, color: dashboardMuted),
                  ),
                )
              : Column(
                  children: [
                    for (final transaction in data.recent)
                      _DashboardRow(
                        padding: const EdgeInsets.all(16),
                        name: transaction.subcategory ?? transaction.category,
                        badgeName:
                            transaction.subcategory ?? transaction.category,
                        badgeParentName: transaction.subcategory == null
                            ? null
                            : transaction.category,
                        detail: [
                          if (transaction.note?.trim().isNotEmpty == true)
                            transaction.note!,
                          '${transactionDate(transaction.date)}, ${transaction.time.substring(0, 5)}',
                        ].join(' · '),
                        amount:
                            '${transaction.income ? '+' : '−'}${rupiah(transaction.amount)}',
                        income: transaction.income,
                        minimumHeight: 78,
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.amount,
    required this.income,
    this.onTap,
  });
  final String label, amount;
  final bool income;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = income ? const Color(0xff267044) : const Color(0xffb44738);
    return Semantics(
      button: onTap != null,
      label: onTap == null ? null : '$label, catat transaksi',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          constraints: const BoxConstraints(minHeight: 91),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Stack(
            children: [
              Positioned(
                top: 9,
                right: 17,
                child: Container(
                  width: 27,
                  height: 27,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: income
                        ? const Color(0xffe8f4eb)
                        : const Color(0xfffcede8),
                  ),
                  child: Icon(
                    income ? Icons.arrow_downward : Icons.arrow_upward,
                    size: 21,
                    color: color,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 26, 12, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        color: dashboardMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      rupiah(amount),
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.5,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardRow extends StatelessWidget {
  const _DashboardRow({
    required this.name,
    required this.detail,
    required this.amount,
    required this.minimumHeight,
    this.badgeName,
    this.badgeParentName,
    this.income = false,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 0, 8),
  });
  final String name, detail, amount;
  final String? badgeName, badgeParentName;
  final bool income;
  final double minimumHeight;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minimumHeight),
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            CategoryBadge(
              name: badgeName ?? name,
              parentName: badgeParentName,
              square: true,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                      color: dashboardInk,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: const TextStyle(
                      fontSize: 10,
                      height: 2,
                      color: dashboardMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 32),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  amount,
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12,
                    height: 2,
                    fontWeight: FontWeight.w600,
                    color: income ? const Color(0xff20a119) : dashboardInk,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BalanceLeaves extends CustomPainter {
  const BalanceLeaves();
  @override
  void paint(Canvas canvas, Size size) {
    final right = size.width;
    canvas.drawPath(
      Path()
        ..moveTo(right - 111, 45)
        ..cubicTo(right - 61, 44, right - 22, 88, right - 12, 132)
        ..cubicTo(right - 67, 119, right - 99, 90, right - 111, 45),
      Paint()..color = const Color(0x1affffff),
    );
    canvas.drawPath(
      Path()
        ..moveTo(right - 141, 73)
        ..cubicTo(right - 88, 83, right - 58, 111, right - 37, 151)
        ..cubicTo(right - 100, 137, right - 122, 115, right - 141, 73),
      Paint()..color = const Color(0x0fffffff),
    );
    canvas.drawPath(
      Path()
        ..moveTo(right - 79, 26)
        ..cubicTo(right - 28, 36, right + 12, 70, right + 20, 130)
        ..cubicTo(right - 40, 111, right - 66, 75, right - 79, 26),
      Paint()..color = const Color(0x0affffff),
    );
  }

  @override
  bool shouldRepaint(BalanceLeaves old) => false;
}

class _Donut extends CustomPainter {
  _Donut(this.data);
  final Dashboard data;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = (Offset.zero & size).deflate(9.6);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 19.2
      ..strokeCap = StrokeCap.round;
    double start = -math.pi / 2;
    for (final group in data.groups) {
      final angle =
          2 *
          math.pi *
          (double.parse(group.amount) / double.parse(data.expense));
      canvas.drawArc(
        bounds,
        start,
        angle,
        false,
        pen..color = categoryBadgeAppearance(group.name).ink,
      );
      start += angle;
    }
  }

  @override
  bool shouldRepaint(_Donut old) => old.data != data;
}
