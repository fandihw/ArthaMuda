import 'dart:ui';

import 'package:flutter/material.dart';

import '../../data/api.dart';

const transactionGreen = Color(0xFF234D40);
const transactionInk = Color(0xFF172820);
const transactionMuted = Color(0xFF56645D);

Future<Category?> showCategoryPicker(
  BuildContext context,
  List<Category> rows,
  String? selected,
) => showGeneralDialog<Category>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Tutup pilihan kategori',
  barrierColor: Colors.black45,
  pageBuilder: (context, animation, secondaryAnimation) => BackdropFilter(
    filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
    child: Align(
      alignment: Alignment.bottomCenter,
      child: FractionallySizedBox(
        heightFactor: .85,
        widthFactor: 1,
        child: Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(
              textTheme: Theme.of(context).textTheme
                  .apply(fontFamily: 'Inter', bodyColor: transactionInk),
              colorScheme: Theme.of(context).colorScheme
                  .copyWith(primary: transactionGreen),
            ),
            child: _CategoryPicker(rows: rows, selected: selected),
          ),
        ),
      ),
    ),
  ),
);

class _CategoryPicker extends StatefulWidget {
  const _CategoryPicker({required this.rows, this.selected});
  final List<Category> rows;
  final String? selected;
  @override
  State<_CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<_CategoryPicker> {
  final expanded = <String>{};
  String query = '';
  @override
  void initState() {
    super.initState();
    final selection = widget.rows
        .where((c) => c.id == widget.selected)
        .firstOrNull;
    if (selection?.parentId != null) expanded.add(selection!.parentId!);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        24,
        16,
        MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        children: [
          SizedBox(
            height: 56,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Center(
                  child: Text(
                    'Pilih Kategori',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: transactionInk,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back, color: transactionInk),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            onChanged: (value) =>
                setState(() => query = value.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Cari',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: const Color(0xFFF2F7F3),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E7E3)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E7E3)),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'SEMUA KATEGORI',
                style: TextStyle(color: transactionMuted, fontSize: 16),
              ),
            ),
          ),
          Expanded(child: ListView(children: _rows())),
        ],
      ),
    ),
  );

  List<Widget> _rows() {
    final result = <Widget>[];
    final parents = widget.rows.where((c) => c.parentId == null).toList();
    final orderedParents = [
      ...parents.where((c) => c.name.trim().toLowerCase() != 'lainnya'),
      ...parents.where((c) => c.name.trim().toLowerCase() == 'lainnya'),
    ];
    for (final parent in orderedParents) {
      final children = widget.rows
          .where((c) => c.parentId == parent.id)
          .toList();
      final parentMatches = parent.name.toLowerCase().contains(query);
      final matches = children
          .where((c) => c.name.toLowerCase().contains(query))
          .toList();
      if (!parentMatches && matches.isEmpty) continue;
      final open = query.isNotEmpty || expanded.contains(parent.id);
      result.add(
        _row(
          parent,
          parent.name,
          trailing: children.isEmpty
              ? null
              : IconButton(
                  tooltip: open ? 'Tutup subkategori' : 'Buka subkategori',
                  onPressed: () => setState(() {
                    if (!expanded.add(parent.id)) expanded.remove(parent.id);
                  }),
                  icon: Icon(
                    open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    color: transactionMuted,
                  ),
                ),
        ),
      );
      if (open) {
        for (final child in parentMatches ? children : matches) {
          result.add(
            Padding(
              padding: const EdgeInsets.only(left: 48),
              child: _row(child, parent.name),
            ),
          );
        }
      }
    }
    return result.isEmpty
        ? [
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Kategori tidak ditemukan.'),
            ),
          ]
        : result;
  }

  Widget _row(Category category, String parent, {Widget? trailing}) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
    minTileHeight: 56,
    leading: CategoryBadge(name: category.name, parentName: parent),
    title: Text(category.name, style: const TextStyle(fontSize: 15)),
    selected: widget.selected == category.id,
    selectedColor: transactionGreen,
    trailing: Row(mainAxisSize: MainAxisSize.min, children: [?trailing]),
    onTap: () => Navigator.pop(context, category),
  );
}

