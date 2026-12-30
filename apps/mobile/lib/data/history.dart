import 'dashboard.dart';

class HistoryBatch {
  HistoryBatch.fromJson(Map<String, dynamic> body)
    : from = body['meta']['period']['from'],
      to = body['meta']['period']['to'],
      cursor = body['meta']['pagination']['has_more']
          ? body['meta']['pagination']['next_cursor'] as String
          : null,
      rows = {
        for (final row in body['data'])
          row['id'] as String: transactionSummary(row),
      };
  final String from, to;
  final String? cursor;
  final Map<String, RecentTransaction> rows;
}
