import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'symptom_tracker_screen.dart';
import 'temperature_tracker_screen.dart';
import 'daily_nutrition_screen.dart';
import 'sleep_monitoring_screen.dart';
import 'medicine_record_screen.dart';
import 'allergy_management_screen.dart';
import 'medical_history_screen.dart';
import 'health_journal_screen.dart';
import 'medical_document_screen.dart';
import 'doctor_appointment_screen.dart';
import 'child_health_report_screen.dart';

class ChildRecord {
  const ChildRecord({
    required this.id,
    required this.name,
    required this.age,
    required this.gender,
    required this.dateOfBirth,
  });

  final int id;
  final String name;
  final int age;
  final String gender;
  final String dateOfBirth;

  factory ChildRecord.fromJson(Map<String, dynamic> json) {
    return ChildRecord(
      id: int.parse(json['id'].toString()),
      name: json['name'].toString(),
      age: int.parse(json['age'].toString()),
      gender: json['gender'].toString(),
      dateOfBirth: json['dateOfBirth'].toString(),
    );
  }
}

class ChildProfilesScreen extends StatefulWidget {
  const ChildProfilesScreen({required this.parentName, super.key});

  final String parentName;

  static const apiBaseUrl = String.fromEnvironment(
    'AUTH_API_URL',
    defaultValue: 'http://10.0.2.2:3000',
  );

  @override
  State<ChildProfilesScreen> createState() => _ChildProfilesScreenState();
}

