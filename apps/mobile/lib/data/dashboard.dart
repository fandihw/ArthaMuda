typedef ExpenseGroup = ({
  String name,
  String? icon,
  String amount,
  String percent,
});
typedef RecentTransaction = ({
  String category,
  String? subcategory,
  String? icon,
  String? note,
  String date,
  String time,
  String amount,
  bool income,
});

RecentTransaction transactionSummary(Map<String, dynamic> t) => (
  category: t['category']['name'] as String,
  subcategory: (t['subcategory'] as Map<String, dynamic>?)?['name'] as String?,
  icon: t['category']['icon_key'] as String?,
  note: t['note'] as String?,
  date: t['transaction_date'] as String,
  time: t['transaction_time'] as String,
  amount: t['amount_idr'] as String,
  income: t['type'] == 'income',
);

class Dashboard {
  Dashboard.fromJson(Map<String, dynamic> json)
    : balance = json['balance']['balance_idr'],
      month = DateTime.parse(json['period']['from']),
      income = json['summary']['income_idr'],
      expense = json['summary']['expense_idr'],
      groups = [
        for (final g in json['expense_categories'])
          (
            name: g['name'] as String,
            icon: g['icon_key'] as String?,
            amount: g['expense_idr'] as String,
            percent: g['percentage'] as String,
          ),
      ],
      recent = [
        for (final t in json['recent_transactions']) transactionSummary(t),
      ];
  final String balance, income, expense;
  final DateTime month;
  final List<ExpenseGroup> groups;
  final List<RecentTransaction> recent;
}
