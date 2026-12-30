import 'dashboard.dart';

typedef ExpenseMonth = ({String month, String amount});

class MonthlyAnalysis {
  MonthlyAnalysis.fromJson(Map<String, dynamic> json, this.asOf)
    : month = json['month'] as String,
      expense = json['expense_idr'] as String,
      comparison = json['comparison']['status'] as String,
      change = json['comparison']['change_percent'] as String?,
      current = json['is_current_month'] as bool,
      groups = [
        for (final g in json['categories'])
          (
            name: g['name'] as String,
            icon: g['icon_key'] as String?,
            amount: g['expense_idr'] as String,
            percent: g['percentage'] as String,
          ),
      ];
  final String month, expense, comparison, asOf;
  final String? change;
  final bool current;
  final List<ExpenseGroup> groups;
}
