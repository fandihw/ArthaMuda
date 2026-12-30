import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';
import '../auth/session.dart';

class CatalogPage extends ConsumerWidget {
  const CatalogPage({super.key, required this.onBack});
  final VoidCallback onBack;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(catalogProvider);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: onBack),
        title: const Text('Katalog kategori'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(catalogProvider),
          ),
        ],
      ),
      body: items.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(e is ApiFailure ? e.message : 'Gagal memuat katalog.'),
              TextButton(
                onPressed: () => ref.invalidate(catalogProvider),
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
        data: (rows) => rows.isEmpty
            ? const Center(child: Text('Kategori belum tersedia.'))
            : ListView(
                children: [
                  for (final parent in rows.where((c) => c.parentId == null))
                    ExpansionTile(
                      key: PageStorageKey(parent.id),
                      title: Text(parent.name),
                      children: [
                        for (final child in rows.where(
                          (c) => c.parentId == parent.id,
                        ))
                          ListTile(
                            title: Text(child.name),
                            contentPadding: const EdgeInsets.only(left: 40),
                          ),
                      ],
                    ),
                ],
              ),
      ),
    );
  }
}
