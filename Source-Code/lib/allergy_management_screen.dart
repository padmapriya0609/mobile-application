import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class AllergyRecord {
  const AllergyRecord({
    required this.id,
    required this.category,
    required this.allergen,
    required this.reaction,
    required this.severity,
    required this.diagnosedBy,
    required this.notes,
    required this.isActive,
  });

  final int id;
  final String category;
  final String allergen;
  final String? reaction;
  final String severity;
  final String? diagnosedBy;
  final String? notes;
  final bool isActive;
}

class AllergyManagementScreen extends StatefulWidget {
  const AllergyManagementScreen({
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
  State<AllergyManagementScreen> createState() =>
      _AllergyManagementScreenState();
}

class _AllergyManagementScreenState extends State<AllergyManagementScreen> {
  static const navy = Color(0xFF183B66);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  bool _isLoading = true;
  List<AllergyRecord> _records = [];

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
      Uri.parse('${AllergyManagementScreen.apiBaseUrl}$path'),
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
        '/children/${widget.childId}/allergies',
      );
      final rows = (result['records'] as List).cast<Map>();
      if (!mounted) return;
      setState(() {
        _records = rows
            .map(
              (row) => AllergyRecord(
                id: int.parse(row['id'].toString()),
                category: row['category'].toString(),
                allergen: row['allergen'].toString(),
                reaction: row['reaction']?.toString(),
                severity: row['severity'].toString(),
                diagnosedBy: row['diagnosedBy']?.toString(),
                notes: row['notes']?.toString(),
                isActive: row['isActive'] == true ||
                    row['isActive'].toString() == '1',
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

  Future<void> _showAllergyDialog({AllergyRecord? record}) async {
    final allergenController =
        TextEditingController(text: record?.allergen);
    final reactionController =
        TextEditingController(text: record?.reaction);
    final diagnosedController =
        TextEditingController(text: record?.diagnosedBy);
    final notesController = TextEditingController(text: record?.notes);
    String category = record?.category ?? 'Food';
    String severity = record?.severity ?? 'Mild';
    bool isActive = record?.isActive ?? true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                record == null ? 'Add allergy' : 'Edit allergy',
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: category,
                      decoration:
                          const InputDecoration(labelText: 'Allergy type'),
                      items: const [
                        DropdownMenuItem(
                          value: 'Food',
                          child: Text('Food allergy'),
                        ),
                        DropdownMenuItem(
                          value: 'Medicine',
                          child: Text('Medicine allergy'),
                        ),
                        DropdownMenuItem(
                          value: 'Other',
                          child: Text('Other allergy'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => category = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: allergenController,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 150,
                      decoration: const InputDecoration(
                        labelText: 'Allergen',
                        hintText: 'For example: peanuts or penicillin',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: reactionController,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        labelText: 'Reaction details',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: severity,
                      decoration:
                          const InputDecoration(labelText: 'Severity'),
                      items: const [
                        DropdownMenuItem(
                          value: 'Mild',
                          child: Text('Mild'),
                        ),
                        DropdownMenuItem(
                          value: 'Moderate',
                          child: Text('Moderate'),
                        ),
                        DropdownMenuItem(
                          value: 'Severe',
                          child: Text('Severe'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => severity = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: diagnosedController,
                      maxLength: 150,
                      decoration: const InputDecoration(
                        labelText: 'Diagnosed by (optional)',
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
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Currently active'),
                      value: isActive,
                      onChanged: (value) {
                        setDialogState(() => isActive = value);
                      },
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
                  onPressed: () =>
                      Navigator.pop(dialogContext, true),
                  child: Text(record == null ? 'Add' : 'Update'),
                ),
              ],
            );
          },
        );
      },
    );

    final allergen = allergenController.text.trim();
    final reaction = reactionController.text.trim();
    final diagnosedBy = diagnosedController.text.trim();
    final notes = notesController.text.trim();
    allergenController.dispose();
    reactionController.dispose();
    diagnosedController.dispose();
    notesController.dispose();

    if (saved != true) return;
    if (allergen.length < 2) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the allergen name')),
      );
      return;
    }

    final body = {
      'category': category,
      'allergen': allergen,
      'reaction': reaction,
      'severity': severity,
      'diagnosedBy': diagnosedBy,
      'notes': notes,
      'isActive': isActive,
    };
    try {
      if (record == null) {
        await _request(
          'POST',
          '/children/${widget.childId}/allergies',
          body: body,
        );
      } else {
        await _request(
          'PUT',
          '/children/${widget.childId}/allergies/${record.id}',
          body: body,
        );
      }
      await _loadRecords();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            record == null
                ? 'Allergy added'
                : 'Allergy details updated',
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
      appBar: AppBar(title: const Text('Allergy Information')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAllergyDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Add allergy'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadRecords,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _records.isEmpty
                ? ListView(
                    physics:
                        const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 80),
                      const Icon(
                        Icons.health_and_safety_outlined,
                        size: 64,
                        color: Color(0xFF4A86F7),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No allergies recorded for ${widget.childName}',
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
                    physics:
                        const AlwaysScrollableScrollPhysics(),
                    padding:
                        const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    itemCount: _records.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final record = _records[index];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: record.isActive
                                ? const Color(0xFFFFE7E9)
                                : const Color(0xFFE8EDF3),
                            child: Icon(
                              record.category == 'Food'
                                  ? Icons.restaurant_outlined
                                  : record.category == 'Medicine'
                                      ? Icons.medication_outlined
                                      : Icons.warning_amber_rounded,
                              color: record.isActive
                                  ? const Color(0xFFD85A67)
                                  : const Color(0xFF73849A),
                            ),
                          ),
                          title: Text(
                            record.allergen,
                            style: const TextStyle(
                              color: navy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            '${record.category}  |  ${record.severity}'
                            '  |  ${record.isActive ? 'Active' : 'Inactive'}'
                            '${record.reaction == null || record.reaction!.isEmpty ? '' : '\nReaction: ${record.reaction}'}'
                            '${record.diagnosedBy == null || record.diagnosedBy!.isEmpty ? '' : '\nDiagnosed by: ${record.diagnosedBy}'}'
                            '${record.notes == null || record.notes!.isEmpty ? '' : '\n${record.notes}'}',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            tooltip: 'Edit allergy',
                            onPressed: () =>
                                _showAllergyDialog(record: record),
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
