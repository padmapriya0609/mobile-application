import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class TemperatureRecord {
  const TemperatureRecord({
    required this.id,
    required this.celsius,
    required this.recordedAt,
  });

  final int id;
  final double celsius;
  final String recordedAt;
}

class TemperatureTrackerScreen extends StatefulWidget {
  const TemperatureTrackerScreen({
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
  State<TemperatureTrackerScreen> createState() =>
      _TemperatureTrackerScreenState();
}

class _TemperatureTrackerScreenState extends State<TemperatureTrackerScreen> {
  static const blue = Color(0xFF4A86F7);
  static const navy = Color(0xFF183B66);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final TextEditingController _temperatureController =
      TextEditingController();
  String _unit = 'C';
  DateTime _recordedAt = DateTime.now();
  bool _isSaving = false;
  bool _isLoading = true;
  List<TemperatureRecord> _records = [];

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  @override
  void dispose() {
    _temperatureController.dispose();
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
      Uri.parse('${TemperatureTrackerScreen.apiBaseUrl}$path'),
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
        '/children/${widget.childId}/temperatures',
      );
      final rows = (result['temperatures'] as List).cast<Map>();
      if (!mounted) return;
      setState(() {
        _records = rows
            .map(
              (row) => TemperatureRecord(
                id: int.parse(row['id'].toString()),
                celsius:
                    double.parse(row['temperatureCelsius'].toString()),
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

  double? get _celsiusValue {
    final value = double.tryParse(_temperatureController.text.trim());
    if (value == null) return null;
    return _unit == 'C' ? value : (value - 32) * 5 / 9;
  }

  double _fahrenheitFromCelsius(double celsius) =>
      celsius * 9 / 5 + 32;

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _recordedAt,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date == null) return;
    if (!mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_recordedAt),
    );
    if (time == null) return;

    setState(() {
      _recordedAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _saveTemperature() async {
    final celsius = _celsiusValue;
    if (celsius == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid temperature')),
      );
      return;
    }
    if (celsius < 30 || celsius > 45) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a temperature between 30 and 45 C'),
        ),
      );
      return;
    }
    if (_recordedAt.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Date and time cannot be in the future'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await _request(
        'POST',
        '/children/${widget.childId}/temperatures',
        body: {
          'temperatureCelsius': celsius,
          'recordedAt': _recordedAt.toIso8601String(),
        },
      );
      if (!mounted) return;
      setState(() {
        _temperatureController.clear();
        _recordedAt = DateTime.now();
      });
      await _loadRecords();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Temperature recorded')),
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
    final celsius = _celsiusValue;
    final dateText =
        '${_recordedAt.year}-${_recordedAt.month.toString().padLeft(2, '0')}-${_recordedAt.day.toString().padLeft(2, '0')}';
    final timeText =
        '${_recordedAt.hour.toString().padLeft(2, '0')}:${_recordedAt.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(title: const Text('Temperature Tracker')),
      body: RefreshIndicator(
        onRefresh: _loadRecords,
        child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Record temperature for ${widget.childName}',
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
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'C', label: Text('Celsius')),
                        ButtonSegment(
                          value: 'F',
                          label: Text('Fahrenheit'),
                        ),
                      ],
                      selected: {_unit},
                      onSelectionChanged: (values) {
                        setState(() => _unit = values.first);
                      },
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _temperatureController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*\.?\d{0,1}'),
                        ),
                      ],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Temperature in $_unit',
                        prefixIcon:
                            const Icon(Icons.thermostat_rounded),
                        suffixText: _unit == 'C' ? '°C' : '°F',
                      ),
                    ),
                    if (celsius != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          _unit == 'C'
                              ? 'Fahrenheit: ${_fahrenheitFromCelsius(celsius).toStringAsFixed(1)} °F'
                              : 'Celsius: ${celsius.toStringAsFixed(1)} °C',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: navy,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _pickDateTime,
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: Text('$dateText  |  $timeText'),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: _isSaving ? null : _saveTemperature,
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
                        label: const Text('Save temperature'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Previous temperature records',
                    style: TextStyle(
                      color: navy,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_records.isNotEmpty)
                  Text(
                    '${_records.length} saved',
                    style: const TextStyle(
                      color: Color(0xFF73849A),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (_isLoading)
              const Center(child: CircularProgressIndicator())
            else if (_records.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'No temperature records yet',
                    style: TextStyle(color: Color(0xFF73849A)),
                  ),
                ),
              )
            else
              ..._records.map(
                (record) => Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFFFEDD8),
                      child: Icon(
                        Icons.thermostat_rounded,
                        color: Color(0xFFFFA86B),
                      ),
                    ),
                    title: Text(
                      '${record.celsius.toStringAsFixed(1)} °C',
                      style: const TextStyle(
                        color: navy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      '${_fahrenheitFromCelsius(record.celsius).toStringAsFixed(1)} °F\n${record.recordedAt}',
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
