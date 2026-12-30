import 'api.dart';

class TransactionDetail {
  TransactionDetail(Map<String, dynamic> data, this.etag)
    : id = data['id'] as String,
      type = data['type'] as String,
      amount = data['amount_idr'] as String,
      parent = data['category_id'] as String,
      child = data['subcategory_id'] as String?,
      note = data['note'] as String?,
      date = data['transaction_date'] as String,
      time = data['transaction_time'] as String,
      categoryName = data['category']['name'] as String,
      subcategoryName = data['subcategory']?['name'] as String?;
  final String id, etag, type, amount, parent, date, time, categoryName;
  final String? child, note, subcategoryName;

  List<Category> includeStoredCategories(List<Category> catalog) => [
    ...catalog,
    if (!catalog.any((c) => c.id == parent))
      Category(parent, null, categoryName),
    if (child != null && !catalog.any((c) => c.id == child))
      Category(child!, parent, subcategoryName!),
  ];
}