class _ChildProfilesScreenState extends State<ChildProfilesScreen> {
  static const blue = Color(0xFF4A86F7);
  static const navy = Color(0xFF183B66);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  List<ChildRecord> _children = [];
  int? _selectedChildId;
  Map<String, dynamic>? _dashboard;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadChildren();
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
    final response = await http.Request(method, Uri.parse('${ChildProfilesScreen.apiBaseUrl}$path'))
      ..headers['Content-Type'] = 'application/json'
      ..headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      response.body = jsonEncode(body);
    }
    final streamed = await response.send();
    final result = await http.Response.fromStream(streamed);
    final decoded = result.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(result.body) as Map<String, dynamic>;
    if (result.statusCode < 200 || result.statusCode >= 300) {
      throw Exception(decoded['message']?.toString() ?? 'Request failed');
    }
    return decoded;
  }

  Future<void> _loadChildren() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final result = await _request('GET', '/children');
      final rows = (result['children'] as List)
          .cast<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _children = rows
            .map(ChildRecord.fromJson)
            .toList();
        if (_selectedChildId == null ||
            !_children.any((child) => child.id == _selectedChildId)) {
          _selectedChildId =
              _children.isEmpty ? null : _children.first.id;
        }
      });
      if (_selectedChildId != null) {
        await _loadDashboard(_selectedChildId!);
      } else {
        if (mounted) setState(() => _dashboard = null);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadDashboard(int childId) async {
    try {
      final result =
          await _request('GET', '/children/$childId/dashboard');
      if (!mounted) return;
      setState(() => _dashboard = result);
    } catch (_) {
      if (!mounted) return;
      setState(() => _dashboard = null);
    }
  }

  int _calculateAge(DateTime date) {
    final now = DateTime.now();
    var age = now.year - date.year;
    if (now.month < date.month ||
        (now.month == date.month && now.day < date.day)) {
      age--;
    }
    return age;
  }

  Future<void> _showChildDialog({ChildRecord? child}) async {
    final nameController = TextEditingController(text: child?.name);
    final formKey = GlobalKey<FormState>();
    String gender = child?.gender ?? 'Female';
    DateTime? dateOfBirth = child == null
        ? null
        : DateTime.tryParse('${child.dateOfBirth}T00:00:00');

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(child == null ? 'Add child' : 'Edit child'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: nameController,
                        textCapitalization: TextCapitalization.words,
                        validator: (value) {
                          final name = value?.trim() ?? '';
                          if (name.length < 2) return 'Enter at least 2 characters';
                          return null;
                        },
                        decoration: const InputDecoration(
                          labelText: 'Child name',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        value: gender,
                        decoration: const InputDecoration(
                          labelText: 'Gender',
                          prefixIcon: Icon(Icons.wc_rounded),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'Female', child: Text('Female')),
                          DropdownMenuItem(value: 'Male', child: Text('Male')),
                          DropdownMenuItem(value: 'Other', child: Text('Other')),
                        ],
                        onChanged: (value) {
                          if (value != null) setDialogState(() => gender = value);
                        },
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: dialogContext,
                            initialDate: dateOfBirth ??
                                DateTime.now().subtract(
                                  const Duration(days: 365 * 5),
                                ),
                            firstDate: DateTime(1900),
                            lastDate: DateTime.now(),
                          );
                          if (picked != null) {
                            setDialogState(() => dateOfBirth = picked);
                          }
                        },
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text(
                          dateOfBirth == null
                              ? 'Select date of birth'
                              : 'DOB: ${dateOfBirth!.year}-${dateOfBirth!.month.toString().padLeft(2, '0')}-${dateOfBirth!.day.toString().padLeft(2, '0')}',
                        ),
                      ),
                      if (dateOfBirth != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'Age: ${_calculateAge(dateOfBirth!)}',
                            style: const TextStyle(
                              color: Color(0xFF73849A),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!(formKey.currentState?.validate() ?? false)) return;
                    if (dateOfBirth == null) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(content: Text('Please select a date of birth')),
                      );
                      return;
                    }
                    Navigator.pop(dialogContext, true);
                  },
                  child: Text(child == null ? 'Add' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved != true) {
      nameController.dispose();
      return;
    }

    final formattedDob =
        '${dateOfBirth!.year}-${dateOfBirth!.month.toString().padLeft(2, '0')}-${dateOfBirth!.day.toString().padLeft(2, '0')}';
    final body = {
      'name': nameController.text.trim(),
      'age': _calculateAge(dateOfBirth!),
      'gender': gender,
      'dateOfBirth': formattedDob,
    };
    nameController.dispose();

    try {
      if (child == null) {
        await _request('POST', '/children', body: body);
      } else {
        await _request('PUT', '/children/${child.id}', body: body);
      }
      await _loadChildren();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(child == null
              ? 'Child profile added'
              : 'Child profile updated'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _deleteChild(ChildRecord child) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete child profile?'),
        content: Text('Remove ${child.name} from your child profiles?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _request('DELETE', '/children/${child.id}');
      await _loadChildren();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Child profile deleted')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _logout() async {
    final token = await _token();
    if (token != null) {
      try {
        await http.post(
          Uri.parse('${ChildProfilesScreen.apiBaseUrl}/auth/logout'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
        );
      } catch (_) {}
    }
    await _storage.delete(key: 'auth_token');
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _openModule(String title, IconData icon) {
    if (title == 'Health Report') {
      final selected = _children.firstWhere(
        (child) => child.id == _selectedChildId,
        orElse: () => _children.first,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChildHealthReportScreen(
            childId: selected.id,
            childName: selected.name,
          ),
        ),
      );
      return;
    }
    if (title == 'Appointments') {
      final selected = _children.firstWhere(
        (child) => child.id == _selectedChildId,
        orElse: () => _children.first,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DoctorAppointmentScreen(
            childId: selected.id,
            childName: selected.name,
          ),
        ),
      );
      return;
    }
    if (title == 'Symptom tracker') {
      final selected = _children.firstWhere(
        (child) => child.id == _selectedChildId,
        orElse: () => _children.first,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SymptomTrackerScreen(
            childId: selected.id,
            childName: selected.name,
          ),
        ),
      );
      return;
    }
    if (title == 'Temperature') {
      final selected = _children.firstWhere(
        (child) => child.id == _selectedChildId,
        orElse: () => _children.first,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TemperatureTrackerScreen(
            childId: selected.id,
            childName: selected.name,
          ),
        ),
      );
      return;
    }
    if (title == 'Food & Water') {
      final selected = _children.firstWhere(
        (child) => child.id == _selectedChildId,
        orElse: () => _children.first,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DailyNutritionScreen(
            childId: selected.id,
            childName: selected.name,
          ),
        ),
      );
      return;
    }
    if (title == 'Sleep') {
      final selected = _children.firstWhere(
        (child) => child.id == _selectedChildId,
        orElse: () => _children.first,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SleepMonitoringScreen(
            childId: selected.id,
            childName: selected.name,
          ),
        ),
      );
      return;
    }
    if (title == 'Medication') {
      final selected = _children.firstWhere(
        (child) => child.id == _selectedChildId,
        orElse: () => _children.first,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MedicineRecordScreen(
            childId: selected.id,
            childName: selected.name,
          ),
        ),
      );
      return;
    }
    if (title == 'Allergies') {
      final selected = _children.firstWhere(
        (child) => child.id == _selectedChildId,
        orElse: () => _children.first,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AllergyManagementScreen(
            childId: selected.id,
            childName: selected.name,
          ),
        ),
      );
      return;
    }
    if (title == 'Medical records') {
      final selected = _children.firstWhere(
        (child) => child.id == _selectedChildId,
        orElse: () => _children.first,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MedicalHistoryScreen(
            childId: selected.id,
            childName: selected.name,
          ),
        ),
      );
      return;
    }
    if (title == 'Health Journal') {
      final selected = _children.firstWhere(
        (child) => child.id == _selectedChildId,
        orElse: () => _children.first,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => HealthJournalScreen(
            childId: selected.id,
            childName: selected.name,
          ),
        ),
      );
      return;
    }
    if (title == 'Documents') {
      final selected = _children.firstWhere(
        (child) => child.id == _selectedChildId,
        orElse: () => _children.first,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MedicalDocumentScreen(
            childId: selected.id,
            childName: selected.name,
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ModulePlaceholderScreen(
          title: title,
          icon: icon,
          childName: _children
              .firstWhere(
                (child) => child.id == _selectedChildId,
                orElse: () => _children.first,
              )
              .name,
        ),
      ),
    );
  }

  Widget _healthCard({
    required String title,
    required IconData icon,
    required Color color,
    required Widget child,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }

  Widget _dashboardBody() {
    if (_children.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 80),
          const Icon(Icons.family_restroom_rounded, size: 72, color: blue),
          const SizedBox(height: 16),
          Text(
            'Welcome, ${widget.parentName}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: navy,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Add a child profile to start tracking health.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF73849A)),
          ),
        ],
      );
    }

    final selected =
        _children.firstWhere((child) => child.id == _selectedChildId);
    final symptoms =
        (_dashboard?['recentSymptoms'] as List?)?.cast<Map>() ?? [];
    final temperature =
        _dashboard?['latestTemperature'] as Map<String, dynamic>?;
    final appointment =
        _dashboard?['upcomingAppointment'] as Map<String, dynamic>?;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                value: _selectedChildId,
                decoration: const InputDecoration(
                  labelText: 'Selected child',
                  prefixIcon: Icon(Icons.child_care_rounded),
                ),
                items: _children
                    .map(
                      (child) => DropdownMenuItem(
                        value: child.id,
                        child: Text(child.name),
                      ),
                    )
                    .toList(),
                onChanged: (childId) {
                  if (childId == null) return;
                  setState(() {
                    _selectedChildId = childId;
                    _dashboard = null;
                  });
                  _loadDashboard(childId);
                },
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Child profile actions',
              onSelected: (value) {
                if (value == 'edit') {
                  _showChildDialog(child: selected);
                } else if (value == 'delete') {
                  _deleteChild(selected);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit child')),
                PopupMenuItem(value: 'delete', child: Text('Delete child')),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          color: const Color(0xFF183B66),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white,
                  child: Text(
                    selected.name.substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                      color: blue,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        selected.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${selected.gender}  |  ${selected.age} years',
                        style: const TextStyle(color: Color(0xFFDDE7F2)),
                      ),
                      Text(
                        'DOB ${selected.dateOfBirth}',
                        style: const TextStyle(
                          color: Color(0xFFDDE7F2),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _healthCard(
          title: 'Recent symptoms',
          icon: Icons.sick_outlined,
          color: const Color(0xFFE87979),
          child: symptoms.isEmpty
              ? const Text(
                  'No symptoms recorded',
                  style: TextStyle(color: Color(0xFF73849A)),
                )
              : Column(
                  children: symptoms.take(3).map<Widget>((row) {
                    final data = Map<String, dynamic>.from(row);
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(data['symptom']?.toString() ?? ''),
                      subtitle: Text(
                        '${data['severity'] ?? 'Unknown'}  |  ${data['recordedAt'] ?? ''}',
                      ),
                    );
                  }).toList(),
                ),
        ),
        _healthCard(
          title: 'Latest temperature',
          icon: Icons.thermostat_rounded,
          color: const Color(0xFFFFA86B),
          child: temperature == null
              ? const Text(
                  'No temperature recorded',
                  style: TextStyle(color: Color(0xFF73849A)),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${temperature['temperatureCelsius']}°C',
                      style: const TextStyle(
                        color: navy,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text(
                        temperature['recordedAt']?.toString() ?? '',
                        style: const TextStyle(color: Color(0xFF73849A)),
                      ),
                    ),
                  ],
                ),
        ),
        _healthCard(
          title: 'Upcoming appointment',
          icon: Icons.event_available_outlined,
          color: const Color(0xFF51A7A1),
          child: appointment == null
              ? const Text(
                  'No upcoming appointment',
                  style: TextStyle(color: Color(0xFF73849A)),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appointment['title']?.toString() ?? 'Appointment',
                      style: const TextStyle(
                        color: navy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${appointment['appointmentAt'] ?? ''}'
                      '${appointment['provider'] == null ? '' : '  |  ${appointment['provider']}'}',
                      style: const TextStyle(color: Color(0xFF73849A)),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Health modules',
          style: TextStyle(
            color: navy,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = (constraints.maxWidth - 12) / 2;
            final modules = [
              ('Symptom tracker', Icons.sick_outlined, const Color(0xFFE87979)),
              ('Temperature', Icons.thermostat_rounded, const Color(0xFFFFA86B)),
              ('Appointments', Icons.event_outlined, const Color(0xFF51A7A1)),
              ('Vaccinations', Icons.vaccines_outlined, const Color(0xFF4A86F7)),
              ('Growth', Icons.show_chart_rounded, const Color(0xFF8B72CF)),
              ('Medical records', Icons.description_outlined, const Color(0xFF6A879F)),
              ('Food & Water', Icons.restaurant_outlined, const Color(0xFF5AAE7D)),
              ('Sleep', Icons.nights_stay_outlined, const Color(0xFF5B67A9)),
              ('Medication', Icons.medication_outlined, const Color(0xFF4A86F7)),
              ('Allergies', Icons.health_and_safety_outlined, const Color(0xFFD85A67)),
              ('Health Journal', Icons.menu_book_outlined, const Color(0xFFE79A3B)),
              ('Documents', Icons.picture_as_pdf_outlined, const Color(0xFFD85A67)),
              ('Health Report', Icons.assessment_outlined, const Color(0xFF183B66)),
            ];
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: modules.map((module) {
                return SizedBox(
                  width: cardWidth,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _openModule(module.$1, module.$2),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: module.$3.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(module.$2, color: module.$3),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              module.$1,
                              style: const TextStyle(
                                color: navy,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Health Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Add child',
            onPressed: () => _showChildDialog(),
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: _logout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadChildren,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      const Icon(Icons.cloud_off, size: 48, color: navy),
                      const SizedBox(height: 12),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _loadChildren,
                        child: const Text('Try again'),
                      ),
                    ],
                  )
                : _dashboardBody(),
      ),
    );
  }
}

class ModulePlaceholderScreen extends StatelessWidget {
  const ModulePlaceholderScreen({
    required this.title,
    required this.icon,
    required this.childName,
    super.key,
  });

  final String title;
  final IconData icon;
  final String childName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 64, color: const Color(0xFF4A86F7)),
              const SizedBox(height: 16),
              Text(
                '$title for $childName',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF183B66),
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'This module is ready to be connected to its records.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF73849A)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
