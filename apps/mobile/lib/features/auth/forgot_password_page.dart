import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';
import 'auth_components.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final _codePattern = RegExp(r'^[0-9]{6}$');

enum _ResetStep { email, otp, success }

class ForgotPasswordPage extends ConsumerStatefulWidget {
  const ForgotPasswordPage({super.key});
  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordState();
}

class _ForgotPasswordState extends ConsumerState<ForgotPasswordPage> {
  final email = TextEditingController();
  final code = TextEditingController();
  final password = TextEditingController();
  final confirmPassword = TextEditingController();
  _ResetStep step = _ResetStep.email;
  bool busy = false, showPassword = false, showConfirm = false;
  String? emailError, otpError, passwordError, confirmError, generalError;
  String? notice, resetToken;
  int countdown = 0;
  Timer? timer;

  @override
  void dispose() {
    timer?.cancel();
    email.dispose();
    code.dispose();
    password.dispose();
    confirmPassword.dispose();
    super.dispose();
  }

  void startCountdown(int seconds) {
    timer?.cancel();
    final value = seconds > 0 ? seconds : 0;
    setState(() => countdown = value);
    if (value == 0) return;
    timer = Timer.periodic(const Duration(seconds: 1), (tick) {
      if (!mounted) {
        tick.cancel();
        return;
      }
      if (countdown <= 1) {
        tick.cancel();
        setState(() => countdown = 0);
      } else {
        setState(() => countdown--);
      }
    });
  }

