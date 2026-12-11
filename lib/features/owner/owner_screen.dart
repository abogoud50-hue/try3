import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app_studio.dart';

/// لوحة المالك: استوديو التخصيص وسجل الأخطاء.
class OwnerScreen extends StatefulWidget {
  const OwnerScreen({super.key});

  @override
  State<OwnerScreen> createState() => _OwnerScreenState();
}

class _OwnerScreenState extends State<OwnerScreen> {
  late Future<List<Map<String, dynamic>>> _errors = _load();

  Future<List<Map<String, dynamic>>> _load() => Supabase.instance.client
      .from('app_errors')
      .select()
      .order('id', ascending: false)
      .limit(50);

  Future<void> _clear() async {
    await Supabase.instance.client.from('app_errors').delete().gt('id', 0);
    if (mounted) setState(() => _errors = _load());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('لوحة المالك'), actions: [
          IconButton(
              onPressed: () => setState(() => _errors = _load()),
              icon: const Icon(Icons.refresh)),
          IconButton(
              onPressed: _clear, icon: const Icon(Icons.delete_sweep_outlined)),
        ]),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _errors,
          builder: (context, snap) => ListView(children: [
            ListTile(
              leading: const Icon(Icons.brush),
              title: const Text('استوديو التخصيص'),
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const StudioEditor())),
            ),
            const Divider(),
            if (snap.hasError)
              const ListTile(title: Text('تعذّر تحميل الأخطاء'))
            else if (!snap.hasData)
              const Center(child: CircularProgressIndicator())
            else if (snap.data!.isEmpty)
              const ListTile(title: Text('لا توجد أخطاء مسجلة'))
            else
              for (final e in snap.data!)
                ExpansionTile(
                  title: Text('${e['message']}',
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${e['platform']} · ${e['created_at']}'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: SelectableText('${e['stack']}',
                          textDirection: TextDirection.ltr),
                    ),
                  ],
                ),
          ]),
        ),
      );
}
