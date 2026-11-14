import 'package:flutter/material.dart';
import '../../data/local_database.dart';

class MyEnergyScreen extends StatefulWidget {
  const MyEnergyScreen({super.key});
  @override
  State<MyEnergyScreen> createState() => _MyEnergyScreenState();
}

class _MyEnergyScreenState extends State<MyEnergyScreen> {
  List<Map<String, Object?>> sites = [],
      readings = [],
      maintenance = [],
      tickets = [],
      documents = [],
      equipment = [];
  bool loading = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await LocalDatabase.instance.database;
    final s = await db.query('energy_sites', orderBy: 'updated_at DESC');
    Future<List<Map<String, Object?>>> all(String table) =>
        db.query(table, orderBy: 'created_at DESC');
    final r = await all('energy_readings'),
        m = await all('maintenance_records'),
        t = await all('service_tickets'),
        d = await all('energy_documents'),
        e = await db.query('site_equipment');
    if (!mounted) return;
    setState(() {
      sites = s;
      readings = r;
      maintenance = m;
      tickets = t;
      documents = d;
      equipment = e;
      loading = false;
    });
  }

  String _id() => '${DateTime.now().microsecondsSinceEpoch}';
  String _now() => DateTime.now().toIso8601String();
  Future<String?> _text(String title, {String initial = ''}) async {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _addSite() async {
    final name = await _text('Installation name');
    if (name == null || name.isEmpty) return;
    final address = await _text('Address (optional)') ?? '';
    final db = await LocalDatabase.instance.database;
    final now = _now();
    await db.insert('energy_sites', {
      'id': _id(),
      'name': name,
      'address': address,
      'created_at': now,
      'updated_at': now,
    });
    await _load();
  }

  Future<String?> _chooseSite() async => sites.isEmpty
      ? null
      : showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('Choose installation'),
            children: [
              for (final s in sites)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, s['id'] as String),
                  child: Text(s['name'] as String),
                ),
            ],
          ),
        );
  Future<void> _addReading() async {
    final site = await _chooseSite();
    if (site == null) return;
    final meter = await _text('Meter or device');
    if (meter == null || meter.isEmpty) return;
    final val = await _text('Reading value');
    final value = double.tryParse(val ?? '');
    if (value == null) return;
    final unit = await _text('Unit (for example kWh)');
    if (unit == null || unit.isEmpty) return;
    final db = await LocalDatabase.instance.database;
    await db.insert('energy_readings', {
      'id': _id(),
      'site_id': site,
      'meter': meter,
      'value': value,
      'unit': unit,
      'recorded_at': _now(),
      'source': 'User entered',
    });
    await _load();
  }

  Future<void> _addMaintenance() async {
    final site = await _chooseSite();
    if (site == null) return;
    final title = await _text('Maintenance task');
    if (title == null || title.isEmpty) return;
    final due = await _text('Due date (YYYY-MM-DD, optional)') ?? '';
    final guidance = await _text('Manufacturer guidance (optional)') ?? '';
    final db = await LocalDatabase.instance.database;
    await db.insert('maintenance_records', {
      'id': _id(),
      'site_id': site,
      'title': title,
      'due_on': due,
      'manufacturer_guidance': guidance,
      'created_at': _now(),
    });
    await _load();
  }

  Future<void> _addTicket() async {
    final site = await _chooseSite();
    final category = await _text('Issue category');
    if (category == null || category.isEmpty) return;
    final desc = await _text('Describe the issue');
    if (desc == null || desc.isEmpty) return;
    final sev = await _text('Severity (your choice)');
    if (sev == null || sev.isEmpty) return;
    final pref = await _text('Contact preference') ?? '';
    final db = await LocalDatabase.instance.database;
    final id = 'TH-${DateTime.now().millisecondsSinceEpoch}';
    final now = _now();
    await db.insert('service_tickets', {
      'id': id,
      'site_id': site,
      'category': category,
      'description': desc,
      'severity': sev,
      'contact_preference': pref,
      'status': 'Local draft',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('service_ticket_events', {
      'id': _id(),
      'ticket_id': id,
      'summary': 'Ticket saved locally on this device. Not sent to support.',
      'created_at': now,
    });
    await _load();
  }

  Future<void> _addDocument() async {
    final site = await _chooseSite();
    if (site == null) return;
    final name = await _text('Document name');
    if (name == null || name.isEmpty) return;
    final kind = await _text('Document type (handover, warranty, service)');
    if (kind == null || kind.isEmpty) return;
    final ref = await _text('Local file reference (optional)') ?? '';
    final db = await LocalDatabase.instance.database;
    await db.insert('energy_documents', {
      'id': _id(),
      'site_id': site,
      'name': name,
      'kind': kind,
      'reference': ref,
      'created_at': _now(),
    });
    await _load();
  }

  Future<void> _addEquipment() async {
    final site = await _chooseSite();
    if (site == null) return;
    final name = await _text('Equipment name');
    if (name == null || name.isEmpty) return;
    final serial = await _text('Serial number (optional)') ?? '';
    final model = await _text('Model (optional)') ?? '';
    final db = await LocalDatabase.instance.database;
    await db.insert('site_equipment', {
      'id': _id(),
      'site_id': site,
      'name': name,
      'serial_number': serial,
      'model': model,
    });
    await _load();
  }

  Future<void> _delete(String table, String id) async {
    final db = await LocalDatabase.instance.database;
    await db.delete(table, where: 'id = ?', whereArgs: [id]);
    await _load();
  }

  @override
  Widget build(BuildContext context) => loading
      ? const Center(child: CircularProgressIndicator())
      : ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'My Energy',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 6),
            const Text(
              'Your locally recorded installations, documents, readings and care history. Nothing here is live telemetry; records stay on this device.',
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _action(
                  'Add installation',
                  Icons.add_home_work_outlined,
                  _addSite,
                ),
                _action(
                  'Add equipment',
                  Icons.solar_power_outlined,
                  _addEquipment,
                ),
                _action('Add manual reading', Icons.show_chart, _addReading),
                _action(
                  'Add maintenance',
                  Icons.build_outlined,
                  _addMaintenance,
                ),
                _action(
                  'Create service ticket',
                  Icons.support_agent,
                  _addTicket,
                ),
                _action(
                  'Add document',
                  Icons.description_outlined,
                  _addDocument,
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (sites.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(22),
                  child: Text(
                    'No installation recorded yet. Add an installation to keep your equipment, handover documents and service history together.',
                  ),
                ),
              ),
            for (final s in sites)
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ExpansionTile(
                  title: Text(s['name'] as String),
                  subtitle: Text(
                    (s['address'] as String).isEmpty
                        ? 'Installation details saved locally'
                        : s['address'] as String,
                  ),
                  children: [
                    for (final e in equipment.where(
                      (x) => x['site_id'] == s['id'],
                    ))
                      ListTile(
                        leading: const Icon(Icons.solar_power),
                        title: Text(e['name'] as String),
                        subtitle: Text(
                          'Model ${e['model']} · Serial ${e['serial_number']}',
                        ),
                      ),
                    for (final d in documents.where(
                      (x) => x['site_id'] == s['id'],
                    ))
                      ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(d['name'] as String),
                        subtitle: Text('${d['kind']} · ${d['reference']}'),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () =>
                              _delete('energy_documents', d['id'] as String),
                        ),
                      ),
                    for (final r in readings.where(
                      (x) => x['site_id'] == s['id'],
                    ))
                      ListTile(
                        leading: const Icon(Icons.show_chart),
                        title: Text(
                          '${r['value']} ${r['unit']} · ${r['meter']}',
                        ),
                        subtitle: Text('User entered · ${r['recorded_at']}'),
                      ),
                    for (final m in maintenance.where(
                      (x) => x['site_id'] == s['id'],
                    ))
                      ListTile(
                        leading: const Icon(Icons.build_outlined),
                        title: Text(m['title'] as String),
                        subtitle: Text(
                          'Due ${m['due_on']} · ${m['manufacturer_guidance']}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () =>
                              _delete('maintenance_records', m['id'] as String),
                        ),
                      ),
                    for (final t in tickets.where(
                      (x) => x['site_id'] == s['id'],
                    ))
                      ListTile(
                        leading: const Icon(Icons.confirmation_number_outlined),
                        title: Text('${t['id']} · ${t['category']}'),
                        subtitle: Text(
                          'Local draft · Not sent to support · ${t['description']}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () =>
                              _delete('service_tickets', t['id'] as String),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
  Widget _action(String label, IconData icon, VoidCallback onTap) => ActionChip(
    avatar: Icon(icon, size: 18),
    label: Text(label),
    onPressed: onTap,
  );
}
