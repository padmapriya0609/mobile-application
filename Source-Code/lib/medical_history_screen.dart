import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class MedicalHistoryRecord {
  const MedicalHistoryRecord({
    required this.id,
    required this.type,
    required this.title,
    required this.description,
    required this.occurredOn,
    required this.resolvedOn,
    required this.provider,
    required this.hospital,
    required this.status,
    required this.notes,
  });

  final int id;
  final String type;
  final String title;
  final String? description;
  final String? occurredOn;
  final String? resolvedOn;
  final String? provider;
  final String? hospital;
  final String status;
  final String? notes;
}

class MedicalHistoryScreen extends StatefulWidget {
  const MedicalHistoryScreen({
    required this.childId,
    required this.childName,
    super.key,
  });

  final int childId;
  final String childName;

  static const apiBaseUrl = String.fromEnvironment(
    'AUTH_API_URL',
    defaultValue: 'http://10.0.2.2:3000',
  );

  @override
  State<MedicalHistoryScreen> createState() => _MedicalHistoryScreenState();
}

class _MedicalHistoryScreenState extends State<MedicalHistoryScreen> {
  static const navy = Color(0xFF183B66);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  bool _isLoading = true;
  List<MedicalHistoryRecord> _records = [];

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<String?> _token() => _storage.read(key: 'auth_token');

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    if (token == null || token.isEmpty) {
      throw Exception('Your session has expired');
    }
    final request = http.Request(
      method,
      Uri.parse('${MedicalHistoryScreen.apiBaseUrl}$path'),
    )
      ..headers['Content-Type'] = 'application/json'
      ..headers['Authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);

    final result =
        await http.Response.fromStream(await request.send());
    final decoded = result.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(result.body) as Map<String, dynamic>;
    if (result.statusCode < 200 || result.statusCode >= 300) {
      throw Exception(
        decoded['message']?.toString() ?? 'Request failed',
      );
    }
    return decoded;
  }

