import 'package:arthamuda/data/api.dart';
import 'package:arthamuda/data/dashboard.dart';
import 'package:arthamuda/features/balance/balance_page.dart';
import 'package:arthamuda/features/dashboard/dashboard_view.dart';
import 'package:arthamuda/features/transactions/transaction_page.dart';
import 'package:arthamuda/main.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test.dart' show MemoryVault;

void main() {
  test('rupiah preserves aggregate precision and sign', () {
    expect(rupiah('-123456789012345678901'), '−Rp123.456.789.012.345.678.901');
  });
  for (final count in [5, 6]) {
    testWidgets('Legenda dan donut untuk $count kategori', (tester) async {
      tester.view.physicalSize = const Size(1200, 3200);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final data = Dashboard.fromJson({
        'balance': {'balance_idr': '-$count'},
        'period': {'from': '2026-11-01'},
        'summary': {'income_idr': '0', 'expense_idr': '$count'},
        'expense_categories': [
          for (int i = 0; i < count; i++)
            {
              'name': 'Kategori $i',
              'icon_key': null,
              'expense_idr': '1',
              'percentage': count == 5 ? '20.00' : '16.67',
            },
        ],
        'recent_transactions': [],
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DashboardView(data: data)),
        ),
      );
      expect(find.text('$count Kategori'), findsOneWidget);
      for (int i = 0; i < count; i++) {
        expect(find.text('Kategori $i'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'Pemasukan dan Pengeluaran cards open Catat Transaksi with matching type',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            expect(o.headers['Authorization'], 'Bearer fixture');
            dynamic result;
            switch (o.path) {
              case '/dashboard':
                result = {
                  'balance': {'balance_idr': '0'},
                  'period': {'from': '2026-12-01'},
                  'summary': {'income_idr': '0', 'expense_idr': '0'},
                  'expense_categories': [],
                  'recent_transactions': [],
                };
              case '/categories':
                result = [
                  {'id': 'a', 'name': 'Belanja', 'parent_id': null},
                ];
              default:
                fail('Unexpected request ${o.path}');
            }
            h.resolve(
              Response(
                requestOptions: o,
                statusCode: 200,
                data: {'data': result},
              ),
            );
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            vaultProvider.overrideWithValue(MemoryVault()..token = 'fixture'),
            repositoryProvider.overrideWithValue(ApiRepository(dio)),
          ],
          child: const ArthaMuda(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pemasukan'));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionPage), findsOneWidget);
      expect(
        tester
            .widget<TransactionPage>(find.byType(TransactionPage))
            .initialType,
        'income',
      );
      expect(
        tester.widget<Text>(find.text('Pemasukan')).style?.color,
        const Color.fromARGB(255, 21, 88, 48),
      );
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pengeluaran'));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionPage), findsOneWidget);
      expect(
        tester
            .widget<TransactionPage>(find.byType(TransactionPage))
            .initialType,
        'expense',
      );
      expect(
        tester.widget<Text>(find.text('Pengeluaran')).style?.color,
        const Color.fromARGB(255, 116, 27, 21),
      );
    },
  );
  testWidgets('chart opens Saldo and Profil has no privacy card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          expect(o.headers['Authorization'], 'Bearer fixture');
          dynamic result;
          switch (o.path) {
            case '/dashboard':
              result = {
                'balance': {'balance_idr': '0'},
                'period': {'from': '2026-12-01'},
                'summary': {'income_idr': '0', 'expense_idr': '500000'},
                'expense_categories': [
                  {
                    'name': 'Kesehatan',
                    'icon_key': 'heart',
                    'expense_idr': '500000',
                    'percentage': '100.00',
                  },
                ],
                'recent_transactions': [
                  {
                    'category': {'name': 'Kesehatan'},
                    'subcategory': null,
                    'note': null,
                    'transaction_date': '2026-12-30',
                    'transaction_time': '14:49:00',
                    'amount_idr': '500000',
                    'type': 'expense',
                  },
                ],
              };
            case '/account':
              result = {'email': 'dummy@gmail.com'};
            case '/balance':
              result = {'balance_idr': '0', 'balance_version': '1'};
            default:
              fail('Unexpected request ${o.path}');
          }
          h.resolve(
            Response(
              requestOptions: o,
              statusCode: 200,
              data: {'data': result},
            ),
          );
        },
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vaultProvider.overrideWithValue(MemoryVault()..token = 'fixture'),
          repositoryProvider.overrideWithValue(ApiRepository(dio)),
        ],
        child: const ArthaMuda(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.monitor_heart), findsNWidgets(2));
    expect(find.byIcon(Icons.favorite), findsNothing);
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Privasi dan data'), findsNothing);
    expect(find.textContaining('Kebijakan retensi'), findsNothing);
    expect(find.text('Hapus akun'), findsOneWidget);
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengeluaran per kategori'));
    await tester.pumpAndSettle();
    expect(find.byType(BalancePage), findsOneWidget);
    expect(find.text('Rincian Pengeluaran'), findsOneWidget);
    expect(find.textContaining('Ringkasan Desember 2026'), findsOneWidget);
    expect(find.text('Pemasukan'), findsOneWidget);
    expect(find.text('Pengeluaran'), findsOneWidget);
    expect(find.text('Ubah'), findsOneWidget);
    await tester.tap(find.text('Ubah'));
    await tester.pumpAndSettle();
    expect(find.text('Simpan'), findsOneWidget);
    expect(find.text('Batal'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Ubah'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final status in [201, 200]) {
    testWidgets(
      'restored session, cancel, confirmation $status and GET-only recovery',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 2400);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var reads = 0, writes = 0;
        final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              expect(o.headers['Authorization'], 'Bearer fixture');
              dynamic result;
              switch (o.path) {
                case '/dashboard':
                  reads++;
                  if (reads == 2) {
                    h.reject(
                      DioException(
                        requestOptions: o,
                        type: DioExceptionType.connectionError,
                      ),
                    );
                    return;
                  }
                  result = {
                    'balance': {
                      'balance_idr': writes == 0 ? '1750000' : '1705000',
                    },
                    'period': {'from': '2026-11-01'},
                    'summary': {
                      'income_idr': '0',
                      'expense_idr': writes == 0 ? '0' : '45000',
                    },
                    'expense_categories': writes == 0
                        ? []
                        : [
                            {
                              'name': 'Belanja',
                              'icon_key': 'bag',
                              'expense_idr': '45000',
                              'percentage': '100.00',
                            },
                          ],
                    'recent_transactions': writes == 0
                        ? []
                        : [
                            {
                              'category': {'name': 'Belanja'},
                              'subcategory': {'name': 'Anak'},
                              'note': null,
                              'transaction_date': '2026-11-04',
                              'transaction_time': '08:00:00',
                              'amount_idr': '45000',
                              'type': 'expense',
                            },
                          ],
                  };
                case '/categories':
                  result = [
                    {'id': 'a', 'name': 'Belanja', 'parent_id': null},
                  ];
                case '/transactions':
                  writes++;
                  result = status == 200 ? {'replayed': true} : {'id': 'tx'};
                default:
                  fail('Unexpected request ${o.path}');
              }
              h.resolve(
                Response(
                  requestOptions: o,
                  statusCode: o.method == 'POST' ? status : 200,
                  data: {'data': result},
                ),
              );
            },
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              vaultProvider.overrideWithValue(MemoryVault()..token = 'fixture'),
              repositoryProvider.overrideWithValue(ApiRepository(dio)),
            ],
            child: const ArthaMuda(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Rp1.750.000'), findsOneWidget);
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        await tap(find.byTooltip('Catat Transaksi'));
        await tester.tap(find.byTooltip('Kembali'));
        await tester.pumpAndSettle();
        expect(reads, 1);
        expect(writes, 0);
        expect(find.text('Transaksi berhasil dicatat'), findsNothing);
        await tap(find.byTooltip('Catat Transaksi'));
        await tester.enterText(find.byType(TextField).first, '45000');
        await tap(find.text('Lihat semua'));
        await tap(find.text('Belanja').last);
        await tap(find.text('Simpan Transaksi'));
        expect(
          find.text('Transaksi tersimpan. Beranda belum dapat dimuat.'),
          findsOneWidget,
        );
        expect(find.text('Transaksi berhasil dicatat'), findsOneWidget);
        await tap(find.text('Coba lagi'));
        expect(reads, 3);
        expect(writes, 1);
        expect(find.text('Rp1.705.000'), findsOneWidget);
        expect(find.text('−Rp45.000'), findsOneWidget);
        expect(find.text('100,00% dari pengeluaran'), findsOneWidget);
        expect(find.text('Anak'), findsOneWidget);
        expect(find.text('Belanja · Anak'), findsNothing);
        expect(find.byIcon(Icons.child_care), findsOneWidget);
      },
    );
  }
}
