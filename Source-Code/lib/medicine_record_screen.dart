import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class MedicationRecord {
  const MedicationRecord({
    required this.id,
    required this.medicineName,
    required this.prescribedDosage,
    required this.givenAt,
    required this.prescriber,
    required this.notes,
  });

  final int id;
  final String medicineName;
  final String prescribedDosage;
  final String givenAt;
  final String? prescriber;
  final String? notes;
}

class MedicineRecordScreen extends StatefulWidget {
  const MedicineRecordScreen({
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
  State<MedicineRecordScreen> createState() => _MedicineRecordScreenState();
}

class _MedicineRecordScreenState extends State<MedicineRecordScreen> {
  static const navy = Color(0xFF183B66);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final TextEditingController _medicineController = TextEditingController();
  final TextEditingController _dosageController = TextEditingController();
  final TextEditingController _prescriberController =
      TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  DateTime _givenAt = DateTime.now();
  bool _isLoading = true;
  bool _isSaving = false;
  List<MedicationRecord> _records = [];

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  @override
  void dispose() {
    _medicineController.dispose();
    _dosageController.dispose();
    _prescriberController.dispose();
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
      Uri.parse('${MedicineRecordScreen.apiBaseUrl}$path'),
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
        '/children/${widget.childId}/medications',
      );
      final rows = (result['records'] as List).cast<Map>();
      if (!mounted) return;
      setState(() {
        _records = rows
            .map(
              (row) => MedicationRecord(
                id: int.parse(row['id'].toString()),
                medicineName: row['medicineName'].toString(),
                prescribedDosage: row['prescribedDosage'].toString(),
                givenAt: row['givenAt'].toString(),
                prescriber: row['prescriber']?.toString(),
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

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _givenAt,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date == null) return;
    if (!mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_givenAt),
    );
    if (time == null) return;
    setState(() {
      _givenAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _saveRecord() async {
    final medicineName = _medicineController.text.trim();
    final dosage = _dosageController.text.trim();

    if (medicineName.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the medicine name')),
      );
      return;
    }
    if (dosage.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the prescribed dosage')),
      );
      return;
    }
    if (_givenAt.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Medicine time cannot be in the future'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await _request(
        'POST',
        '/children/${widget.childId}/medications',
        body: {
          'medicineName': medicineName,
          'prescribedDosage': dosage,
          'givenAt': _givenAt.toIso8601String(),
          'prescriber': _prescriberController.text.trim(),
          'notes': _notesController.text.trim(),
        },
      );
      if (!mounted) return;
      setState(() {
        _medicineController.clear();
        _dosageController.clear();
        _prescriberController.clear();
        _notesController.clear();
        _givenAt = DateTime.now();
      });
      await _loadRecords();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Medication history saved')),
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

  String get _givenAtText {
    final date =
        '${_givenAt.year}-${_givenAt.month.toString().padLeft(2, '0')}-${_givenAt.day.toString().padLeft(2, '0')}';
    final time =
        '${_givenAt.hour.toString().padLeft(2, '0')}:${_givenAt.minute.toString().padLeft(2, '0')}';
    return '$date  |  $time';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Medication History')),
      body: RefreshIndicator(
        onRefresh: _loadRecords,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Record medicine for ${widget.childName}',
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
                      TextField(
                        controller: _medicineController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Medicine name',
                          prefixIcon: Icon(Icons.medication_outlined),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _dosageController,
                        maxLength: 100,
                        decoration: const InputDecoration(
                          labelText: 'Prescribed dosage',
                          prefixIcon: Icon(Icons.science_outlined),
                          hintText: 'For example: 5 ml or 1 tablet',
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: _pickDateTime,
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text('Given at: $_givenAtText'),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _prescriberController,
                        textCapitalization: TextCapitalization.words,
                        maxLength: 150,
                        decoration: const InputDecoration(
                          labelText: 'Prescriber (optional)',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _notesController,
                        maxLines: 3,
                        maxLength: 500,
                        decoration: const InputDecoration(
                          labelText: 'Notes (optional)',
                          alignLabelWithHint: true,
                          hintText: 'Record instructions already prescribed',
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Record only medicines prescribed or directed by a qualified healthcare professional.',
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
                          label: const Text('Save medication record'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Medication history',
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
                      'No medication records yet',
                      style: TextStyle(color: Color(0xFF73849A)),
                    ),
                  ),
                )
              else
                ..._records.map(
                  (record) => Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFE8F0FF),
                        child: Icon(
                          Icons.medication_outlined,
                          color: Color(0xFF4A86F7),
                        ),
                      ),
                      title: Text(
                        record.medicineName,
                        style: const TextStyle(
                          color: navy,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: Text(
                        'Dosage: ${record.prescribedDosage}\n'
                        'Given: ${record.givenAt}'
                        '${record.prescriber == null || record.prescriber!.isEmpty ? '' : '\nPrescriber: ${record.prescriber}'}'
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
