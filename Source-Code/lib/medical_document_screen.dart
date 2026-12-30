import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

class MedicalDocumentRecord {
  const MedicalDocumentRecord({
    required this.id,
    required this.documentName,
    required this.documentType,
    required this.originalFilename,
    required this.mimeType,
    required this.fileSize,
    required this.documentDate,
    required this.provider,
    required this.notes,
  });

  final int id;
  final String documentName;
  final String documentType;
  final String originalFilename;
  final String mimeType;
  final int fileSize;
  final String? documentDate;
  final String? provider;
  final String? notes;
}

class MedicalDocumentScreen extends StatefulWidget {
  const MedicalDocumentScreen({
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
  State<MedicalDocumentScreen> createState() =>
      _MedicalDocumentScreenState();
}

class _MedicalDocumentScreenState extends State<MedicalDocumentScreen> {
  static const navy = Color(0xFF183B66);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  bool _isLoading = true;
  bool _isUploading = false;
  List<MedicalDocumentRecord> _records = [];

  @override
  void initState() {
    super.initState();
    _loadDocuments();
  }

  Future<String?> _token() => _storage.read(key: 'auth_token');

  Future<Map<String, dynamic>> _jsonRequest(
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
      Uri.parse('${MedicalDocumentScreen.apiBaseUrl}$path'),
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

  Future<void> _loadDocuments() async {
    setState(() => _isLoading = true);
    try {
      final result = await _jsonRequest(
        'GET',
        '/children/${widget.childId}/documents',
      );
      final rows = (result['documents'] as List).cast<Map>();
      if (!mounted) return;
      setState(() {
        _records = rows
            .map(
              (row) => MedicalDocumentRecord(
                id: int.parse(row['id'].toString()),
                documentName: row['documentName'].toString(),
                documentType: row['documentType'].toString(),
                originalFilename:
                    row['originalFilename'].toString(),
                mimeType: row['mimeType'].toString(),
                fileSize: int.parse(row['fileSize'].toString()),
                documentDate: row['documentDate']?.toString(),
                provider: row['provider']?.toString(),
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

  Future<void> _uploadDocument() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    if (file.size > 10 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF must be smaller than 10 MB')),
      );
      return;
    }
    if (file.bytes == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not read the selected PDF')),
      );
      return;
    }

    final nameController =
        TextEditingController(text: file.name.replaceAll('.pdf', ''));
    final providerController = TextEditingController();
    final notesController = TextEditingController();
    String documentType = 'Prescription';
    DateTime? documentDate;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Upload medical document'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      file.name,
                      style: const TextStyle(
                        color: Color(0xFF73849A),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameController,
                      maxLength: 255,
                      decoration:
                          const InputDecoration(labelText: 'Document name'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: documentType,
                      decoration:
                          const InputDecoration(labelText: 'Document type'),
                      items: const [
                        DropdownMenuItem(
                          value: 'Prescription',
                          child: Text('Prescription'),
                        ),
                        DropdownMenuItem(
                          value: 'Laboratory report',
                          child: Text('Laboratory report'),
                        ),
                        DropdownMenuItem(
                          value: 'Other medical record',
                          child: Text('Other medical record'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => documentType = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final date = await showDatePicker(
                          context: dialogContext,
                          initialDate: documentDate ?? DateTime.now(),
                          firstDate: DateTime(1900),
                          lastDate: DateTime.now(),
                        );
                        if (date != null) {
                          setDialogState(() => documentDate = date);
                        }
                      },
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: Text(
                        documentDate == null
                            ? 'Document date (optional)'
                            : '${documentDate!.year}-${documentDate!.month.toString().padLeft(2, '0')}-${documentDate!.day.toString().padLeft(2, '0')}',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: providerController,
                      maxLength: 150,
                      decoration: const InputDecoration(
                        labelText: 'Provider or clinic (optional)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesController,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        labelText: 'Notes (optional)',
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
                  child: const Text('Upload'),
                ),
              ],
            );
          },
        );
      },
    );

    final documentName = nameController.text.trim();
    final provider = providerController.text.trim();
    final notes = notesController.text.trim();
    nameController.dispose();
    providerController.dispose();
    notesController.dispose();
    if (saved != true) return;
    if (documentName.length < 2) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a document name')),
      );
      return;
    }

    setState(() => _isUploading = true);
    try {
      final token = await _token();
      if (token == null || token.isEmpty) {
        throw Exception('Your session has expired');
      }
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(
          '${MedicalDocumentScreen.apiBaseUrl}/children/${widget.childId}/documents',
        ),
      )
        ..headers['Authorization'] = 'Bearer $token'
        ..fields['documentName'] = documentName
        ..fields['documentType'] = documentType
        ..fields['provider'] = provider
        ..fields['notes'] = notes;
      if (documentDate != null) {
        request.fields['documentDate'] =
            '${documentDate!.year}-${documentDate!.month.toString().padLeft(2, '0')}-${documentDate!.day.toString().padLeft(2, '0')}';
      }
      request.files.add(
        http.MultipartFile.fromBytes(
          'document',
          file.bytes!,
          filename: file.name,
        ),
      );

      final streamed = await request.send();
      final response =
          await http.Response.fromStream(streamed);
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          decoded['message']?.toString() ?? 'Upload failed',
        );
      }

      await _loadDocuments();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Document uploaded securely')),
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
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _viewDocument(MedicalDocumentRecord record) async {
    try {
      final token = await _token();
      if (token == null || token.isEmpty) {
        throw Exception('Your session has expired');
      }
      final response = await http.get(
        Uri.parse(
          '${MedicalDocumentScreen.apiBaseUrl}/children/${widget.childId}/documents/${record.id}',
        ),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Could not open the document');
      }

      final directory = await getTemporaryDirectory();
      final safeName =
          record.originalFilename.replaceAll(RegExp(r'[^\w\-.]'), '_');
      final file = File('${directory.path}/$safeName');
      await file.writeAsBytes(response.bodyBytes);
      await OpenFilex.open(file.path);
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

  Future<void> _deleteDocument(MedicalDocumentRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete document?'),
        content: Text('Remove ${record.documentName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _jsonRequest(
        'DELETE',
        '/children/${widget.childId}/documents/${record.id}',
      );
      await _loadDocuments();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Document deleted')),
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

  String _fileSizeLabel(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Medical Documents')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isUploading ? null : _uploadDocument,
        icon: _isUploading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.upload_file_outlined),
        label: const Text('Upload PDF'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadDocuments,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _records.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 80),
                      const Icon(
                        Icons.picture_as_pdf_outlined,
                        size: 64,
                        color: Color(0xFF4A86F7),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No documents uploaded for ${widget.childName}',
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
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFFFE7E9),
                            child: Icon(
                              Icons.picture_as_pdf_outlined,
                              color: Color(0xFFD85A67),
                            ),
                          ),
                          title: Text(
                            record.documentName,
                            style: const TextStyle(
                              color: navy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            '${record.documentType}  |  ${_fileSizeLabel(record.fileSize)}'
                            '${record.documentDate == null || record.documentDate!.isEmpty ? '' : '\nDate: ${record.documentDate}'}'
                            '${record.provider == null || record.provider!.isEmpty ? '' : '\nProvider: ${record.provider}'}'
                            '${record.notes == null || record.notes!.isEmpty ? '' : '\n${record.notes}'}',
                          ),
                          isThreeLine: true,
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) {
                              if (value == 'view') {
                                _viewDocument(record);
                              } else if (value == 'delete') {
                                _deleteDocument(record);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'view',
                                child: Text('View / Open'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
