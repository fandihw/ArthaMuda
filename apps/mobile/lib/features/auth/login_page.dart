import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';
import 'forgot_password_page.dart';
import 'register_page.dart';
import 'session.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginState();
}

class _LoginState extends ConsumerState<LoginPage> {
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false;
  bool showPassword = false;
  String? error;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    if (email.text.trim().isEmpty || password.text.isEmpty) {
      setState(() => error = 'Isi email dan password.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .login(email.text.trim(), password.text);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : 'Gagal membuka sesi. Coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  InputDecoration fieldDecoration(
    String hint,
    String symbol,
  ) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(
      color: Color(0xff717975),
      fontSize: 16,
      letterSpacing: -.65,
    ),
    filled: true,
    fillColor: const Color(0xfff9faf8),
    contentPadding: const EdgeInsets.symmetric(vertical: 15),
    prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 24),
    prefixIcon: Padding(
      padding: const EdgeInsets.only(left: 13, right: 10),
      child: CustomPaint(size: const Size(24, 24), painter: _LoginIcon(symbol)),
    ),
    suffixIcon: symbol == 'lock'
        ? IconButton(
            tooltip: showPassword
                ? 'Sembunyikan password'
                : 'Tampilkan password',
            onPressed: () => setState(() => showPassword = !showPassword),
            icon: Icon(
              showPassword
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 15,
              color: const Color(0xff234d40),
            ),
          )
        : null,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Color(0xffe3e8e4)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Color(0xffe3e8e4)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Color(0xff234d40), width: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = math.max(
      736.0,
      media.size.height - media.padding.top - media.padding.bottom,
    );
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xff13352a),
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Color(0xfff7f8f5),
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Theme(
        data: theme.copyWith(
          textTheme: theme.textTheme.apply(fontFamily: 'Inter'),
        ),
        child: Scaffold(
          backgroundColor: const Color(0xfff7f8f5),
          body: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: media.padding.top,
                child: const ColoredBox(color: Color(0xff13352a)),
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
                                painter: _LoginBackdrop(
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
                                    SizedBox(height: height * 115 / 852),
                                    const Text(
                                      'Selamat Datang',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w700,
                                        height: 33 / 26,
                                        letterSpacing: -.65,
                                      ),
                                    ),
                                    const SizedBox(height: 7),
                                    const Text(
                                      'Masuk untuk mencatat keuanganmu',
                                      style: TextStyle(
                                        color: Color(0xccffffff),
                                        fontSize: 13.5,
                                        height: 21 / 13.5,
                                      ),
                                    ),
                                    SizedBox(height: height * 195 / 852 - 61),
                                    Container(
                                      margin: EdgeInsets.only(
                                        left: margin,
                                        right: margin - width / 393,
                                      ),
                                      padding: const EdgeInsets.fromLTRB(
                                        20,
                                        21,
                                        20,
                                        21,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(24),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Color(0x12172820),
                                            offset: Offset(0, 10),
                                            blurRadius: 30,
                                          ),
                                        ],
                                      ),
                                      child: AutofillGroup(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            TextField(
                                              controller: email,
                                              decoration: fieldDecoration(
                                                'Email',
                                                'profile',
                                              ),
                                              style: const TextStyle(
                                                fontSize: 16,
                                                letterSpacing: -.65,
                                              ),
                                              keyboardType:
                                                  TextInputType.emailAddress,
                                              textInputAction:
                                                  TextInputAction.next,
                                              autofillHints: const [
                                                AutofillHints.username,
                                              ],
                                              autocorrect: false,
                                            ),
                                            const SizedBox(height: 16),
                                            TextField(
                                              controller: password,
                                              decoration: fieldDecoration(
                                                'Password',
                                                'lock',
                                              ),
                                              style: const TextStyle(
                                                fontSize: 16,
                                                letterSpacing: -.65,
                                              ),
                                              obscureText: !showPassword,
                                              autocorrect: false,
                                              enableSuggestions: false,
                                              autofillHints: const [
                                                AutofillHints.password,
                                              ],
                                              onSubmitted: (_) => submit(),
                                            ),
                                            Align(
                                              alignment: Alignment.centerRight,
                                              child: SizedBox(
                                                height: 40,
                                                child: TextButton(
                                                  style: TextButton.styleFrom(
                                                    padding: EdgeInsets.zero,
                                                    foregroundColor:
                                                        const Color(0xff234d40),
                                                    minimumSize: const Size(
                                                      0,
                                                      40,
                                                    ),
                                                    tapTargetSize:
                                                        MaterialTapTargetSize
                                                            .shrinkWrap,
                                                  ),
                                                  onPressed: () =>
                                                      Navigator.of(
                                                        context,
                                                      ).push(
                                                        MaterialPageRoute<void>(
                                                          builder: (_) =>
                                                              const ForgotPasswordPage(),
                                                        ),
                                                      ),
                                                  child: const Text(
                                                    'Lupa Kata Sandi?',
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            if (error != null)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 12,
                                                ),
                                                child: Text(
                                                  error!,
                                                  style: const TextStyle(
                                                    color: Color(0xffa32626),
                                                    fontSize: 13,
                                                  ),
                                                ),
                                              ),
                                            SizedBox(
                                              height: 52,
                                              child: FilledButton(
                                                style: FilledButton.styleFrom(
                                                  backgroundColor: const Color(
                                                    0xff234d40,
                                                  ),
                                                  foregroundColor: Colors.white,
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          16,
                                                        ),
                                                  ),
                                                ),
                                                onPressed: busy ? null : submit,
                                                child: Text(
                                                  busy ? 'Memproses…' : 'Masuk',
                                                  style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: -.65,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      height: math.max(
                                        40,
                                        height * 140 / 852 - 13,
                                      ),
                                    ),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Text(
                                          'Belum punya akun?',
                                          style: TextStyle(
                                            color: Color(0xff56645d),
                                            fontSize: 14,
                                          ),
                                        ),
                                        TextButton(
                                          style: TextButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            minimumSize: const Size(0, 48),
                                            foregroundColor: const Color(
                                              0xff234d40,
                                            ),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          onPressed: () => Navigator.of(context)
                                              .push(
                                                MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      const RegisterPage(),
                                                ),
                                              ),
                                          child: const Text(
                                            'Buat akun',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: height * 102 / 852),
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

class _LoginBackdrop extends CustomPainter {
  const _LoginBackdrop({required this.headerHeight});
  final double headerHeight;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..lineTo(0, headerHeight - 30)
      ..quadraticBezierTo(
        size.width / 2,
        headerHeight + 30,
        size.width,
        headerHeight - 30,
      )
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xff13352a));
    canvas.save();

    final glow = Paint()
      ..color = const Color(0x2697d3b3)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 50.5);
    canvas.drawCircle(const Offset(31, 229), 102, glow);
    canvas.drawCircle(Offset(size.width - 86, 78), 102, glow);
    canvas.drawOval(Rect.fromLTWH(size.width - 207, 190, 175, 162), glow);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LoginBackdrop old) => old.headerHeight != headerHeight;
}

class _LoginIcon extends CustomPainter {
  const _LoginIcon(this.symbol);
  final String symbol;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = const Color(0xff234d40)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    if (symbol == 'profile') {
      canvas.drawCircle(const Offset(12, 7), 3, pen);
      canvas.drawPath(
        Path()
          ..moveTo(4, 19)
          ..lineTo(4, 18)
          ..quadraticBezierTo(4, 14, 8, 14)
          ..lineTo(16, 14)
          ..quadraticBezierTo(20, 14, 20, 18)
          ..lineTo(20, 19)
          ..quadraticBezierTo(20, 20, 19, 20)
          ..lineTo(5, 20)
          ..quadraticBezierTo(4, 20, 4, 19),
        pen,
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(5, 10, 14, 11),
          const Radius.circular(3),
        ),
        pen,
      );
      canvas.drawPath(
        Path()
          ..moveTo(8, 10)
          ..lineTo(8, 6)
          ..cubicTo(8, 1, 16, 1, 16, 6)
          ..lineTo(16, 10),
        pen,
      );
      canvas.drawLine(const Offset(12, 15), const Offset(12, 17), pen);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LoginIcon old) => old.symbol != symbol;
}
