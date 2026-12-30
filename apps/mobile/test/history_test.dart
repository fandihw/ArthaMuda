import 'dart:async';

import 'package:arthamuda/data/api.dart';
import 'package:arthamuda/data/history.dart';
import 'package:arthamuda/features/history/history_page.dart';
import 'package:arthamuda/features/auth/session.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test.dart' show MemoryVault;

Map<String, dynamic> row(String id, String date, {String? note}) => {
  'id': id,
  'type': 'expense',
  'amount_idr': '3500',
  'category': {'name': 'Induk'},
  'subcategory': {'name': 'Anak'},
  'note': note,
  'transaction_date': date,
  'transaction_time': '08:30:00',
};
Map<String, dynamic> envelope(List<dynamic> items, {String? cursor}) => {
  'data': items,
  'meta': {
    'period': {
      'from': '2026-10-29',
      'to': '2026-11-04',
      'timezone': 'Asia/Jakarta',
    },
    'pagination': {'next_cursor': cursor, 'has_more': cursor != null},
  },
};

class ControlledApi extends ApiRepository {
  ControlledApi() : super(Dio());
  final calls =
      <
        ({
          String type,
          String range,
          String? cursor,
          Completer<HistoryBatch> reply,
        })
      >[];
  @override
  Future<HistoryBatch> history(
    String token,
    String type,
    String range, {
    String? cursor,
  }) {
    final reply = Completer<HistoryBatch>();
    calls.add((type: type, range: range, cursor: cursor, reply: reply));
    return reply.future;
  }
}

void main() {
  test('GET history carries current filters and opaque cursor', () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          expect(o.method, 'GET');
          expect(o.path, '/transactions');
          expect(o.headers['Authorization'], 'Bearer fixture');
          expect(o.queryParameters, {
            'type': 'income',
            'range': '6m',
            'limit': 20,
            'cursor': 'untouched',
          });
          h.resolve(
            Response(
              requestOptions: o,
              data: envelope([row('1', '2026-10-29')], cursor: 'next'),
            ),
          );
        },
      ),
    );
    final page = await ApiRepository(dio)
        .history('fixture', 'income', '6m', cursor: 'untouched');
    expect(page.cursor, 'next');
    expect(page.from, '2026-10-29');
    expect(page.rows['1']!.category, 'Induk');
  });
  testWidgets(
    'filters, stale replies, date groups, retry and session revocation',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = ControlledApi(), vault = MemoryVault()..token = 'fixture';
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(api),
          vaultProvider.overrideWithValue(vault),
        ],
      );
      addTearDown(container.dispose);
      await container.read(sessionProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: HistoryPage(token: 'fixture', onBack: () {}),
          ),
        ),
      );
      Future<void> tap(String label) async {
        await tester.tap(find.text(label).last);
        await tester.pump();
      }

      Future<void> answer(List<dynamic> rows, {String? cursor}) async {
        api.calls.last.reply.complete(
          HistoryBatch.fromJson(envelope(rows, cursor: cursor)),
        );
        await tester.pumpAndSettle();
      }

      expect(api.calls.single.type, 'all');
      expect(api.calls.single.range, '7d');
      api.calls.first.reply.completeError(const ApiFailure('NETWORK'));
      await tester.pumpAndSettle();
      await tap('Coba lagi');
      final stale = api.calls.last.reply;
      await tap('30D');
      await answer([]);
      stale.complete(
        HistoryBatch.fromJson(
          envelope([row('old', '2026-10-29', note: 'lama')]),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('lama'), findsNothing);
      expect(find.text('Belum ada transaksi pada filter ini.'), findsOneWidget);
      await tap('12W');
      await answer([]);
      await tap('Semua Jenis');
      await tester.pumpAndSettle();
      await tap('Pengeluaran');
      expect(api.calls.last.type, 'expense');
      expect(api.calls.last.range, '12w');
      await answer([
        row('today', '2026-11-04', note: 'sarapan'),
      ], cursor: 'abc');
      await tap('Muat berikutnya');
      expect(api.calls.last.cursor, 'abc');
      api.calls.last.reply.completeError(const ApiFailure('NETWORK'));
      await tester.pumpAndSettle();
      expect(find.text('sarapan'), findsOneWidget);
      await tap('Coba lagi');
      await answer([
        row('today', '2026-11-04', note: 'sarapan'),
        row('yesterday', '2026-11-03'),
        row('first', '2026-10-29'),
      ], cursor: 'def');
      expect(find.text('sarapan'), findsOneWidget);
      expect(find.text('Hari ini'), findsOneWidget);
      expect(find.text('Kemarin · 3 November 2026'), findsOneWidget);
      expect(find.text('29 Oktober 2026'), findsOneWidget);
      expect(find.text('Anak'), findsNWidgets(3));
      expect(find.text('Induk'), findsNothing);
      expect(find.text('Induk · Anak'), findsNothing);
      await tap('Muat berikutnya');
      api.calls.last.reply.completeError(const ApiFailure('CURSOR_EXPIRED'));
      await tester.pumpAndSettle();
      await tap('Muat dari awal');
      expect(api.calls.last.cursor, isNull);
      expect(api.calls.last.range, '12w');
      await answer([row('1', '2026-11-04')]);
      expect(find.text('Muat berikutnya'), findsNothing);
      await tap('6M');
      api.calls.last.reply.completeError(const ApiFailure('INVALID_SESSION'));
      await tester.pump();
      expect(vault.token, isNull);
    },
  );
}
