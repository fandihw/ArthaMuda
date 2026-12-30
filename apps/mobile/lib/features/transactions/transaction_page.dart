import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../dashboard/dashboard_view.dart' show months, rupiah;
import '../../data/transaction_detail.dart';
import 'delete_confirmation.dart';
import '../history/history_page.dart';
import '../analysis/analysis_page.dart';
import '../balance/balance_page.dart';
import 'category_picker.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';
import '../auth/session.dart';

String _newKey() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return [
    hex.substring(0, 8),
    hex.substring(8, 12),
    hex.substring(12, 16),
    hex.substring(16, 20),
    hex.substring(20),
  ].join('-');
}

class TransactionPage extends ConsumerStatefulWidget {
  const TransactionPage({
    super.key,
    required this.categories,
    this.original,
    this.initialType = 'expense',
    this.onHome,
    this.onChanged,
  });
  final List<Category> categories;
  final TransactionDetail? original;
  final String initialType;
  final VoidCallback? onHome;
  final VoidCallback? onChanged;
  @override
  ConsumerState<TransactionPage> createState() => _TransactionPageState();
}

class _TransactionPageState extends ConsumerState<TransactionPage> {
  final form = GlobalKey<FormState>();
  final amount = TextEditingController(), note = TextEditingController();
  DateTime when = DateTime.now();
  String type = 'expense';
  String? parent, child, key, error;

  Map<String, String?>? pending;
  bool busy = false;
  bool deleting = false, stale = false, allowExit = false;
  bool get editing => widget.original != null;

  @override
  void initState() {
    super.initState();
    final original = widget.original;
    if (original != null) {
      amount.text = rupiah(original.amount).substring(2);
      note.text = original.note ?? '';
      type = original.type;
      parent = original.parent;
      child = original.child;
      when = DateTime.parse('${original.date}T${original.time}');
    } else {
      type = widget.initialType == 'income' ? 'income' : 'expense';
    }
  }

  bool get dirty {
    final original = widget.original;
    return original != null &&
        (type != original.type ||
            amount.text.replaceAll('.', '') != original.amount ||
            note.text != (original.note ?? '') ||
            parent != original.parent ||
            child != original.child ||
            date != original.date ||
            time != original.time);
  }

