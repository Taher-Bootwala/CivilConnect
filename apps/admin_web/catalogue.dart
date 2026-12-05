import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Catalogue extends StatefulWidget {
  const Catalogue({super.key});
  @override
  State<Catalogue> createState() => _CatalogueState();
}

class _CatalogueState extends State<Catalogue> {
  final db = Supabase.instance.client;
  late Future<List<List<Map<String, dynamic>>>> rows = load();
  Future<List<List<Map<String, dynamic>>>> load() => Future.wait([
    db.from('service_categories').select().order('display_order'),
    db.from('services').select().order('name'),
  ]);
  Future<void> edit(
    bool category,
    Map<String, dynamic>? row,
    String? categoryId,
  ) async {
    final fields = category
        ? {
            'name': 'Name',
            'slug': 'Slug',
            'icon_name': 'Icon name',
            'display_order': 'Display order',
          }
        : {
            'name': 'Name',
            'description': 'Description',
            'min_estimate_paise': 'Minimum estimate (paise)',
            'max_estimate_paise': 'Maximum estimate (paise)',
            'visiting_charge_paise': 'Visit charge (paise)',
          };
    final values = {
      for (final k in fields.keys)
        k: row?[k]?.toString() ?? (k == 'display_order' ? '0' : ''),
    };
    bool active = row?['is_active'] ?? true;
    final form = GlobalKey<FormState>();
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(category ? 'Category' : 'Service'),
          content: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final f in fields.entries)
                    TextFormField(
                      initialValue: values[f.key],
                      decoration: InputDecoration(labelText: f.value),
                      onChanged: (v) => values[f.key] = v.trim(),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Required';
                        if ((f.key.endsWith('paise') ||
                                f.key == 'display_order') &&
                            (int.tryParse(v) ?? -1) < 0)
                          return 'Enter a non-negative integer';
                        return null;
                      },
                    ),
                  SwitchListTile(
                    title: const Text('Available'),
                    value: active,
                    onChanged: (v) => set(() => active = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (save != true) return;
    final body = <String, dynamic>{
      for (final f in values.entries)
        f.key: f.key.endsWith('paise') || f.key == 'display_order'
            ? int.parse(f.value)
            : f.value,
      'is_active': active,
      if (!category) 'category_id': categoryId,
    };
    try {
      if (!category && body['min_estimate_paise'] > body['max_estimate_paise'])
        throw const FormatException('Check estimate range');
      final table = db.from(category ? 'service_categories' : 'services');
      if (row == null) {
        await table.insert(body);
      } else {
        await table.update(body).eq('id', row['id']).select('id').single();
      }
      if (mounted) setState(() => rows = load());
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save. Check fields and permissions.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Service catalogue')),
    body: FutureBuilder(
      future: rows,
      builder: (ctx, s) {
        if (s.hasError)
          return Center(
            child: TextButton(
              onPressed: () => setState(() => rows = load()),
              child: const Text('Retry loading catalogue'),
            ),
          );
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            FilledButton(
              onPressed: () => edit(true, null, null),
              child: const Text('Add category'),
            ),
            for (final c in s.data![0])
              ExpansionTile(
                title: Text(c['name']),
                subtitle: Text(c['is_active'] ? 'Active' : 'Inactive'),
                children: [
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: () => edit(true, c, null),
                        child: const Text('Edit category'),
                      ),
                      TextButton(
                        onPressed: () => edit(false, null, c['id']),
                        child: const Text('Add service'),
                      ),
                    ],
                  ),
                  for (final service in s.data![1].where(
                    (v) => v['category_id'] == c['id'],
                  ))
                    ListTile(
                      title: Text(service['name']),
                      subtitle: Text(
                        service['is_active'] ? 'Active' : 'Inactive',
                      ),
                      trailing: IconButton(
                        tooltip: 'Edit service',
                        onPressed: () => edit(false, service, c['id']),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    ),
  );
}
