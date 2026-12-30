import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'symptom_severity_screen.dart';

class SymptomRecord {
  const SymptomRecord({
    required this.id,
    required this.symptom,
    required this.description,
    required this.observationDetails,
    required this.severity,
    required this.notes,
    required this.onsetAt,
    required this.durationValue,
    required this.durationUnit,
    required this.status,
    required this.recordedAt,
  });

  final int id;
  final String symptom;
  final String? description;
  final String? observationDetails;
  final String severity;
  final String? notes;
  final String onsetAt;
  final int durationValue;
  final String durationUnit;
  final String status;
  final String recordedAt;
}

class SymptomOnsetScreen extends StatefulWidget {
  const SymptomOnsetScreen({
    required this.initialValue,
    super.key,
  });

  final DateTime initialValue;

  @override
  State<SymptomOnsetScreen> createState() => _SymptomOnsetScreenState();
}

class _SymptomOnsetScreenState extends State<SymptomOnsetScreen> {
  late DateTime _selectedDateTime;

  @override
  void initState() {
    super.initState();
    _selectedDateTime = widget.initialValue;
  }

  Future<void> _selectDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date == null) return;
    setState(() {
      _selectedDateTime = DateTime(
        date.year,
        date.month,
        date.day,
        _selectedDateTime.hour,
        _selectedDateTime.minute,
      );
    });
  }

  Future<void> _selectTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDateTime),
    );
    if (time == null) return;
    setState(() {
      _selectedDateTime = DateTime(
        _selectedDateTime.year,
        _selectedDateTime.month,
        _selectedDateTime.day,
        time.hour,
        time.minute,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isFuture = _selectedDateTime.isAfter(now);
    final dateText =
        '${_selectedDateTime.year}-${_selectedDateTime.month.toString().padLeft(2, '0')}-${_selectedDateTime.day.toString().padLeft(2, '0')}';
    final timeText =
        '${_selectedDateTime.hour.toString().padLeft(2, '0')}:${_selectedDateTime.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(title: const Text('When Did Symptoms Start?')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      size: 48,
                      color: Color(0xFF4A86F7),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Select when the symptoms first appeared',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF183B66),
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 24),
                    OutlinedButton.icon(
                      onPressed: _selectDate,
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: Text(dateText),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _selectTime,
                      icon: const Icon(Icons.access_time_rounded),
                      label: Text(timeText),
                    ),
                    if (isFuture)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text(
                          'The selected date and time cannot be in the future.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: isFuture
                          ? null
                          : () => Navigator.pop(context, _selectedDateTime),
                      child: const Text('Use this date and time'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SymptomTrackerScreen extends StatefulWidget {
  const SymptomTrackerScreen({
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
  State<SymptomTrackerScreen> createState() => _SymptomTrackerScreenState();
}

class _SymptomTrackerScreenState extends State<SymptomTrackerScreen> {
  static const blue = Color(0xFF4A86F7);
  static const navy = Color(0xFF183B66);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _observationController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _durationController =
      TextEditingController(text: '1');
  final Set<String> _selectedSymptoms = {};
  String _severity = 'Mild';
  String _durationUnit = 'Hours';
  String _status = 'Active';
  DateTime _symptomOnsetAt = DateTime.now();
  bool _isSaving = false;
  bool _isLoading = true;
  List<SymptomRecord> _records = [];

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _observationController.dispose();
    _notesController.dispose();
    _durationController.dispose();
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
      Uri.parse('${SymptomTrackerScreen.apiBaseUrl}$path'),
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
      throw Exception(decoded['message']?.toString() ?? 'Request failed');
    }
    return decoded;
  }

  Future<void> _loadRecords() async {
    setState(() => _isLoading = true);
    try {
      final result = await _request(
        'GET',
        '/children/${widget.childId}/symptoms',
      );
      final rows = (result['symptoms'] as List).cast<Map>();
      if (!mounted) return;
      setState(() {
        _records = rows
            .map(
              (row) => SymptomRecord(
                id: int.parse(row['id'].toString()),
                symptom: row['symptom'].toString(),
                description: row['description']?.toString(),
                observationDetails: row['observationDetails']?.toString(),
                severity: row['severity'].toString(),
                notes: row['notes']?.toString(),
                onsetAt: row['onsetAt']?.toString() ??
                    row['recordedAt'].toString(),
                durationValue:
                    int.tryParse(row['durationValue']?.toString() ?? '') ?? 0,
                durationUnit:
                    row['durationUnit']?.toString() ?? 'Hours',
                status: row['status']?.toString() ?? 'Active',
                recordedAt: row['recordedAt'].toString(),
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

  Future<void> _updateDurationStatus(SymptomRecord record) async {
    final durationController =
        TextEditingController(text: record.durationValue.toString());
    String durationUnit = record.durationUnit;
    String status = record.status;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Update symptom duration'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: durationController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Duration',
                      prefixIcon: Icon(Icons.timelapse_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: durationUnit,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: const [
                      DropdownMenuItem(value: 'Hours', child: Text('Hours')),
                      DropdownMenuItem(value: 'Days', child: Text('Days')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => durationUnit = value);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: status,
                    decoration:
                        const InputDecoration(labelText: 'Current status'),
                    items: const [
                      DropdownMenuItem(value: 'Active', child: Text('Active')),
                      DropdownMenuItem(
                        value: 'Improving',
                        child: Text('Improving'),
                      ),
                      DropdownMenuItem(
                        value: 'Resolved',
                        child: Text('Resolved'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => status = value);
                    },
                  ),
                ],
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

    final duration = int.tryParse(durationController.text.trim());
    durationController.dispose();
    if (saved != true) return;
    if (duration == null || duration < 1 || duration > 365) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a duration from 1 to 365')),
      );
      return;
    }

    try {
      await _request(
        'PUT',
        '/children/${widget.childId}/symptoms/${record.id}',
        body: {
          'durationValue': duration,
          'durationUnit': durationUnit,
          'status': status,
        },
      );
      await _loadRecords();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Symptom duration updated')),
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

  Future<void> _saveSymptoms() async {
    if (_selectedSymptoms.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one symptom')),
      );
      return;
    }
    final duration = int.tryParse(_durationController.text.trim());
    if (duration == null || duration < 1 || duration > 365) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a duration from 1 to 365'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await _request(
        'POST',
        '/children/${widget.childId}/symptoms',
        body: {
          'symptoms': _selectedSymptoms.toList(),
          'description': _descriptionController.text.trim(),
          'observationDetails': _observationController.text.trim(),
          'severity': _severity,
          'durationValue': duration,
          'durationUnit': _durationUnit,
          'status': _status,
          'notes': _notesController.text.trim(),
          'onsetAt': _symptomOnsetAt.toIso8601String(),
        },
      );
      if (!mounted) return;
      setState(() {
        _selectedSymptoms.clear();
        _descriptionController.clear();
        _observationController.clear();
        _notesController.clear();
        _durationController.text = '1';
        _severity = 'Mild';
        _durationUnit = 'Hours';
        _status = 'Active';
        _symptomOnsetAt = DateTime.now();
      });
      await _loadRecords();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Symptom record saved')),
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

  @override
  Widget build(BuildContext context) {
    const symptoms = ['Fever', 'Cough', 'Cold', 'Headache'];

    return Scaffold(
      appBar: AppBar(title: const Text('Symptom Tracker')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Record symptoms for ${widget.childName}',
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Select symptoms',
                      style: TextStyle(
                        color: navy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: symptoms.map((symptom) {
                        final selected = _selectedSymptoms.contains(symptom);
                        return FilterChip(
                          label: Text(symptom),
                          selected: selected,
                          selectedColor: const Color(0xFFFFDDE0),
                          checkmarkColor: const Color(0xFFC85D67),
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
                    OutlinedButton.icon(
                      onPressed: () async {
                        final result =
                            await Navigator.of(context).push<
                                SeverityObservationResult>(
                          MaterialPageRoute<
                              SeverityObservationResult>(
                            builder: (_) => SymptomSeverityScreen(
                              initialSeverity: _severity,
                              initialObservationDetails:
                                  _observationController.text,
                              initialNotes: _notesController.text,
                            ),
                          ),
                        );
                        if (result != null) {
                          setState(() {
                            _severity = result.severity;
                            _observationController.text =
                                result.observationDetails;
                            _notesController.text = result.notes;
                          });
                        }
                      },
                      icon: const Icon(Icons.speed_rounded),
                      label: Text(
                        'Severity: $_severity'
                        '${_observationController.text.isEmpty ? '' : '  |  Observations added'}',
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Observations are recorded only; no diagnosis is provided.',
                        style: TextStyle(
                          color: Color(0xFF73849A),
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _durationController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Duration',
                              prefixIcon: Icon(Icons.timelapse_rounded),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _durationUnit,
                            decoration:
                                const InputDecoration(labelText: 'Unit'),
                            items: const [
                              DropdownMenuItem(
                                value: 'Hours',
                                child: Text('Hours'),
                              ),
                              DropdownMenuItem(
                                value: 'Days',
                                child: Text('Days'),
                              ),
                            ],
                            onChanged: (value) {
                              if (value != null) {
                                setState(() => _durationUnit = value);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      value: _status,
                      decoration: const InputDecoration(
                        labelText: 'Current status',
                        prefixIcon: Icon(Icons.monitor_heart_outlined),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Active', child: Text('Active')),
                        DropdownMenuItem(
                          value: 'Improving',
                          child: Text('Improving'),
                        ),
                        DropdownMenuItem(value: 'Resolved', child: Text('Resolved')),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _status = value);
                      },
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _descriptionController,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        labelText: 'Symptom description',
                        alignLabelWithHint: true,
                        hintText: 'Describe how the symptoms appear',
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final selected = await Navigator.of(context).push<DateTime>(
                          MaterialPageRoute<DateTime>(
                            builder: (_) => SymptomOnsetScreen(
                              initialValue: _symptomOnsetAt,
                            ),
                          ),
                        );
                        if (selected != null) {
                          setState(() => _symptomOnsetAt = selected);
                        }
                      },
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: Text('First appeared: '
                        '${_symptomOnsetAt.year}-${_symptomOnsetAt.month.toString().padLeft(2, '0')}-${_symptomOnsetAt.day.toString().padLeft(2, '0')} '
                        '${_symptomOnsetAt.hour.toString().padLeft(2, '0')}:${_symptomOnsetAt.minute.toString().padLeft(2, '0')}',
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: _isSaving ? null : _saveSymptoms,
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
                        label: const Text('Save symptom record'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Recent records',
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
                    'No symptom records yet',
                    style: TextStyle(color: Color(0xFF73849A)),
                  ),
                ),
              )
            else
              ..._records.map(
                (record) => Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFFFE5E7),
                      child: Icon(
                        Icons.sick_outlined,
                        color: Color(0xFFC85D67),
                      ),
                    ),
                    title: Text(
                      record.symptom,
                      style: const TextStyle(
                        color: navy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '${record.severity}  |  First appeared: ${record.onsetAt}'
                      '\nDuration: ${record.durationValue} ${record.durationUnit}  |  Status: ${record.status}'
                      '${record.description == null || record.description!.isEmpty ? '' : '\nDescription: ${record.description}'}'
                      '${record.observationDetails == null || record.observationDetails!.isEmpty ? '' : '\nObservations: ${record.observationDetails}'}'
                      '${record.notes == null || record.notes!.isEmpty ? '' : '\n${record.notes}'}',
                    ),
                    isThreeLine: true,
                    trailing: IconButton(
                      tooltip: 'Update duration and status',
                      onPressed: () => _updateDurationStatus(record),
                      icon: const Icon(Icons.edit_calendar_outlined),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
