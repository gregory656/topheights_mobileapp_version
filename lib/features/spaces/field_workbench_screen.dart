import 'package:flutter/material.dart';
import '../../data/local_database.dart';

class FieldWorkbenchScreen extends StatefulWidget {
  const FieldWorkbenchScreen({super.key});
  @override
  State<FieldWorkbenchScreen> createState() => _FieldWorkbenchScreenState();
}

class _FieldWorkbenchScreenState extends State<FieldWorkbenchScreen> {
  List<Map<String, Object?>> jobs = [], sites = [], templates = [];
  bool loading = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  String get now => DateTime.now().toUtc().toIso8601String();
  String id() => DateTime.now().microsecondsSinceEpoch.toString();
  Future<void> _load() async {
    final db = await LocalDatabase.instance.database;
    final j = await db.query('field_jobs', orderBy: 'updated_at DESC');
    final s = await db.query('energy_sites');
    final t = await db.query('field_checklist_templates');
    if (!mounted) return;
    setState(() {
      jobs = j;
      sites = s;
      templates = t;
      loading = false;
    });
  }

  Future<String?> ask(String title, {String value = ''}) async {
    final c = TextEditingController(text: value);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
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

  Future<void> _newJob() async {
    final title = await ask('Job title or work order');
    if (title == null || title.isEmpty) return;
    final description = await ask('Work description') ?? '';
    final contact = await ask('Customer/site contact notes') ?? '';
    final planned = await ask('Planned window (optional)') ?? '';
    final priority = await ask('Priority (your choice)') ?? 'Normal';
    final db = await LocalDatabase.instance.database;
    final job = id();
    await db.insert('field_jobs', {
      'id': job,
      'title': title,
      'work_description': description,
      'contact_notes': contact,
      'planned_window': planned,
      'priority': priority,
      'status': 'Assigned locally · Not synced',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('field_job_events', {
      'id': id(),
      'job_id': job,
      'summary': 'Job created locally on this device.',
      'created_at': now,
    });
    if (sites.isNotEmpty) {
      final template = templates.isEmpty ? null : templates.first;
      if (template != null) {
        final items = (template['items'] as String).split('|');
        for (final item in items) {
          await db.insert('field_job_checklist', {
            'id': id(),
            'job_id': job,
            'title': item,
          });
        }
      }
    }
    await _load();
  }

  Future<void> _check(Map<String, Object?> item, bool? value) async {
    final db = await LocalDatabase.instance.database;
    final done = value == true;
    await db.update(
      'field_job_checklist',
      {'completed': done ? 1 : 0, 'completed_at': done ? now : ''},
      where: 'id = ?',
      whereArgs: [item['id']],
    );
    await db.insert('field_job_events', {
      'id': id(),
      'job_id': item['job_id'],
      'summary':
          'Checklist ${done ? 'completed' : 'reopened'}: ${item['title']}',
      'created_at': now,
    });
    await _load();
  }

  Future<void> _addPart(String jobId) async {
    final name = await ask('Part used');
    if (name == null || name.isEmpty) return;
    final raw = await ask('Quantity');
    final qty = int.tryParse(raw ?? '');
    if (qty == null || qty < 1) return;
    final db = await LocalDatabase.instance.database;
    await db.insert('field_job_parts', {
      'id': id(),
      'job_id': jobId,
      'name': name,
      'quantity': qty,
      'created_at': now,
    });
    await db.insert('field_job_events', {
      'id': id(),
      'job_id': jobId,
      'summary': 'Recorded $qty × $name used.',
      'created_at': now,
    });
    await _load();
  }

  Future<void> _saveReport(String jobId) async {
    final report = await ask('Work report');
    if (report == null) return;
    final handover = await ask('Customer handover notes') ?? '';
    final follow = await ask('Follow-up needed') ?? '';
    final test =
        await ask('Test reading (optional, e.g. Voltage: 230 V)') ?? '';
    final db = await LocalDatabase.instance.database;
    await db.update(
      'field_jobs',
      {
        'report': report,
        'handover_notes': handover,
        'follow_up': follow,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [jobId],
    );
    if (test.isNotEmpty) {
      final split = test.split(':');
      await db.insert('field_test_readings', {
        'id': id(),
        'job_id': jobId,
        'label': split.first.trim(),
        'value': split.length > 1 ? split[1].trim() : test,
        'unit': split.length > 2 ? split[2].trim() : '',
        'created_at': now,
      });
    }
    await db.insert('field_job_events', {
      'id': id(),
      'job_id': jobId,
      'summary': 'Work report saved locally by device user.',
      'created_at': now,
    });
    await _load();
  }

  Future<void> _status(Map<String, Object?> job) async {
    final status = await ask(
      'Update local job status',
      value: job['status'] as String,
    );
    if (status == null || status.isEmpty) return;
    final db = await LocalDatabase.instance.database;
    await db.update(
      'field_jobs',
      {'status': status, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [job['id']],
    );
    await db.insert('field_job_events', {
      'id': id(),
      'job_id': job['id'],
      'summary': 'Status changed to $status. Local record only.',
      'created_at': now,
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Field Workbench',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 6),
        const Text(
          'Offline job records saved on this device. Local assignments and reports are not synced or delivered to the office.',
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _newJob,
            icon: const Icon(Icons.add),
            label: const Text('Create local job'),
          ),
        ),
        if (jobs.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'No local jobs yet. Create a job to capture checklists, parts and handover notes.',
              ),
            ),
          ),
        for (final job in jobs) _jobCard(job),
      ],
    );
  }

  Widget _jobCard(Map<String, Object?> j) {
    final id = j['id'] as String;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        title: Text(j['title'] as String),
        subtitle: Text('${j['priority']} · ${j['status']} · Not synced'),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(j['work_description'] as String),
                Text('Contact: ${j['contact_notes']}'),
                Text('Planned: ${j['planned_window']}'),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => _status(j),
                      child: const Text('Update status'),
                    ),
                    TextButton(
                      onPressed: () => _addPart(id),
                      child: const Text('Record part'),
                    ),
                    TextButton(
                      onPressed: () => _saveReport(id),
                      child: const Text('Work report'),
                    ),
                  ],
                ),
                const Divider(),
                const Text(
                  'Checklist · locally entered template; not a certification',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                FutureBuilder<List<Map<String, Object?>>>(
                  future: LocalDatabase.instance.database.then(
                    (db) => db.query(
                      'field_job_checklist',
                      where: 'job_id = ?',
                      whereArgs: [id],
                    ),
                  ),
                  builder: (c, s) => Column(
                    children: [
                      for (final item in s.data ?? [])
                        CheckboxListTile(
                          dense: true,
                          title: Text(item['title'] as String),
                          subtitle: Text(
                            (item['completed_at'] as String).isEmpty
                                ? 'Not completed'
                                : 'Completed ${item['completed_at']}',
                          ),
                          value: item['completed'] == 1,
                          onChanged: (v) => _check(item, v),
                        ),
                    ],
                  ),
                ),
                FutureBuilder<List<Map<String, Object?>>>(
                  future: LocalDatabase.instance.database.then(
                    (db) => db.query(
                      'field_job_parts',
                      where: 'job_id = ?',
                      whereArgs: [id],
                    ),
                  ),
                  builder: (c, s) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final p in s.data ?? [])
                        Text('Part: ${p['quantity']} × ${p['name']}'),
                    ],
                  ),
                ),
                if ((j['report'] as String).isNotEmpty)
                  Text('Report: ${j['report']}'),
                if ((j['handover_notes'] as String).isNotEmpty)
                  Text('Handover: ${j['handover_notes']}'),
                if ((j['follow_up'] as String).isNotEmpty)
                  Text('Follow-up: ${j['follow_up']}'),
                const Text(
                  'Activity · local device time',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                FutureBuilder<List<Map<String, Object?>>>(
                  future: LocalDatabase.instance.database.then(
                    (db) => db.query(
                      'field_job_events',
                      where: 'job_id = ?',
                      whereArgs: [id],
                      orderBy: 'created_at DESC',
                    ),
                  ),
                  builder: (c, s) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final e in s.data ?? [])
                        Text('${e['created_at']} · ${e['summary']}'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
