import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const authHeader = Color(0xff13352a);
const authGreen = Color(0xff234d40);
const authInk = Color(0xff172820);
const authMuted = Color(0xff56645d);
const authBackground = Color(0xfff7f8f5);
const authBorder = Color(0xffe3e8e4);
const authHint = Color(0xff717975);
const authError = Color(0xffa32626);
const authSuccess = Color(0xff2e7d4f);

class AuthBackdrop extends CustomPainter {
  const AuthBackdrop({required this.headerHeight});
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
    canvas.drawPath(path, Paint()..color = authHeader);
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
  bool shouldRepaint(AuthBackdrop old) => old.headerHeight != headerHeight;
}

class AuthIcon extends CustomPainter {
  const AuthIcon(this.symbol);
  final String symbol;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = authGreen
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
  bool shouldRepaint(AuthIcon old) => old.symbol != symbol;
}

InputDecoration authFieldDecoration(String hint, String symbol) =>
    InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: authHint,
        fontSize: 16,
        letterSpacing: -.65,
      ),
      filled: true,
      fillColor: const Color(0xfff9faf8),
      contentPadding: const EdgeInsets.symmetric(vertical: 15),
      prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 24),
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 13, right: 10),
        child: CustomPaint(size: const Size(24, 24), painter: AuthIcon(symbol)),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: authBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: authBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: authGreen, width: 1.5),
      ),
    );

ButtonStyle authPrimaryButtonStyle() => FilledButton.styleFrom(
  backgroundColor: authGreen,
  foregroundColor: Colors.white,
  disabledBackgroundColor: authGreen.withValues(alpha: .45),
  disabledForegroundColor: Colors.white,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  textStyle: const TextStyle(
    fontFamily: 'Inter',
    fontSize: 16,
    fontWeight: FontWeight.w600,
    letterSpacing: -.65,
  ),
);

class AuthCard extends StatelessWidget {
  const AuthCard({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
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
    child: child,
  );
}

class AuthLabeledField extends StatelessWidget {
  const AuthLabeledField({
    super.key,
    required this.label,
    required this.controller,
    required this.hint,
    required this.symbol,
    this.obscureText = false,
    this.onTogglePassword,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.errorText,
    this.onSubmitted,
    this.onChanged,
  });
  final String label, hint, symbol;
  final TextEditingController controller;
  final bool obscureText;
  final VoidCallback? onTogglePassword;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final String? errorText;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: authInk,
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: controller,
        obscureText: obscureText,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        autofillHints: autofillHints,
        onSubmitted: onSubmitted,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 16, letterSpacing: -.65),
        decoration: authFieldDecoration(hint, symbol).copyWith(
          suffixIcon: onTogglePassword == null
              ? null
              : IconButton(
                  tooltip: obscureText
                      ? 'Tampilkan password'
                      : 'Sembunyikan password',
                  onPressed: onTogglePassword,
                  icon: Icon(
                    obscureText
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 16,
                    color: authGreen,
                  ),
                ),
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

class AuthSuccessView extends StatelessWidget {
  const AuthSuccessView({
    super.key,
    required this.title,
    required this.buttonLabel,
    required this.onBack,
    this.message,
  });
  final String title, buttonLabel;
  final String? message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: authBackground,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: authBackground,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Theme(
        data: theme.copyWith(
          textTheme: theme.textTheme.apply(fontFamily: 'Inter'),
        ),
        child: Scaffold(
          backgroundColor: authBackground,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final height = math.max(736.0, constraints.maxHeight);
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      children: [
                        SizedBox(height: height * 168 / 852),
                        const _SuccessMark(),
                        SizedBox(height: height * 18 / 852),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 36),
                          child: Text(
                            title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 26,
                              height: 1.18,
                              fontWeight: FontWeight.w700,
                              color: authSuccess,
                              letterSpacing: -.5,
                            ),
                          ),
                        ),
                        if (message != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(34, 22, 34, 0),
                            child: Text(
                              message!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.5,
                                color: authMuted,
                              ),
                            ),
                          ),
                        SizedBox(
                          height: height * (message == null ? 72 : 46) / 852,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 52),
                          child: SizedBox(
                            height: 46,
                            width: double.infinity,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: authGreen,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                textStyle: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onPressed: onBack,
                              child: Text(buttonLabel),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SuccessMark extends StatelessWidget {
  const _SuccessMark();
  @override
  Widget build(BuildContext context) => Container(
    width: 160,
    height: 160,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: Color(0xffe2f2e8),
    ),
    child: Center(
      child: Container(
        width: 132,
        height: 132,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xffcfe9dc),
        ),
        child: Center(
          child: Container(
            width: 110,
            height: 110,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xff2e7d4f),
            ),
            child: const Icon(Icons.check, color: Colors.white, size: 52),
          ),
        ),
      ),
    ),
  );
}
