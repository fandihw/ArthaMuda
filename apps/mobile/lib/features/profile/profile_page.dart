import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';
import '../auth/session.dart';
import '../dashboard/dashboard_view.dart';

const _danger = Color(0xFFB44738);

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key, required this.token, required this.onBack});
  final String token;
  final VoidCallback onBack;
  @override
  ConsumerState<ProfilePage> createState() => _ProfileState();
}

class _ProfileState extends ConsumerState<ProfilePage> {
  String? email, error;
  bool loading = true, busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final next = await ref
          .read(repositoryProvider)
          .accountEmail(widget.token);
      if (mounted) {
        setState(() {
          email = next;
          loading = false;
        });
      }
    } on ApiFailure catch (e) {
      if (!mounted) return;
      if (e.code == 'INVALID_SESSION') {
        await ref.read(sessionProvider.notifier).invalidate(widget.token);
      } else {
        setState(() {
          loading = false;
          error = e.message;
        });
      }
    }
  }

  Future<void> logout() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(repositoryProvider).logout(widget.token);
      await ref.read(sessionProvider.notifier).invalidate(widget.token);
    } on ApiFailure catch (e) {
      if (!mounted) return;
      if (e.code == 'INVALID_SESSION') {
        await ref.read(sessionProvider.notifier).invalidate(widget.token);
      } else {
        setState(() {
          busy = false;
          error = 'Logout belum terkonfirmasi. Periksa koneksi dan coba lagi.';
        });
      }
    }
  }

  Future<void> remove() async {
    if (busy || email == null) return;
    setState(() => busy = true);
    final result = await showModalBottomSheet<_DeletionResult>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _DeleteAccount(token: widget.token, email: email!),
    );
    if (!mounted) return;
    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == _DeletionResult.deleted ? 'Akun dan data telah dihapus.' : 'Sesi tidak valid. Status penghapusan belum dapat dipastikan. Silakan masuk kembali.',
          ),
        ),
      );
      await ref.read(sessionProvider.notifier).invalidate(widget.token);
    } else {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(
          fontFamily: 'Inter',
          bodyColor: dashboardInk,
          displayColor: dashboardInk,
        ),
        colorScheme: theme.colorScheme.copyWith(primary: dashboardGreen),
      ),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !busy) widget.onBack();
        },
        child: Scaffold(
          backgroundColor: dashboardBackground,
          appBar: AppBar(
            backgroundColor: dashboardBackground,
            surfaceTintColor: Colors.transparent,
            toolbarHeight: 64,
            centerTitle: true,
            leading: IconButton(
              tooltip: 'Kembali',
              onPressed: busy ? null : widget.onBack,
              icon: const Icon(Icons.arrow_back),
            ),
            title: const Text(
              'Profil',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
            children: [
              const Center(
                child: CircleAvatar(
                  radius: 38,
                  backgroundColor: Color(0xFFE2F2E8),
                  child: Icon(
                    Icons.person_outline,
                    size: 42,
                    color: dashboardGreen,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Center(
                child: Text(
                  'Akun saya',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 6),
              const Center(
                child: Text(
                  'Kelola akun Artha Muda',
                  style: TextStyle(fontSize: 14, color: dashboardMuted),
                ),
              ),
              const SizedBox(height: 28),
              _card(
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      const Icon(Icons.mail_outline, color: dashboardGreen),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Email akun',
                              style: TextStyle(
                                fontSize: 12,
                                color: dashboardMuted,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (loading)
                              const LinearProgressIndicator()
                            else if (email != null)
                              SelectableText(
                                email!,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            else
                              TextButton(
                                onPressed: load,
                                child: const Text('Muat ulang email'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Pengaturan akun',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              _card(
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  leading: const Icon(Icons.logout, color: dashboardGreen),
                  title: const Text(
                    'Keluar akun',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Akhiri sesi di perangkat ini',
                    style: TextStyle(fontSize: 12, color: dashboardMuted),
                  ),
                  trailing: busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right, color: dashboardMuted),
                  onTap: busy ? null : logout,
                ),
              ),
              const SizedBox(height: 12),
              _card(
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  leading: const Icon(Icons.delete_outline, color: _danger),
                  title: const Text(
                    'Hapus akun',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: _danger,
                    ),
                  ),
                  subtitle: const Text(
                    'Hapus akun dan seluruh data pribadi',
                    style: TextStyle(fontSize: 12, color: dashboardMuted),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: _danger),
                  onTap: busy || email == null ? null : remove,
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(error!, style: const TextStyle(color: _danger)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(Widget child) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

enum _DeletionResult { deleted, sessionExpired }

class _DeleteAccount extends ConsumerStatefulWidget {
  const _DeleteAccount({required this.token, required this.email});
  final String token, email;
  @override
  ConsumerState<_DeleteAccount> createState() => _DeleteAccountState();
}

class _DeleteAccountState extends ConsumerState<_DeleteAccount> {
  final password = TextEditingController();
  final form = GlobalKey<FormState>();
  bool consent = false, busy = false, hidden = true;
  String? error;
  @override
  void dispose() {
    password.clear();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !consent || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(repositoryProvider)
          .deleteAccount(widget.token, password.text);
      if (mounted) Navigator.pop(context, _DeletionResult.deleted);
    } on ApiFailure catch (e) {
      if (!mounted) return;
      if (e.code == 'INVALID_SESSION') {
        Navigator.pop(context, _DeletionResult.sessionExpired);
        return;
      }
      setState(() {
        busy = false;
        error = switch (e.code) {
          'REAUTHENTICATION_FAILED' =>
            'Password saat ini salah. Periksa kembali password kamu.',
          'RATE_LIMITED' => 'Terlalu banyak percobaan. Tunggu beberapa saat sebelum mencoba lagi.',
          'VALIDATION_ERROR' => 'Periksa password dan konfirmasi penghapusan.',
          _ => 'Hasil penghapusan belum dapat dipastikan. Permintaan yang sudah diterima dapat tetap diproses. Periksa koneksi lalu coba lagi; menutup halaman tidak membatalkan permintaan yang telah dikirim.',
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(
      textTheme: Theme.of(context).textTheme.apply(
        fontFamily: 'Inter',
        bodyColor: dashboardInk,
        displayColor: dashboardInk,
      ),
      colorScheme: Theme.of(context).colorScheme
          .copyWith(primary: dashboardGreen),
    ),
    child: PopScope(
      canPop: !busy,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            24,
            20,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: CircleAvatar(
                    radius: 25,
                    backgroundColor: Color(0xFFFCEDE8),
                    child: Icon(
                      Icons.delete_forever_outlined,
                      color: _danger,
                      size: 28,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Hapus akun?',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.email,
                  style: const TextStyle(fontSize: 14, color: dashboardMuted),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Akun beserta seluruh catatan keuangan akan dihapus. Setelah penghapusan diotorisasi dan diterima, tindakan ini tidak dapat dibatalkan.',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: dashboardMuted,
                  ),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: password,
                  obscureText: hidden,
                  readOnly: busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'Password saat ini',
                    filled: true,
                    fillColor: dashboardBackground,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: hidden
                          ? 'Tampilkan password'
                          : 'Sembunyikan password',
                      onPressed: busy
                          ? null
                          : () => setState(() => hidden = !hidden),
                      icon: Icon(
                        hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (value) => value == null || value.isEmpty
                      ? 'Masukkan password saat ini.'
                      : null,
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: consent,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => consent = value ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'Saya memahami bahwa akun dan data saya akan dihapus permanen.',
                    style: TextStyle(fontSize: 13, height: 1.5),
                  ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      error!,
                      style: const TextStyle(color: _danger, fontSize: 13),
                    ),
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    onPressed: busy || !consent ? null : submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: _danger,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      busy ? 'Menghapus…' : 'Hapus akun secara permanen',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 52,
                  child: TextButton(
                    onPressed: busy ? null : () => Navigator.pop(context),
                    child: const Text(
                      'Batal',
                      style: TextStyle(color: dashboardGreen, fontSize: 15),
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
