import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dashboard.dart';
import 'history.dart';
import 'transaction_detail.dart';
import 'analysis.dart';

final repositoryProvider = Provider(
  (_) => ApiRepository(
    Dio(
      BaseOptions(
        baseUrl: const String.fromEnvironment(
          'API_BASE_URL',
          defaultValue: 'http://127.0.0.1:3000/api/v1',
        ),
        followRedirects: false,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 10),
      ),
    ),
  ),
);
final vaultProvider = Provider((_) => SessionVault());

class SessionVault {
  final storage = const FlutterSecureStorage();
  String get key =>
      'session:${const String.fromEnvironment('API_BASE_URL', defaultValue: 'http://127.0.0.1:3000/api/v1')}';
  Future<String?> read() => storage.read(key: key);
  Future<void> save(String token) => storage.write(key: key, value: token);
  Future<void> clear() => storage.delete(key: key);
}

class ApiFailure implements Exception {
  const ApiFailure(this.code, {this.retryAfterSeconds});
  final String code;
  final int? retryAfterSeconds;
  String get message => switch (code) {
    'INVALID_CREDENTIALS' => 'Email atau password salah.',
    'EMAIL_NOT_VERIFIED' => 'Verifikasi email sebelum masuk.',
    'RATE_LIMITED' =>
      retryAfterSeconds == null
          ? 'Terlalu banyak percobaan. Coba lagi nanti.'
          : 'Terlalu banyak percobaan. Coba lagi dalam $retryAfterSeconds detik.',
    'VERIFICATION_CODE_INVALID' => 'Kode tidak valid atau sudah tidak berlaku.',
    'RESET_TOKEN_INVALID' =>
      'Otorisasi reset sudah tidak berlaku. Minta kode baru.',
    'VALIDATION_ERROR' => 'Periksa kembali data yang diisi.',
    'NETWORK' => 'Tidak dapat terhubung ke backend. Periksa koneksi.',
    _ => 'Permintaan gagal. Silakan coba lagi.',
  };
}

class Category {
  const Category(this.id, this.parentId, this.name);
  final String id, name;
  final String? parentId;
  factory Category.fromJson(Map<String, dynamic> row) => Category(
    row['id'] as String,
    row['parent_id'] as String?,
    row['name'] as String,
  );
}

class ApiRepository {
  ApiRepository(this.http);
  final Dio http;
  Future<dynamic> _data(Future<Response<dynamic>> call) async =>
      (await _envelope(call))['data'];
  Future<dynamic> _envelope(Future<Response<dynamic>> call) async {
    return (await _response(call)).data;
  }

  Future<Response<dynamic>> _response(Future<Response<dynamic>> call) async {
    try {
      return await call;
    } on DioException catch (e) {
      final body = e.response?.data;
      final error = body is Map ? body['error'] : null;
      final retryAfter = int.tryParse(
        e.response?.headers.value('retry-after') ?? '',
      );
      throw ApiFailure(
        error is Map && error['code'] is String
            ? error['code'] as String
            : e.response == null
            ? 'NETWORK'
            : 'SERVER',
        retryAfterSeconds: retryAfter,
      );
    }
  }

  Future<String> login(String email, String password) async {
    final data = await _data(
      http.post('/auth/login', data: {'email': email, 'password': password}),
    );
    return data['session_token'] as String;
  }

  Future<String> accountEmail(String token) async {
    final data = await _data(
      http.get(
        '/account',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      ),
    );
    return data['email'] as String;
  }

  Future<void> registerAccount(
    String email,
    String password,
    String timezone,
  ) async {
    final response = await _response(
      http.post(
        '/auth/register',
        data: {'email': email, 'password': password, 'timezone': timezone},
      ),
    );
    if (response.statusCode != 202) throw const ApiFailure('SERVER');
  }

  Future<int> requestPasswordReset(String email) async {
    final data = await _data(
      http.post('/auth/password-reset/request', data: {'email': email}),
    );
    final seconds = data is Map ? data['resend_after_seconds'] : null;
    return seconds is int ? seconds : 60;
  }

  Future<String> verifyPasswordReset(String email, String code) async {
    final data = await _data(
      http.post(
        '/auth/password-reset/verify',
        data: {'email': email, 'code': code},
      ),
    );
    final token = data is Map ? data['reset_token'] : null;
    if (token is! String) throw const ApiFailure('SERVER');
    return token;
  }

