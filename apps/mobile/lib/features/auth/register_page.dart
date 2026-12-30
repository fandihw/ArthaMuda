import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';
import 'auth_components.dart';
import 'platform_timezone.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});
  @override
  ConsumerState<RegisterPage> createState() => _RegisterState();
}

class _RegisterState extends ConsumerState<RegisterPage> {
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false, showPassword = false, done = false;
  String? emailError, passwordError, serviceError;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final address = email.text.trim();
    final pass = password.text;
    setState(() {
      emailError = _emailPattern.hasMatch(address)
          ? null
          : 'Masukkan email yang valid.';
      passwordError = pass.runes.length >= 8
          ? null
          : 'Password minimal 8 karakter.';
      serviceError = null;
    });
    if (emailError != null || passwordError != null) return;
    setState(() => busy = true);
    try {
      final timezone = await deviceTimezone();
      await ref
          .read(repositoryProvider)
          .registerAccount(address, pass, timezone);
      if (mounted) setState(() => done = true);
    } on ApiFailure catch (e) {
      if (mounted) {
        setState(
          () => serviceError = e.code == 'VALIDATION_ERROR'
              ? 'Periksa kembali email dan password.'
              : e.message,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => serviceError = 'Pendaftaran belum berhasil. Silakan coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (done) {
      return AuthSuccessView(
        title: 'Akun Berhasil\ndibuat',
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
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
                                    SizedBox(height: height * 112 / 852),
                                    const Text(
                                      'Buat Akun',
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
                                        horizontal: 32,
                                      ),
                                      child: Text(
                                        'Mulai perjalanan finansial tenangmu bersama ArthaMuda',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Color(0xccffffff),
                                          fontSize: 13.5,
                                          height: 21 / 13.5,
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: height * 102 / 852),
                                    Container(
                                      margin: EdgeInsets.only(
                                        left: margin,
                                        right: margin - width / 393,
                                      ),
                                      child: AuthCard(
                                        child: AutofillGroup(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              AuthLabeledField(
                                                label: 'Email',
                                                controller: email,
                                                hint: 'email@gmail.com',
                                                symbol: 'profile',
                                                keyboardType:
                                                    TextInputType.emailAddress,
                                                textInputAction:
                                                    TextInputAction.next,
                                                autofillHints: const [
                                                  AutofillHints.email,
                                                ],
                                                errorText: emailError,
                                                onChanged: (_) {
                                                  if (emailError != null ||
                                                      serviceError != null) {
                                                    setState(() {
                                                      emailError = null;
                                                      serviceError = null;
                                                    });
                                                  }
                                                },
                                              ),
                                              const SizedBox(height: 14),
                                              AuthLabeledField(
                                                label: 'Password',
                                                controller: password,
                                                hint: 'Buat Password',
                                                symbol: 'lock',
                                                obscureText: !showPassword,
                                                onTogglePassword: () =>
                                                    setState(
                                                      () => showPassword =
                                                          !showPassword,
                                                    ),
                                                textInputAction:
                                                    TextInputAction.done,
                                                autofillHints: const [
                                                  AutofillHints.newPassword,
                                                ],
                                                errorText: passwordError,
                                                onSubmitted: (_) => submit(),
                                                onChanged: (_) {
                                                  if (passwordError != null ||
                                                      serviceError != null) {
                                                    setState(() {
                                                      passwordError = null;
                                                      serviceError = null;
                                                    });
                                                  }
                                                },
                                              ),
                                              if (serviceError != null)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        top: 12,
                                                      ),
                                                  child: Text(
                                                    serviceError!,
                                                    style: const TextStyle(
                                                      color: authError,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ),
                                              const SizedBox(height: 18),
                                              SizedBox(
                                                height: 52,
                                                child: FilledButton(
                                                  style:
                                                      authPrimaryButtonStyle(),
                                                  onPressed: busy
                                                      ? null
                                                      : submit,
                                                  child: Text(
                                                    busy
                                                        ? 'Memproses…'
                                                        : 'Daftar',
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: height * 132 / 852),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Text(
                                          'Sudah punya akun?',
                                          style: TextStyle(
                                            color: authMuted,
                                            fontSize: 14,
                                          ),
                                        ),
                                        TextButton(
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                            ),
                                            minimumSize: const Size(0, 48),
                                            foregroundColor: authGreen,
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          onPressed: () =>
                                              Navigator.of(context).pop(),
                                          child: const Text(
                                            'Masuk',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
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
    );
  }
}