  Future<void> close({bool changed = false, bool home = false}) async {
    if (busy) return;
    if (!changed && editing && dirty && pending == null) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Buang perubahan?'),
          content: const Text('Perubahan belum disimpan.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Buang perubahan'),
            ),
          ],
        ),
      );
      if (!mounted || discard != true) return;
    }
    setState(() => allowExit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (changed || pending != null) widget.onChanged?.call();
      Navigator.pop(context, changed || pending != null);
      if (home) widget.onHome?.call();
    });
  }

  Future<void> remove() async {
    if (busy || stale || (pending != null && !deleting)) return;
    final confirmed = await confirmTransactionDeletion(
      context,
      widget.original!,
    );
    if (!mounted || confirmed != true) return;
    final token = ref.read(sessionProvider).value;
    if (token == null) return;
    setState(() {
      deleting = true;
      pending = const {};
      key ??= _newKey();
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(repositoryProvider)
          .changeTransaction(token, widget.original!, key!, null);
      if (!mounted) return;
      setState(() => busy = false);
      await close(changed: true);
    } on ApiFailure catch (e) {
      await mutationFailure(e, token);
    }
  }

  Future<void> mutationFailure(ApiFailure failure, String token) async {
    if (!mounted) return;
    if (failure.code == 'INVALID_SESSION') {
      await ref.read(sessionProvider.notifier).invalidate(token);
      if (!mounted) return;
      setState(() => busy = false);
      await close(changed: true);
      return;
    }
    setState(() {
      busy = false;
      if (failure.code == 'PRECONDITION_FAILED' ||
          failure.code == 'NOT_FOUND') {
        stale = true;
        error = 'Transaksi sudah berubah atau dihapus. Kembali ke Riwayat lalu buka data terbaru.';
      } else if (failure.code == 'VALIDATION_ERROR') {
        pending = null;
        key = null;
        deleting = false;
        error = 'Periksa kategori, nominal, dan tanggal. Tanggal maksimal hari ini menurut zona waktu akun.';
      } else {
        error = deleting
            ? 'Penghapusan belum terkonfirmasi. Tekan hapus untuk mencoba lagi.'
            : 'Penyimpanan belum terkonfirmasi. Tekan centang untuk mencoba lagi dengan isian yang sama.';
      }
    });
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  String two(int n) => n.toString().padLeft(2, '0');
  String get date => when.toIso8601String().split('T').first;
  String get time =>
      '${two(when.hour)}:${two(when.minute)}:${two(when.second)}';

  Future<void> save() async {
    if (busy || deleting || stale || !form.currentState!.validate()) return;
    final token = ref.read(sessionProvider).value;
    if (token == null) return;
    pending ??= Map.unmodifiable({
      'type': type,
      'amount_idr': int.parse(amount.text.replaceAll('.', '')).toString(),
      'category_id': parent,
      'subcategory_id': child,
      'note': note.text.trim().isEmpty ? null : note.text,
      'transaction_date': date,
      'transaction_time': time,
    });
    key ??= _newKey();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (editing) {
        await ref
            .read(repositoryProvider)
            .changeTransaction(token, widget.original!, key!, pending!);
        if (!mounted) return;
        setState(() => busy = false);
        await close(changed: true);
        return;
      }
      await ref
          .read(repositoryProvider)
          .createTransaction(token, key!, pending!);
      if (mounted) Navigator.pop(context, true);
    } on ApiFailure catch (e) {
      if (editing) {
        await mutationFailure(e, token);
        return;
      }
      if (!mounted) return;
      if (e.code == 'INVALID_SESSION') {
        await ref.read(sessionProvider.notifier).invalidate(token);
        if (mounted) Navigator.pop(context);
        return;
      }
      setState(() {
        busy = false;
        if (e.code == 'VALIDATION_ERROR') {
          pending = null;
          key = null;
          error = 'Periksa kategori dan tanggal. Tanggal paling akhir adalah hari ini menurut zona waktu akun.';
        } else {
          error = 'Penyimpanan belum terkonfirmasi. Coba lagi dengan isian yang sama.';
        }
      });
    }
  }

  Future<void> pickCategory() async {
    final selected = await showCategoryPicker(
      context,
      widget.categories,
      child ?? parent,
    );
    if (!mounted || selected == null) return;
    setState(() {
      parent = selected.parentId ?? selected.id;
      child = selected.parentId == null ? null : selected.id;
    });
  }

  Future<void> pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: when,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
    );
    if (!mounted || d == null) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(when),
    );
    if (!mounted) return;
    setState(
      () => when = DateTime(
        d.year,
        d.month,
        d.day,
        t?.hour ?? when.hour,
        t?.minute ?? when.minute,
      ),
    );
  }

  void navigate(int index) {
    if (busy) return;
    if (index == 1 || index == 2) {
      final token = ref.read(sessionProvider).value;
      if (token == null) return;
      var tab = index;
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (routeContext) => StatefulBuilder(
            builder: (_, update) {
              void home() {
                Navigator.pop(routeContext);
                close(home: true);
              }

              void select(int next) => update(() => tab = next);
              if (tab == 1) {
                return BalancePage(
                  token: token,
                  onBack: home,
                  onHistory: () => select(3),
                  onAnalysis: () => select(2),
                  onChanged: () => widget.onChanged?.call(),
                );
              }
              if (tab == 2) {
                return AnalysisPage(
                  token: token,
                  onHome: home,
                  onBalance: () => select(1),
                  onHistory: () => select(3),
                );
              }
              return HistoryPage(
                token: token,
                onBack: home,
                onBalance: () => select(1),
                onAnalysis: () => select(2),
                onChanged: widget.onChanged,
              );
            },
          ),
        ),
      );
      return;
    }
    if (editing && (index == 0 || index == 3)) {
      close(home: index == 0);
      return;
    }
    if (index == 0) {
      Navigator.pop(context);
      return;
    }
    if (index == 3) {
      final token = ref.read(sessionProvider).value;
      if (token == null) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (routeContext) => HistoryPage(
            token: token,
            onBack: () => Navigator.pop(routeContext),
            onChanged: widget.onChanged,
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${index == 1 ? 'Saldo' : 'Analisis'} belum tersedia.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locked = pending != null || stale;
    final selected = widget.categories
        .where((c) => c.id == (child ?? parent))
        .firstOrNull;
    final root = widget.categories.where((c) => c.id == parent).firstOrNull;
    final today = DateUtils.isSameDay(when, DateTime.now());
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(
          fontFamily: 'Inter',
          bodyColor: transactionInk,
          displayColor: transactionInk,
        ),
        colorScheme: theme.colorScheme.copyWith(
          primary: transactionGreen,
          surface: Colors.white,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
      child: PopScope(
        canPop: !busy && (!editing || allowExit),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !busy && editing) close();
        },
        child: Scaffold(
          backgroundColor: const Color(0xFFF7F8F5),
          appBar: AppBar(
            backgroundColor: const Color(0xFFF7F8F5),
            surfaceTintColor: Colors.transparent,
            centerTitle: !editing,
            titleSpacing: editing ? 0 : null,
            toolbarHeight: 64,
            leading: IconButton(
              tooltip: editing ? 'Batalkan perubahan' : 'Kembali',
              onPressed: busy ? null : () => close(),
              icon: Icon(
                editing ? Icons.close : Icons.arrow_back,
                color: transactionInk,
              ),
            ),
            title: Text(
              editing ? 'Ubah Riwayat Transaksi' : 'Catat Transaksi',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            actions: editing
                ? [
                    IconButton(
                      tooltip: 'Hapus transaksi',
                      onPressed: busy || stale || (pending != null && !deleting)
                          ? null
                          : remove,
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.black,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Simpan perubahan',
                      onPressed: busy || deleting || stale ? null : save,
                      icon: busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check, color: transactionInk),
                    ),
                  ]
                : null,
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
                        onTap: busy ? null : () => navigate(item.$1),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              item.$2.$1,
                              size: 24,
                              color: item.$1 == (editing ? 3 : 0)
                                  ? transactionGreen
                                  : Colors.black,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.$2.$2,
                              style: TextStyle(
                                fontSize: 12,
                                color: item.$1 == (editing ? 3 : 0)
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
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 60),
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 78,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2F2E8),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final option in [
                          ('income', 'Pemasukan', Icons.arrow_upward),
                          ('expense', 'Pengeluaran', Icons.arrow_downward),
                        ])
                          Expanded(
                            child: Material(
                              color: type == option.$1
                                  ? Colors.white
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: locked
                                    ? null
                                    : () => setState(() => type = option.$1),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      option.$3,
                                      color:
                                          type == option.$1 &&
                                              option.$1 == 'expense'
                                          ? const Color.fromARGB(
                                              255,
                                              116,
                                              27,
                                              21,
                                            )
                                          : type == option.$1
                                          ? const Color.fromARGB(
                                              255,
                                              21,
                                              88,
                                              48,
                                            )
                                          : transactionMuted,
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        option.$2,
                                        style: TextStyle(
                                          fontSize: 15,
                                          color:
                                              type == option.$1 &&
                                                  option.$1 == 'expense'
                                              ? const Color.fromARGB(
                                                  255,
                                                  116,
                                                  27,
                                                  21,
                                                )
                                              : type == option.$1
                                              ? const Color.fromARGB(
                                                  255,
                                                  21,
                                                  88,
                                                  48,
                                                )
                                              : transactionMuted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  _card(
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Masukkan Nominal Transaksi',
                            style: TextStyle(
                              color: transactionMuted,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: amount,
                            readOnly: locked,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              _RupiahInput(),
                            ],
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                            ),
                            decoration: const InputDecoration(
                              prefixIcon: Padding(
                                padding: EdgeInsets.only(right: 14),
                                child: Text(
                                  'Rp',
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700,
                                    color: transactionMuted,
                                  ),
                                ),
                              ),
                              prefixIconConstraints: BoxConstraints(
                                minWidth: 0,
                                minHeight: 0,
                              ),
                              hintText: '0',
                            ),
                            validator: (s) {
                              final n =
                                  int.tryParse((s ?? '').replaceAll('.', '')) ??
                                  0;
                              return n > 0 && n <= 999999999999
                                  ? null
                                  : 'Masukkan Rp1 sampai Rp999.999.999.999.';
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Kategori',
                        style: TextStyle(color: transactionMuted),
                      ),
                      TextButton(
                        onPressed: locked ? null : pickCategory,
                        child: const Text(
                          'Lihat semua',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  FormField<String>(
                    key: ValueKey(child ?? parent),
                    initialValue: parent,
                    validator: (_) => parent == null ? 'Pilih kategori.' : null,
                    builder: (field) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _card(
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: locked ? null : pickCategory,
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  CategoryBadge(
                                    name: selected?.name ?? '',
                                    parentName: root?.name,
                                    square: true,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Text(
                                      selected?.name ?? 'Pilih kategori',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const CircleAvatar(
                                    radius: 20,
                                    backgroundColor: Color(0xFFF0F8F3),
                                    child: Icon(
                                      Icons.sync_alt,
                                      color: transactionGreen,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (field.hasError)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              field.errorText!,
                              style: TextStyle(
                                color: theme.colorScheme.error,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Tanggal Transaksi',
                        style: TextStyle(color: transactionMuted),
                      ),
                      Text(
                        'Maks. Hari ini',
                        style: TextStyle(color: transactionMuted, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _card(
                    InkWell(
                      onTap: locked ? null : pickDate,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE7F3EB),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.calendar_today_outlined,
                                color: transactionGreen,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${today ? 'Hari ini, ' : ''}${when.day} ${months[when.month - 1].substring(0, 3)} ${when.year}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${two(when.hour)}:${two(when.minute)}',
                                    style: const TextStyle(
                                      color: transactionMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const CircleAvatar(
                              radius: 20,
                              backgroundColor: Color(0xFFF0F8F3),
                              child: Icon(
                                Icons.edit_calendar_outlined,
                                color: transactionGreen,
                                size: 22,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Catatan (Opsional)',
                    style: TextStyle(color: transactionMuted),
                  ),
                  const SizedBox(height: 12),
                  _card(
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: TextFormField(
                        controller: note,
                        readOnly: locked,
                        minLines: 4,
                        maxLines: 6,
                        style: const TextStyle(fontSize: 14),
                        decoration: const InputDecoration(
                          hintText: 'Tulis catatan transaksi',
                          hintStyle: TextStyle(color: Color(0xFF98A29E)),
                        ),
                        validator: (s) => (s ?? '').runes.length > 500
                            ? 'Catatan maksimal 500 karakter.'
                            : null,
                      ),
                    ),
                  ),
                  SizedBox(height: editing ? 16 : 88),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  if (stale)
                    TextButton(
                      onPressed: () => close(changed: true),
                      child: const Text('Kembali dan muat ulang Riwayat'),
                    ),
                  if (!editing)
                    SizedBox(
                      height: 58,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: transactionGreen,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: busy ? null : save,
                        child: Text(
                          busy
                              ? 'Menyimpan…'
                              : locked
                              ? 'Coba lagi'
                              : 'Simpan Transaksi',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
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
    );
  }

  Widget _card(Widget child) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class _RupiahInput extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    final formatted = raw.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    final before = newValue.selection.extentOffset.clamp(0, raw.length);
    final suffixLength = raw.length - before;
    var offset = formatted.length;
    var digits = 0;
    while (offset > 0 && digits < suffixLength) {
      offset--;
      if (formatted[offset] != '.') digits++;
    }
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
