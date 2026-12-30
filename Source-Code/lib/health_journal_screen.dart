import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class HealthJournalRecord {
  const HealthJournalRecord({
    required this.id,
    required this.journalDate,
    required this.observations,
    required this.symptoms,
    required this.notes,
  });

  final int id;
  final String journalDate;
  final String observations;
  final String symptoms;
  final String? notes;
}

class HealthJournalScreen extends StatefulWidget {
  const HealthJournalScreen({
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
  State<HealthJournalScreen> createState() => _HealthJournalScreenState();
}

class _HealthJournalScreenState extends State<HealthJournalScreen> {
  static const navy = Color(0xFF183B66);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final TextEditingController _observationsController =
      TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final Set<String> _selectedSymptoms = {};
  DateTime _journalDate = DateTime.now();
  bool _isLoading = true;
  bool _isSaving = false;
  List<HealthJournalRecord> _records = [];

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  @override
  void dispose() {
    _observationsController.dispose();
    _notesController.dispose();
    super.dispose();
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
      Uri.parse('${HealthJournalScreen.apiBaseUrl}$path'),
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

  String get _dateText =>
      '${_journalDate.year}-${_journalDate.month.toString().padLeft(2, '0')}-${_journalDate.day.toString().padLeft(2, '0')}';

  Future<void> _loadRecords() async {
    setState(() => _isLoading = true);
    try {
      final result = await _request(
        'GET',
        '/children/${widget.childId}/health-journal',
      );
      final rows = (result['records'] as List).cast<Map>();
      if (!mounted) return;
      setState(() {
        _records = rows
            .map(
              (row) => HealthJournalRecord(
                id: int.parse(row['id'].toString()),
                journalDate: row['journalDate'].toString(),
                observations: row['observations'].toString(),
                symptoms: row['symptoms']?.toString() ?? '',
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

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _journalDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date == null) return;
    setState(() {
      _journalDate = date;
      _observationsController.clear();
      _notesController.clear();
      _selectedSymptoms.clear();
    });
  }

  Future<void> _saveRecord() async {
    final observations = _observationsController.text.trim();
    if (observations.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a daily health observation'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await _request(
        'PUT',
        '/children/${widget.childId}/health-journal',
        body: {
          'journalDate': _dateText,
          'observations': observations,
          'symptoms': _selectedSymptoms.toList(),
          'notes': _notesController.text.trim(),
        },
      );
      if (!mounted) return;
      await _loadRecords();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Daily health journal saved')),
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
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _editRecord(HealthJournalRecord record) async {
    final observationsController =
        TextEditingController(text: record.observations);
    final notesController = TextEditingController(text: record.notes);
    final selectedSymptoms = record.symptoms
        .split(', ')
        .where((value) => value.isNotEmpty)
        .toSet();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Edit ${record.journalDate}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: observationsController,
                      maxLines: 4,
                      maxLength: 1000,
                      decoration: const InputDecoration(
                        labelText: 'Observations',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Symptoms',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: const [
                        'Fever',
                        'Cough',
                        'Cold',
                        'Headache',
                        'Fatigue',
                        'Stomach pain',
                        'Rash',
                        'Other',
                      ].map((symptom) {
                        return FilterChip(
                          label: Text(symptom),
                          selected: selectedSymptoms.contains(symptom),
                          onSelected: (value) {
                            setDialogState(() {
                              if (value) {
                                selectedSymptoms.add(symptom);
                              } else {
                                selectedSymptoms.remove(symptom);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesController,
                      maxLines: 4,
                      maxLength: 1000,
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
                  child: const Text('Update'),
                ),
              ],
            );
          },
        );
      },
    );

    final observations = observationsController.text.trim();
    final notes = notesController.text.trim();
    observationsController.dispose();
    notesController.dispose();

    if (saved != true) return;
    if (observations.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Observations cannot be empty'),
        ),
      );
      return;
    }

    try {
      await _request(
        'PUT',
        '/children/${widget.childId}/health-journal',
        body: {
          'journalDate': record.journalDate,
          'observations': observations,
          'symptoms': selectedSymptoms.toList(),
          'notes': notes,
        },
      );
      await _loadRecords();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Journal entry updated')),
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
    const symptomOptions = [
      'Fever',
      'Cough',
      'Cold',
      'Headache',
      'Fatigue',
      'Stomach pain',
      'Rash',
      'Other',
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Daily Health Journal')),
      body: RefreshIndicator(
        onRefresh: _loadRecords,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Journal for ${widget.childName}',
                style: const TextStyle(
                  color: navy,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text(_dateText),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _observationsController,
                        maxLines: 4,
                        maxLength: 1000,
                        decoration: const InputDecoration(
                          labelText: 'Daily observations',
                          alignLabelWithHint: true,
                          hintText: 'Describe what you observed today',
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Symptoms',
                        style: TextStyle(
                          color: navy,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: symptomOptions.map((symptom) {
                          final selected =
                              _selectedSymptoms.contains(symptom);
                          return FilterChip(
                            label: Text(symptom),
                            selected: selected,
                            onSelected: (value) {
                              setState(() {
                                if (value) {
                                  _selectedSymptoms.add(symptom);
                                } else {
                                  _selectedSymptoms.remove(symptom);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _notesController,
                        maxLines: 4,
                        maxLength: 1000,
                        decoration: const InputDecoration(
                          labelText: 'Notes',
                          alignLabelWithHint: true,
                          hintText: 'Additional details or concerns',
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'These are parent observations, not a diagnosis.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF73849A),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: _isSaving ? null : _saveRecord,
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: const Text('Save journal entry'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Journal history',
                style: TextStyle(
                  color: navy,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              if (_isLoading)
                const Center(child: CircularProgressIndicator())
              else if (_records.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No journal entries yet',
                      style: TextStyle(color: Color(0xFF73849A)),
                    ),
                  ),
                )
              else
                ..._records.map(
                  (record) => Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFFFF0D9),
                        child: Icon(
                          Icons.menu_book_outlined,
                          color: Color(0xFFE79A3B),
                        ),
                      ),
                      title: Text(
                        record.journalDate,
                        style: const TextStyle(
                          color: navy,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: Text(
                        'Observations: ${record.observations}'
                        '${record.symptoms.isEmpty ? '' : '\nSymptoms: ${record.symptoms}'}'
                        '${record.notes == null || record.notes!.isEmpty ? '' : '\nNotes: ${record.notes}'}',
                      ),
                      isThreeLine: true,
                      trailing: IconButton(
                        tooltip: 'Edit entry',
                        onPressed: () => _editRecord(record),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
