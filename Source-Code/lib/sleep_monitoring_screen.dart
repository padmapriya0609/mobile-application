import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class SleepRecord {
  const SleepRecord({
    required this.id,
    required this.recordDate,
    required this.sleepHours,
    required this.wakeTime,
    required this.interruptions,
    required this.sleepQuality,
    required this.notes,
  });

  final int id;
  final String recordDate;
  final double sleepHours;
  final String wakeTime;
  final int interruptions;
  final String sleepQuality;
  final String? notes;
}

class SleepMonitoringScreen extends StatefulWidget {
  const SleepMonitoringScreen({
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
  State<SleepMonitoringScreen> createState() =>
      _SleepMonitoringScreenState();
}

class _SleepMonitoringScreenState extends State<SleepMonitoringScreen> {
  static const navy = Color(0xFF183B66);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final TextEditingController _hoursController =
      TextEditingController(text: '8');
  final TextEditingController _interruptionsController =
      TextEditingController(text: '0');
  final TextEditingController _notesController = TextEditingController();
  DateTime _recordDate = DateTime.now();
  TimeOfDay _wakeTime = const TimeOfDay(hour: 7, minute: 0);
  String _sleepQuality = 'Good';
  bool _isLoading = true;
  bool _isSaving = false;
  List<SleepRecord> _records = [];

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  @override
  void dispose() {
    _hoursController.dispose();
    _interruptionsController.dispose();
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
      Uri.parse('${SleepMonitoringScreen.apiBaseUrl}$path'),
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
      final result =
          await _request('GET', '/children/${widget.childId}/sleep');
      final rows = (result['records'] as List).cast<Map>();
      if (!mounted) return;
      setState(() {
        _records = rows
            .map(
              (row) => SleepRecord(
                id: int.parse(row['id'].toString()),
                recordDate: row['recordDate'].toString(),
                sleepHours:
                    double.parse(row['sleepHours'].toString()),
                wakeTime: row['wakeTime'].toString(),
                interruptions:
                    int.parse(row['interruptions'].toString()),
                sleepQuality: row['sleepQuality'].toString(),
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
      initialDate: _recordDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date != null) setState(() => _recordDate = date);
  }

  Future<void> _pickWakeTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _wakeTime,
    );
    if (time != null) setState(() => _wakeTime = time);
  }

  Future<void> _saveRecord() async {
    final hours = double.tryParse(_hoursController.text.trim());
    final interruptions =
        int.tryParse(_interruptionsController.text.trim());

    if (hours == null || hours <= 0 || hours > 24) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter sleeping hours between 0.1 and 24'),
        ),
      );
      return;
    }
    if (interruptions == null || interruptions < 0 || interruptions > 50) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid number of interruptions'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await _request(
        'PUT',
        '/children/${widget.childId}/sleep',
        body: {
          'recordDate':
              '${_recordDate.year}-${_recordDate.month.toString().padLeft(2, '0')}-${_recordDate.day.toString().padLeft(2, '0')}',
          'sleepHours': hours,
          'wakeTime':
              '${_wakeTime.hour.toString().padLeft(2, '0')}:${_wakeTime.minute.toString().padLeft(2, '0')}',
          'interruptions': interruptions,
          'sleepQuality': _sleepQuality,
          'notes': _notesController.text.trim(),
        },
      );
      if (!mounted) return;
      setState(() {
        _hoursController.text = '8';
        _interruptionsController.text = '0';
        _notesController.clear();
        _sleepQuality = 'Good';
      });
      await _loadRecords();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sleep record saved')),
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

  String get _recordDateText =>
      '${_recordDate.year}-${_recordDate.month.toString().padLeft(2, '0')}-${_recordDate.day.toString().padLeft(2, '0')}';

  String get _wakeTimeText =>
      '${_wakeTime.hour.toString().padLeft(2, '0')}:${_wakeTime.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sleep Monitoring')),
      body: RefreshIndicator(
        onRefresh: _loadRecords,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sleep record for ${widget.childName}',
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
                        label: Text(_recordDateText),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _hoursController,
                        keyboardType:
                            const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,1}'),
                          ),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Sleeping hours',
                          prefixIcon: Icon(Icons.bedtime_outlined),
                          suffixText: 'hours',
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: _pickWakeTime,
                        icon: const Icon(Icons.alarm_outlined),
                        label: Text('Wake-up time: $_wakeTimeText'),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _interruptionsController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Interruptions',
                          prefixIcon:
                              Icon(Icons.notifications_active_outlined),
                          hintText: 'Number of times the child woke',
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        value: _sleepQuality,
                        decoration: const InputDecoration(
                          labelText: 'Sleep quality',
                          prefixIcon: Icon(Icons.nights_stay_outlined),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Poor',
                            child: Text('Poor'),
                          ),
                          DropdownMenuItem(
                            value: 'Fair',
                            child: Text('Fair'),
                          ),
                          DropdownMenuItem(
                            value: 'Good',
                            child: Text('Good'),
                          ),
                          DropdownMenuItem(
                            value: 'Excellent',
                            child: Text('Excellent'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _sleepQuality = value);
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _notesController,
                        maxLines: 3,
                        maxLength: 500,
                        decoration: const InputDecoration(
                          labelText: 'Notes',
                          alignLabelWithHint: true,
                          hintText: 'Describe wake-ups or sleep routine',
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
                          label: const Text('Save sleep record'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Previous sleep records',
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
                      'No sleep records yet',
                      style: TextStyle(color: Color(0xFF73849A)),
                    ),
                  ),
                )
              else
                ..._records.map(
                  (record) => Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFE8ECFF),
                        child: Icon(
                          Icons.nights_stay_outlined,
                          color: Color(0xFF5B67A9),
                        ),
                      ),
                      title: Text(
                        '${record.recordDate}  |  ${record.sleepHours.toStringAsFixed(1)} hours',
                        style: const TextStyle(
                          color: navy,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        'Wake-up: ${record.wakeTime}  |  Interruptions: ${record.interruptions}\n'
                        'Quality: ${record.sleepQuality}'
                        '${record.notes == null || record.notes!.isEmpty ? '' : '\n${record.notes}'}',
                      ),
                      isThreeLine: true,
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
