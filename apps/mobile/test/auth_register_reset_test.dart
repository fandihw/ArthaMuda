import 'package:arthamuda/data/api.dart';
import 'package:arthamuda/features/auth/forgot_password_page.dart';
import 'package:arthamuda/features/auth/login_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class AuthFixtureApi extends ApiRepository {
  AuthFixtureApi() : super(Dio());
  final calls = <String>[];
  int completeFailures = 0;

  @override
  Future<void> registerAccount(
    String email,
    String password,
    String timezone,
  ) async {
    calls.add('register:$email:$password:$timezone');
  }

  @override
  Future<int> requestPasswordReset(String email) async {
    calls.add('request:$email');
    return 60;
  }

  @override
  Future<String> verifyPasswordReset(String email, String code) async {
    calls.add('verify:$email:$code');
    return 'reset-token';
  }

  @override
  Future<void> completePasswordReset(
    String resetToken,
    String newPassword,
  ) async {
    calls.add('complete:$resetToken:$newPassword');
    if (completeFailures > 0) {
      completeFailures--;
      throw const ApiFailure('NETWORK');
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const timezoneChannel = MethodChannel('arthamuda/timezone');
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(timezoneChannel, (call) async {
          expect(call.method, 'get');
          return 'Asia/Jakarta';
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(timezoneChannel, null);
  });

  testWidgets('Register validation, payload and success screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = AuthFixtureApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(api)],
        child: const MaterialApp(home: LoginPage()),
      ),
    );
    await tester.tap(find.text('Buat akun'));
    await tester.pumpAndSettle();
    expect(find.text('Buat Akun'), findsOneWidget);
    expect(find.text('Daftar'), findsOneWidget);
    await tester.tap(find.text('Daftar'));
    await tester.pump();
    expect(find.text('Masukkan email yang valid.'), findsOneWidget);
    expect(find.text('Password minimal 8 karakter.'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).at(0),
      'baru@example.invalid',
    );
    await tester.enterText(find.byType(TextField).at(1), '1234567');
    await tester.tap(find.text('Daftar'));
    await tester.pump();
    expect(find.text('Password minimal 8 karakter.'), findsOneWidget);
    expect(api.calls, isEmpty);
    await tester.enterText(find.byType(TextField).at(1), '12345678');
    await tester.tap(find.byTooltip('Tampilkan password'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).obscureText,
      isFalse,
    );
    await tester.ensureVisible(find.text('Daftar'));
    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    expect(
      api.calls.single,
      'register:baru@example.invalid:12345678:Asia/Jakarta',
    );
    expect(find.textContaining('Akun Berhasil'), findsOneWidget);
    expect(find.text('Kembali ke Login'), findsOneWidget);
    await tester.tap(find.text('Kembali ke Login'));
    await tester.pumpAndSettle();
    expect(find.text('Selamat Datang'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Forgot password validation, OTP flow and success screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = AuthFixtureApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(api)],
        child: const MaterialApp(home: LoginPage()),
      ),
    );
    await tester.tap(find.text('Lupa Kata Sandi?'));
    await tester.pumpAndSettle();
    expect(find.text('Lupa Password'), findsOneWidget);
    await tester.tap(find.text('Kirim Kode OTP'));
    await tester.pump();
    expect(find.text('Masukkan email yang valid.'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).first,
      'reset@example.invalid',
    );
    await tester.tap(find.text('Kirim Kode OTP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Kode OTP'), findsOneWidget);
    expect(find.text('Password Baru'), findsOneWidget);
    expect(find.text('Konfirmasi Password Baru'), findsWidgets);
    expect(find.textContaining('Kirim Ulang'), findsOneWidget);
    expect(
      find.text('Jika email terdaftar, kode verifikasi akan dikirim.'),
      findsOneWidget,
    );
    expect(api.calls, ['request:reset@example.invalid']);
    await tester.tap(find.text('Reset Password'));
    await tester.pump();
    expect(find.text('Masukkan kode 6 digit.'), findsOneWidget);
    expect(find.text('Password minimal 8 karakter.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '012345');
    await tester.enterText(find.byType(TextField).at(1), 'password-baru-123');
    await tester.enterText(find.byType(TextField).at(2), 'beda');
    await tester.tap(find.text('Reset Password'));
    await tester.pump();
    expect(find.text('Konfirmasi password tidak cocok.'), findsOneWidget);
    expect(api.calls, ['request:reset@example.invalid']);
    await tester.enterText(find.byType(TextField).at(2), 'password-baru-123');
    await tester.tap(find.text('Reset Password'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.calls, [
      'request:reset@example.invalid',
      'verify:reset@example.invalid:012345',
      'complete:reset-token:password-baru-123',
    ]);
    expect(find.textContaining('Atur Ulang Sandi'), findsOneWidget);
    expect(
      find.textContaining('Kata sandi akun Anda telah diperbarui'),
      findsOneWidget,
    );
    await tester.tap(find.text('Kembali ke Login'));
    await tester.pumpAndSettle();
    expect(find.text('Selamat Datang'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('Reset retries complete with the same reset token', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = AuthFixtureApi()..completeFailures = 1;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(api)],
        child: const MaterialApp(home: ForgotPasswordPage()),
      ),
    );
    await tester.enterText(
      find.byType(TextField).first,
      'reset@example.invalid',
    );
    await tester.tap(find.text('Kirim Kode OTP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField).at(0), '123456');
    await tester.enterText(find.byType(TextField).at(1), 'password-baru-123');
    await tester.enterText(find.byType(TextField).at(2), 'password-baru-123');
    await tester.tap(find.text('Reset Password'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.text(
        'Password belum berhasil disimpan. Tekan Reset Password untuk mencoba lagi.',
      ),
      findsOneWidget,
    );
    expect(api.calls.where((c) => c.startsWith('verify:')).length, 1);
    expect(api.calls.where((c) => c.startsWith('complete:')).length, 1);
    await tester.tap(find.text('Reset Password'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.calls.where((c) => c.startsWith('verify:')).length, 1);
    expect(api.calls.where((c) => c.startsWith('complete:')).length, 2);
    expect(find.textContaining('Atur Ulang Sandi'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  test('auth endpoints and error mapping match API contract', () async {
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          dynamic data;
          var status = 200;
          switch (options.path) {
            case '/auth/register':
              status = 202;
              data = {
                'data': {'message': 'diterima'},
              };
            case '/auth/password-reset/request':
              status = 202;
              data = {
                'data': {'message': 'umum', 'resend_after_seconds': 60},
              };
            case '/auth/password-reset/verify':
              if (options.data['code'] == '000000') {
                status = 422;
                data = {
                  'error': {'code': 'VERIFICATION_CODE_INVALID'},
                };
              } else {
                data = {
                  'data': {'reset_token': 'token', 'expires_in_seconds': 600},
                };
              }
            case '/auth/password-reset/complete':
              data = {
                'data': {'password_reset': true},
              };
          }
          final response = Response(
            requestOptions: options,
            statusCode: status,
            data: data,
          );
          if (status >= 400) {
            handler.reject(
              DioException(requestOptions: options, response: response),
            );
          } else {
            handler.resolve(response);
          }
        },
      ),
    );
    final repo = ApiRepository(dio);
    await repo.registerAccount(
      'baru@example.invalid',
      'password-panjang-123',
      'Asia/Jakarta',
    );
    expect(requests[0].data, {
      'email': 'baru@example.invalid',
      'password': 'password-panjang-123',
      'timezone': 'Asia/Jakarta',
    });
    expect(await repo.requestPasswordReset('reset@example.invalid'), 60);
    expect(requests[1].data, {'email': 'reset@example.invalid'});
    expect(
      await repo.verifyPasswordReset('reset@example.invalid', '012345'),
      'token',
    );
    expect(requests[2].data, {
      'email': 'reset@example.invalid',
      'code': '012345',
    });
    await expectLater(
      repo.verifyPasswordReset('reset@example.invalid', '000000'),
      throwsA(
        isA<ApiFailure>()
            .having((e) => e.code, 'code', 'VERIFICATION_CODE_INVALID')
            .having(
              (e) => e.message,
              'message',
              'Kode tidak valid atau sudah tidak berlaku.',
            ),
      ),
    );
    await repo.completePasswordReset('token', 'password-baru-123');
    expect(requests[4].data, {
      'reset_token': 'token',
      'new_password': 'password-baru-123',
    });
  });
}
