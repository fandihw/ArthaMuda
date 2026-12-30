import 'package:arthamuda/data/api.dart';
import 'package:arthamuda/data/dashboard.dart';
import 'package:arthamuda/main.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryVault extends SessionVault {
  String? token;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> save(String value) async {
    token = value;
  }

  @override
  Future<void> clear() async {
    token = null;
  }
}

class FixtureApi extends ApiRepository {
  FixtureApi() : super(Dio());
  @override
  Future<Dashboard> dashboard(String token) async => Dashboard.fromJson({
    'balance': {'balance_idr': token == 'fixture' ? '250000' : '700'},
    'period': {'from': '2026-11-01'},
    'summary': {'income_idr': '0', 'expense_idr': '0'},
    'expense_categories': [],
    'recent_transactions': [],
  });
  String? failure;
  List<Category> rows = [
    const Category('p', null, 'Induk'),
    const Category('c', 'p', 'Anak'),
  ];
  @override
  Future<String> login(String email, String password) async {
    if (password != 'benar') throw const ApiFailure('INVALID_CREDENTIALS');
    return email.startsWith('second') ? 'second' : 'fixture';
  }

  @override
  Future<List<Category>> catalog(String token) async {
    if (failure != null) throw ApiFailure(failure!);
    return rows;
  }
}

void main() {
  test('repository mengirim Bearer dan memetakan data flat', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:3000/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          expect(o.uri.path, '/api/v1/categories');
          expect(o.headers['Authorization'], 'Bearer fixture');
          h.resolve(
            Response(
              requestOptions: o,
              data: {
                'data': [
                  {
                    'id': 'c',
                    'parent_id': 'p',
                    'name': 'Anak',
                    'icon_key': 'x',
                  },
                ],
              },
            ),
          );
        },
      ),
    );
    expect((await ApiRepository(dio).catalog('fixture')).single.parentId, 'p');
  });
  testWidgets('login, hierarki katalog, retry dan invalidasi sesi', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = FixtureApi(), vault = MemoryVault();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(api),
          vaultProvider.overrideWithValue(vault),
        ],
        child: const ArthaMuda(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'a@example.invalid');
    await tester.enterText(find.byType(TextField).last, 'salah');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Email atau password salah.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'benar');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(vault.token, 'fixture');
    expect(find.text('Rp250.000'), findsOneWidget);
    await tester.tap(find.byTooltip('Menu Beranda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Katalog kategori'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Induk'));
    await tester.pumpAndSettle();
    expect(find.text('Anak'), findsOneWidget);
    api.failure = 'NETWORK';
    await tester.tap(find.byTooltip('Muat ulang'));
    await tester.pumpAndSettle();
    expect(find.text('Coba lagi'), findsOneWidget);
    expect(vault.token, 'fixture');
    api.failure = null;
    api.rows = [];
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Kategori belum tersedia.'), findsOneWidget);
    api.failure = 'INVALID_SESSION';
    await tester.tap(find.byTooltip('Muat ulang'));
    await tester.pumpAndSettle();
    expect(vault.token, isNull);
    expect(find.byType(FilledButton), findsOneWidget);
    api.failure = null;
    await tester.enterText(
      find.byType(TextField).first,
      'second@example.invalid',
    );
    await tester.enterText(find.byType(TextField).last, 'benar');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Rp700'), findsOneWidget);
    expect(find.text('Rp250.000'), findsNothing);
  });
}
