import 'dart:async';
import 'dart:convert';

import 'package:arthamuda/data/api.dart';
import 'package:arthamuda/features/transactions/transaction_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test.dart' show MemoryVault;

import 'package:arthamuda/features/auth/session.dart';

void main() {
  testWidgets('validasi, kategori bersama, ketukan ganda dan retry identik', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final requests = <RequestOptions>[];
    final first = Completer<void>();
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) async {
          requests.add(o);
          if (requests.length == 1) {
            await first.future;
            h.reject(
              DioException(
                requestOptions: o,
                type: DioExceptionType.receiveTimeout,
              ),
            );
          } else {
            h.resolve(
              Response(
                requestOptions: o,
                statusCode: 200,
                data: {
                  'data': {'replayed': true},
                },
              ),
            );
          }
        },
      ),
    );
    final container = ProviderContainer(
      overrides: [
        repositoryProvider.overrideWithValue(ApiRepository(dio)),
        vaultProvider.overrideWithValue(MemoryVault()..token = 'fixture'),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: TransactionPage(
            categories: [
              Category('a', null, 'Induk A'),
              Category('b', null, 'Induk B'),
              Category('c', 'a', 'Anak A'),
            ],
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      final target = find.text(label).last;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    final fields = find.byType(TextField);
    expect(tester.widget<TextField>(fields.first).controller!.text, isEmpty);
    await tester.enterText(fields.first, '1000000000000');
    await tester.enterText(fields.last, 'x' * 501);
    await tap('Simpan Transaksi');
    expect(find.text('Masukkan Rp1 sampai Rp999.999.999.999.'), findsOneWidget);
    expect(find.text('Catatan maksimal 500 karakter.'), findsOneWidget);
    expect(find.text('Pilih kategori.'), findsOneWidget);
    await tester.enterText(fields.first, '999999999999');
    await tester.enterText(fields.last, 'x' * 500);
    await tap('Lihat semua');
    await tap('Induk A');
    await tap('Lihat semua');
    await tester.tap(find.byTooltip('Buka subkategori').first);
    await tester.pumpAndSettle();
    await tap('Anak A');
    await tap('Pemasukan');
    expect(find.text('Anak A').hitTestable(), findsOneWidget);
    await tap('Lihat semua');
    await tap('Induk B');
    expect(find.text('Anak A'), findsNothing);
    final button = find.text('Simpan Transaksi');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(requests, hasLength(1));
    first.complete();
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(fields.first).controller!.text,
      '999.999.999.999',
    );
    expect(tester.widget<TextField>(fields.first).readOnly, isTrue);
    await tap('Coba lagi');
    expect(requests, hasLength(2));
    final key = requests.first.headers['Idempotency-Key'];
    expect(
      key,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(requests.last.headers['Idempotency-Key'], key);
    expect(jsonEncode(requests.first.data), jsonEncode(requests.last.data));
    expect(requests.last.data['type'], 'income');
    expect(requests.last.data['subcategory_id'], null);
  });
}