  Future<void> _loadRecords() async {
    setState(() => _isLoading = true);
    try {
      final result = await _request(
        'GET',
        '/children/${widget.childId}/medical-history',
      );
      final rows = (result['records'] as List).cast<Map>();
      if (!mounted) return;
      setState(() {
        _records = rows
            .map(
              (row) => MedicalHistoryRecord(
                id: int.parse(row['id'].toString()),
                type: row['type'].toString(),
                title: row['title'].toString(),
                description: row['description']?.toString(),
                occurredOn: row['occurredOn']?.toString(),
                resolvedOn: row['resolvedOn']?.toString(),
                provider: row['provider']?.toString(),
                hospital: row['hospital']?.toString(),
                status: row['status'].toString(),
                notes: row['notes']?.toString(),
              ),
            )
            .toList();
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showRecordDialog({MedicalHistoryRecord? record}) async {
    final titleController = TextEditingController(text: record?.title);
    final descriptionController =
        TextEditingController(text: record?.description);
    final providerController =
        TextEditingController(text: record?.provider);
    final hospitalController =
        TextEditingController(text: record?.hospital);
    final notesController = TextEditingController(text: record?.notes);
    String type = record?.type ?? 'Illness';
    String status = record?.status ?? 'Resolved';
    DateTime? occurredOn = record?.occurredOn == null
        ? null
        : DateTime.tryParse(record!.occurredOn!);
    DateTime? resolvedOn = record?.resolvedOn == null
        ? null
        : DateTime.tryParse(record!.resolvedOn!);

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                record == null
                    ? 'Add medical history'
                    : 'Edit medical history',
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: type,
                      decoration: const InputDecoration(
                        labelText: 'Record type',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Illness',
                          child: Text('Previous illness'),
                        ),
                        DropdownMenuItem(
                          value: 'Surgery',
                          child: Text('Surgery'),
                        ),
                        DropdownMenuItem(
                          value: 'Medical condition',
                          child: Text('Medical condition'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => type = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleController,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 150,
                      decoration: const InputDecoration(
                        labelText: 'Name or title',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descriptionController,
                      maxLines: 3,
                      maxLength: 1000,
                      decoration: const InputDecoration(
                        labelText: 'Description',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final date = await showDatePicker(
                          context: dialogContext,
                          initialDate: occurredOn ??
                              DateTime.now(),
                          firstDate: DateTime(1900),
                          lastDate: DateTime.now(),
                        );
                        if (date != null) {
                          setDialogState(() => occurredOn = date);
                        }
                      },
                      icon: const Icon(Icons.event_outlined),
                      label: Text(
                        occurredOn == null
                            ? 'Select occurred date'
                            : 'Occurred: ${occurredOn!.year}-${occurredOn!.month.toString().padLeft(2, '0')}-${occurredOn!.day.toString().padLeft(2, '0')}',
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final date = await showDatePicker(
                          context: dialogContext,
                          initialDate: resolvedOn ??
                              occurredOn ??
                              DateTime.now(),
                          firstDate: DateTime(1900),
                          lastDate: DateTime.now(),
                        );
                        if (date != null) {
                          setDialogState(() => resolvedOn = date);
                        }
                      },
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text(
                        resolvedOn == null
                            ? 'Select resolved date'
                            : 'Resolved: ${resolvedOn!.year}-${resolvedOn!.month.toString().padLeft(2, '0')}-${resolvedOn!.day.toString().padLeft(2, '0')}',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: status,
                      decoration:
                          const InputDecoration(labelText: 'Status'),
                      items: const [
                        DropdownMenuItem(
                          value: 'Active',
                          child: Text('Active'),
                        ),
                        DropdownMenuItem(
                          value: 'Resolved',
                          child: Text('Resolved'),
                        ),
                        DropdownMenuItem(
                          value: 'Ongoing',
                          child: Text('Ongoing'),
                        ),
                        DropdownMenuItem(
                          value: 'Unknown',
                          child: Text('Unknown'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => status = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: providerController,
                      maxLength: 150,
                      decoration: const InputDecoration(
                        labelText: 'Provider (optional)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: hospitalController,
                      maxLength: 150,
                      decoration: const InputDecoration(
                        labelText: 'Hospital or clinic (optional)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesController,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        labelText: 'Notes',
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text(record == null ? 'Add' : 'Update'),
                ),
              ],
            );
          },
        );
      },
    );

    final title = titleController.text.trim();
    final description = descriptionController.text.trim();
    final provider = providerController.text.trim();
    final hospital = hospitalController.text.trim();
    final notes = notesController.text.trim();
    titleController.dispose();
    descriptionController.dispose();
    providerController.dispose();
    hospitalController.dispose();
    notesController.dispose();

    if (saved != true) return;
    if (title.length < 2) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a name or title')),
      );
      return;
    }

    String? formatDate(DateTime? date) => date == null
        ? null
        : '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

    final body = {
      'type': type,
      'title': title,
      'description': description,
      'occurredOn': formatDate(occurredOn),
      'resolvedOn': formatDate(resolvedOn),
      'provider': provider,
      'hospital': hospital,
      'status': status,
      'notes': notes,
    };

    try {
      if (record == null) {
        await _request(
          'POST',
          '/children/${widget.childId}/medical-history',
          body: body,
        );
      } else {
        await _request(
          'PUT',
          '/children/${widget.childId}/medical-history/${record.id}',
          body: body,
        );
      }
      await _loadRecords();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            record == null
                ? 'Medical history added'
                : 'Medical history updated',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Previous Medical History')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showRecordDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Add history'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadRecords,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _records.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 80),
                      const Icon(
                        Icons.history_edu_outlined,
                        size: 64,
                        color: Color(0xFF4A86F7),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No medical history recorded for ${widget.childName}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: navy,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    itemCount: _records.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final record = _records[index];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFFE8F0FF),
                            child: Icon(
                              record.type == 'Surgery'
                                  ? Icons.local_hospital_outlined
                                  : record.type == 'Illness'
                                      ? Icons.sick_outlined
                                      : Icons.monitor_heart_outlined,
                              color: const Color(0xFF4A86F7),
                            ),
                          ),
                          title: Text(
                            record.title,
                            style: const TextStyle(
                              color: navy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            '${record.type}  |  ${record.status}'
                            '${record.occurredOn == null ? '' : '\nOccurred: ${record.occurredOn}'}'
                            '${record.resolvedOn == null ? '' : '\nResolved: ${record.resolvedOn}'}'
                            '${record.description == null || record.description!.isEmpty ? '' : '\n${record.description}'}'
                            '${record.provider == null || record.provider!.isEmpty ? '' : '\nProvider: ${record.provider}'}'
                            '${record.hospital == null || record.hospital!.isEmpty ? '' : '\nHospital: ${record.hospital}'}'
                            '${record.notes == null || record.notes!.isEmpty ? '' : '\nNotes: ${record.notes}'}',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            tooltip: 'Edit history',
                            onPressed: () =>
                                _showRecordDialog(record: record),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