  Future<void> completePasswordReset(String resetToken, String newPass) async {
    final response = await _response(
      http.post(
        '/auth/password-reset/complete',
        data: {'reset_token': resetToken, 'new_password': newPass},
      ),
    );
    if (response.statusCode != 200) throw const ApiFailure('SERVER');
  }

  Future<void> logout(String token) async {
    final response = await _response(
      http.post(
        '/auth/logout',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      ),
    );
    if (response.statusCode != 204) throw const ApiFailure('SERVER');
  }

  Future<void> deleteAccount(String token, String password) async {
    final response = await _response(
      http.post(
        '/account/deletion',
        data: {'password': password, 'confirmation': 'DELETE_ACCOUNT'},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      ),
    );
    if (response.statusCode != 204) throw const ApiFailure('SERVER');
  }

  Future<TransactionDetail> transaction(String token, String id) async {
    final response = await _response(
      http.get(
        '/transactions/$id',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      ),
    );
    final etag = response.headers.value('etag');
    if (etag == null) throw const ApiFailure('SERVER');
    return TransactionDetail(
      response.data['data'] as Map<String, dynamic>,
      etag,
    );
  }

  Future<void> changeTransaction(
    String token,
    TransactionDetail original,
    String key,
    Map<String, String?>? payload,
  ) async {
    final options = Options(
      headers: {
        'Authorization': 'Bearer $token',
        'If-Match': original.etag,
        'Idempotency-Key': key,
      },
    );
    if (payload == null) {
      await _response(
        http.delete('/transactions/${original.id}', options: options),
      );
    } else {
      await _response(
        http.patch(
          '/transactions/${original.id}',
          data: payload,
          options: options,
        ),
      );
    }
  }

  Future<void> createTransaction(
    String token,
    String key,
    Map<String, String?> payload,
  ) async {
    await _data(
      http.post(
        '/transactions',
        data: payload,
        options: Options(
          headers: {'Authorization': 'Bearer $token', 'Idempotency-Key': key},
        ),
      ),
    );
  }

  Future<HistoryBatch> history(
    String token,
    String type,
    String range, {
    String? cursor,
  }) async {
    final body = await _envelope(
      http.get(
        '/transactions',
        queryParameters: {
          'type': type,
          'range': range,
          'limit': 20,
          'cursor': ?cursor,
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      ),
    );
    return HistoryBatch.fromJson(body);
  }

  Future<Dashboard> dashboard(String token) async {
    final data = await _data(
      http.get(
        '/dashboard',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      ),
    );
    return Dashboard.fromJson(data as Map<String, dynamic>);
  }

  Future<MonthlyAnalysis> monthlyAnalysis(String token, {String? month}) async {
    final body = await _envelope(
      http.get(
        '/reports/monthly',
        queryParameters: {'month': ?month},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      ),
    );
    return MonthlyAnalysis.fromJson(
      body['data'] as Map<String, dynamic>,
      body['meta']['as_of'] as String,
    );
  }

  Future<List<ExpenseMonth>> expenseMonths(String token) async {
    final rows = await _data(
      http.get(
        '/reports/expense-history',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      ),
    ) as List;
    return [
      for (final row in rows)
        (month: row['month'] as String, amount: row['expense_idr'] as String),
    ];
  }

  Future<({String amount, String version})> balance(String token) async {
    final data = await _data(
      http.get(
        '/balance',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      ),
    );
    return (
      amount: data['balance_idr'] as String,
      version: data['balance_version'] as String,
    );
  }

  Future<void> adjustBalance(
    String token,
    String key,
    Map<String, String> payload,
  ) async {
    await _data(
      http.post(
        '/balance/adjustments',
        data: payload,
        options: Options(
          headers: {'Authorization': 'Bearer $token', 'Idempotency-Key': key},
        ),
      ),
    );
  }

  Future<List<Category>> catalog(String token) async {
    final rows = await _data(
      http.get(
        '/categories',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      ),
    ) as List;
    return rows
        .map((row) => Category.fromJson(row as Map<String, dynamic>))
        .toList();
  }
}