({Color ink, Color background, IconData icon}) categoryBadgeAppearance(
  String name, {
  String? parentName,
}) {
  final (ink, background, fallback) = switch (parentName ?? name) {
    'Belanja' => (0xFFAD83FF, 0xFFECE3FF, Icons.shopping_bag),
    'Hiburan' => (0xFFFFB819, 0xFFFFF3D7, Icons.movie),
    'Keluarga' => (0xFF47BDDB, 0xFFD5F4FF, Icons.home),
    'Kesehatan' => (0xFFE651AF, 0xFFFFE0F3, Icons.monitor_heart),
    'Makan & Minum' => (0xFFB83134, 0xFFFFC3C4, Icons.restaurant),
    'Pendidikan' => (0xFF8551BB, 0xFFDFD6FF, Icons.book),
    'Tabungan' => (0xFF5B6AA9, 0xFFC5CCFF, Icons.savings),
    'Tagihan' => (0xFFB09300, 0xFFFFF6A7, Icons.receipt_long),
    'Top up' || 'Top Up' => (0xFF65C76A, 0xFFE1FFE5, Icons.add_card),
    'Transportasi' => (0xFF5B656D, 0xFFDBDBDB, Icons.directions_car_filled),
    'Lainnya' => (0xFFDE835C, 0xFFFFDFCF, Icons.more_horiz),
    _ => (0xFF234D40, 0xFFE7F3EB, Icons.category_outlined),
  };
  final icon = switch (name.toLowerCase()) {
    'pendidikan' when parentName == 'Tabungan' => Icons.school_outlined,
    'pakaian' => Icons.checkroom,
    'gadget & elektronik' => Icons.devices,
    'konser' => Icons.music_note,
    'hangout' || 'hang out' || 'cafe' => Icons.local_cafe,
    'hobi' || 'game' => Icons.sports_esports,
    'musik/film' => Icons.movie_outlined,
    'streaming services' => Icons.ondemand_video,
    'anak' => Icons.child_care,
    'biaya art' => Icons.cleaning_services,
    'laundry' => Icons.local_laundry_service,
    'orang tua' => Icons.people_outline,
    'hewan peliharaan' || 'peliharaan' => Icons.pets,
    'renovasi' || 'perawatan kendaraan' => Icons.build_outlined,
    'obat' => Icons.medication,
    'gym' => Icons.fitness_center,
    'biaya medis' => Icons.local_hospital_outlined,
    'personal care' => Icons.sanitizer_outlined,
    'sports' => Icons.sports_basketball_outlined,
    'restauran' || 'restoran' => Icons.room_service,
    'take out' => Icons.takeout_dining,
    'buku' => Icons.menu_book,
    'biaya pendidikan' || 'tabungan pendidikan' => Icons.school_outlined,
    'gaji' => Icons.payments_outlined,
    'dana darurat' => Icons.health_and_safety_outlined,
    'tabungan rumah/apartemen' || 'rumah/apartemen' => Icons.home_outlined,
    'investasi' => Icons.trending_up,
    'dana pensiun' => Icons.access_time,
    'tabungan liburan' || 'dana liburan' || 'liburan' => Icons.near_me_outlined,
    'listrik' => Icons.bolt,
    'gas' => Icons.local_fire_department_outlined,
    'asuransi' => Icons.verified_user_outlined,
    'internet' => Icons.wifi,
    'paket data' => Icons.phone_android,
    'sewa' => Icons.home_outlined,
    'subscriptions' || 'langganan' => Icons.autorenew,
    'air' => Icons.water_drop_outlined,
    'gopay' => Icons.account_balance_wallet_outlined,
    'dana' => Icons.wallet_outlined,
    'shopeepay' => Icons.shopping_bag_outlined,
    'ovo' => Icons.radio_button_checked,
    'bensin' => Icons.local_gas_station_outlined,
    'biaya parkir' => Icons.local_parking,
    'transportasi umum' => Icons.train_outlined,
    'taxi/ojol' => Icons.local_taxi_outlined,
    'tarif perjalanan' => Icons.confirmation_number_outlined,
    'pajak' => Icons.receipt_outlined,
    'tarik tunai' => Icons.local_atm,
    _ => fallback,
  };
  return (ink: Color(ink), background: Color(background), icon: icon);
}

class CategoryBadge extends StatelessWidget {
  const CategoryBadge({
    super.key,
    required this.name,
    this.parentName,
    this.square = false,
  });
  final String name;
  final String? parentName;
  final bool square;
  @override
  Widget build(BuildContext context) {
    final appearance = categoryBadgeAppearance(name, parentName: parentName);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: appearance.background,
        borderRadius: BorderRadius.circular(square ? 12 : 20),
      ),
      child: Icon(appearance.icon, color: appearance.ink, size: 23),
    );
  }
}