  Future<void> requestCode({bool resend = false}) async {
    if (busy) return;
    if (resend && countdown > 0) return;
    final address = email.text.trim();
    if (!resend) {
      setState(() {
        emailError = _emailPattern.hasMatch(address)
            ? null
            : 'Masukkan email yang valid.';
        generalError = null;
      });
      if (emailError != null) return;
    }
    setState(() {
      busy = true;
      generalError = null;
    });
    try {
      final seconds = await ref
          .read(repositoryProvider)
          .requestPasswordReset(address);
      if (!mounted) return;
      if (resend) {
        code.clear();
        resetToken = null;
        otpError = null;
        setState(() => notice = 'Kode baru dikirim. Gunakan kode terbaru.');
      } else {
        resetToken = null;
        code.clear();
        password.clear();
        confirmPassword.clear();
        otpError = null;
        passwordError = null;
        confirmError = null;
        setState(() {
          step = _ResetStep.otp;
          notice = 'Jika email terdaftar, kode verifikasi akan dikirim.';
        });
      }
      startCountdown(seconds);
    } on ApiFailure catch (e) {
      if (!mounted) return;
      setState(
        () => generalError = e.code == 'VALIDATION_ERROR'
            ? 'Masukkan email yang valid.'
            : e.message,
      );
      if (e.code == 'RATE_LIMITED' && e.retryAfterSeconds != null) {
        startCountdown(e.retryAfterSeconds!);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => generalError = 'Permintaan belum terkirim. Silakan coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> resetPassword() async {
    if (busy) return;
    final enteredCode = code.text;
    final newPassword = password.text;
    final confirmation = confirmPassword.text;
    setState(() {
      otpError = _codePattern.hasMatch(enteredCode)
          ? null
          : 'Masukkan kode 6 digit.';
      passwordError = newPassword.runes.length >= 8
          ? null
          : 'Password minimal 8 karakter.';
      confirmError = confirmation == newPassword
          ? null
          : 'Konfirmasi password tidak cocok.';
      generalError = null;
    });
    if (otpError != null || passwordError != null || confirmError != null) {
      return;
    }
    setState(() => busy = true);
    try {
      final repo = ref.read(repositoryProvider);
      resetToken ??= await repo.verifyPasswordReset(
        email.text.trim(),
        enteredCode,
      );
      await repo.completePasswordReset(resetToken!, newPassword);
      if (!mounted) return;
      timer?.cancel();
      code.clear();
      password.clear();
      confirmPassword.clear();
      resetToken = null;
      setState(() {
        step = _ResetStep.success;
        countdown = 0;
        notice = null;
        otpError = null;
        passwordError = null;
        confirmError = null;
        generalError = null;
      });
    } on ApiFailure catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'VERIFICATION_CODE_INVALID':
          setState(
            () => otpError = 'Kode tidak valid atau sudah tidak berlaku.',
          );
        case 'RESET_TOKEN_INVALID':
          resetToken = null;
          setState(
            () => generalError =
                'Otorisasi reset sudah tidak berlaku. Minta kode baru.',
          );
        case 'VALIDATION_ERROR':
          setState(
            () => generalError =
                'Periksa password baru. Password minimal 8 karakter.',
          );
        case 'RATE_LIMITED':
          setState(() => generalError = e.message);
          if (e.retryAfterSeconds != null) {
            startCountdown(e.retryAfterSeconds!);
          }
        default:
          setState(
            () => generalError = resetToken == null ? e.message : 'Password belum berhasil disimpan. Tekan Reset Password untuk mencoba lagi.',
          );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => generalError = resetToken == null
              ? 'Permintaan belum berhasil. Silakan coba lagi.'
              : 'Password belum berhasil disimpan. Tekan Reset Password untuk mencoba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void backToEmail() {
    timer?.cancel();
    resetToken = null;
    code.clear();
    setState(() {
      step = _ResetStep.email;
      countdown = 0;
      notice = null;
      generalError = null;
      otpError = null;
      passwordError = null;
      confirmError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (step == _ResetStep.success) {
      return AuthSuccessView(
        title: 'Atur Ulang Sandi\nBerhasil',
        message: 'Kata sandi akun Anda telah diperbarui. Silakan masuk kembali menggunakan kata sandi yang baru.',
        buttonLabel: 'Kembali ke Login',
        onBack: () => Navigator.of(context).pop(),
      );
    }
    final media = MediaQuery.of(context);
    final height = math.max(
      736.0,
      media.size.height - media.padding.top - media.padding.bottom,
    );
    final theme = Theme.of(context);
    return PopScope(
      canPop: step == _ResetStep.email,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && step == _ResetStep.otp) backToEmail();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: authHeader,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: authBackground,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: Theme(
          data: theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: 'Inter'),
          ),
          child: Scaffold(
            backgroundColor: authBackground,
            body: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: media.padding.top,
                  child: const ColoredBox(color: authHeader),
                ),
                SafeArea(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = math.min(constraints.maxWidth, 500.0);
                      final margin = width * 34 / 393;
                      final gap = step == _ResetStep.email ? 150.0 : 105.0;
                      return SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: SizedBox(
                          width: constraints.maxWidth,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: AuthBackdrop(
                                    headerHeight: height * 267 / 852,
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.topCenter,
                                child: SizedBox(
                                  width: width,
                                  child: Column(
                                    children: [
                                      SizedBox(height: height * 108 / 852),
                                      const Text(
                                        'Lupa Password',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 26,
                                          fontWeight: FontWeight.w700,
                                          height: 33 / 26,
                                          letterSpacing: -.65,
                                        ),
                                      ),
                                      const SizedBox(height: 7),
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 28,
                                        ),
                                        child: Text(
                                          'Masukkan email akun Anda. Kode OTP akan dikirim untuk reset password.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Color(0xccffffff),
                                            fontSize: 13.5,
                                            height: 21 / 13.5,
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: height * gap / 852),
                                      Container(
                                        margin: EdgeInsets.only(
                                          left: margin,
                                          right: margin - width / 393,
                                        ),
                                        child: AuthCard(
                                          child: step == _ResetStep.email
                                              ? _emailForm()
                                              : _otpForm(),
                                        ),
                                      ),
                                      if (notice != null)
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            34,
                                            14,
                                            34,
                                            0,
                                          ),
                                          child: Text(
                                            notice!,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              height: 1.4,
                                              color: authMuted,
                                            ),
                                          ),
                                        ),
                                      SizedBox(height: height * 40 / 852),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emailForm() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AuthLabeledField(
        label: 'Email',
        controller: email,
        hint: 'email@gmail.com',
        symbol: 'profile',
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.email],
        errorText: emailError,
        onSubmitted: (_) => requestCode(),
        onChanged: (_) {
          if (emailError != null || generalError != null) {
            setState(() {
              emailError = null;
              generalError = null;
            });
          }
        },
      ),
      if (generalError != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            generalError!,
            style: const TextStyle(color: authError, fontSize: 13),
          ),
        ),
      const SizedBox(height: 22),
      SizedBox(
        height: 52,
        child: FilledButton(
          style: authPrimaryButtonStyle(),
          onPressed: busy ? null : requestCode,
          child: Text(busy ? 'Mengirim…' : 'Kirim Kode OTP'),
        ),
      ),
    ],
  );

  Widget _otpForm() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Kode OTP',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: authInk,
        ),
      ),
      const SizedBox(height: 8),
      _OtpField(
        controller: code,
        errorText: otpError,
        onChanged: (_) {
          if (otpError != null || generalError != null) {
            setState(() {
              otpError = null;
              generalError = null;
            });
          }
        },
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: const Size(0, 40),
            foregroundColor: authGreen,
            disabledForegroundColor: authMuted,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: busy || countdown > 0
              ? null
              : () => requestCode(resend: true),
          child: Text(
            countdown > 0 ? 'Kirim Ulang (${countdown}s)' : 'Kirim Ulang',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      const SizedBox(height: 14),
      AuthLabeledField(
        label: 'Password Baru',
        controller: password,
        hint: 'Buat Password Baru',
        symbol: 'lock',
        obscureText: !showPassword,
        onTogglePassword: () => setState(() => showPassword = !showPassword),
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.newPassword],
        errorText: passwordError,
        onChanged: (_) {
          if (passwordError != null || generalError != null) {
            setState(() {
              passwordError = null;
              generalError = null;
            });
          }
        },
      ),
      const SizedBox(height: 14),
      AuthLabeledField(
        label: 'Konfirmasi Password Baru',
        controller: confirmPassword,
        hint: 'Konfirmasi Password Baru',
        symbol: 'lock',
        obscureText: !showConfirm,
        onTogglePassword: () => setState(() => showConfirm = !showConfirm),
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.newPassword],
        errorText: confirmError,
        onSubmitted: (_) => resetPassword(),
        onChanged: (_) {
          if (confirmError != null || generalError != null) {
            setState(() {
              confirmError = null;
              generalError = null;
            });
          }
        },
      ),
      if (generalError != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            generalError!,
            style: const TextStyle(color: authError, fontSize: 13),
          ),
        ),
      const SizedBox(height: 22),
      SizedBox(
        height: 52,
        child: FilledButton(
          style: authPrimaryButtonStyle(),
          onPressed: busy ? null : resetPassword,
          child: Text(busy ? 'Memproses…' : 'Reset Password'),
        ),
      ),
    ],
  );
}

class _OtpField extends StatelessWidget {
  const _OtpField({required this.controller, this.errorText, this.onChanged});
  final TextEditingController controller;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 50,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, _) {
                    final text = value.text;
                    return Row(
                      children: [
                        for (var i = 0; i < 6; i++) ...[
                          if (i > 0) const SizedBox(width: 7),
                          Expanded(
                            child: Container(
                              height: 50,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0xfffbfcfb),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: i == text.length
                                      ? authGreen
                                      : authBorder,
                                  width: i == text.length ? 1.4 : 1,
                                ),
                              ),
                              child: Text(
                                i < text.length ? text[i] : '',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: authInk,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
            Positioned.fill(
              child: TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: const [AutofillHints.oneTimeCode],
                onChanged: onChanged,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                maxLength: 6,
                showCursor: false,
                enableInteractiveSelection: false,
                style: const TextStyle(
                  color: Colors.transparent,
                  fontSize: 1,
                  height: 1,
                ),
                decoration: const InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
      ),
      if (errorText != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            errorText!,
            style: const TextStyle(color: authError, fontSize: 12),
          ),
        ),
    ],
  );
}
