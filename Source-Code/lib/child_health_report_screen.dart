import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class ChildHealthReportScreen extends StatefulWidget {
  const ChildHealthReportScreen({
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
  State<ChildHealthReportScreen> createState() =>
      _ChildHealthReportScreenState();
}

class _ChildHealthReportScreenState
    extends State<ChildHealthReportScreen> {
  static const navy = Color(0xFF183B66);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  bool _isLoading = true;
  Map<String, dynamic>? _report;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  Future<Map<String, dynamic>> _getReport() async {
    final token = await _storage.read(key: 'auth_token');
    if (token == null || token.isEmpty) {
      throw Exception('Your session has expired');
    }
    final response = await http.get(
      Uri.parse(
        '${ChildHealthReportScreen.apiBaseUrl}/children/${widget.childId}/health-report',
      ),
      headers: {'Authorization': 'Bearer $token'},
    );
    final decoded = response.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['message']?.toString() ?? 'Could not load report',
      );
    }
    return decoded;
  }

  Future<void> _loadReport() async {
    setState(() => _isLoading = true);
    try {
      final report = await _getReport();
      if (!mounted) return;
      setState(() => _report = report);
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

  String _textValue(dynamic value, {String fallback = 'Not recorded'}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  pw.Widget _pdfSection(
    String title,
    List<String> lines,
  ) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              fontSize: 15,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blueGrey800,
            ),
          ),
          pw.SizedBox(height: 6),
          ...lines.map(
            (line) => pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 3),
              child: pw.Text(
                line,
                style: const pw.TextStyle(fontSize: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<Uint8List> _buildPdf() async {
    final report = _report!;
    final child = report['child'] as Map<String, dynamic>;
    final symptoms =
        (report['symptoms'] as List).cast<Map<String, dynamic>>();
    final temperatures =
        (report['temperatures'] as List).cast<Map<String, dynamic>>();
    final medications =
        (report['medications'] as List).cast<Map<String, dynamic>>();
    final history =
        (report['medicalHistory'] as List).cast<Map<String, dynamic>>();
    final appointments =
        (report['appointments'] as List).cast<Map<String, dynamic>>();

    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (_) => [
          pw.Text(
            'Child Health Report',
            style: pw.TextStyle(
              fontSize: 22,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blueGrey900,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'Generated: ${_textValue(report['generatedAt'])}',
            style: const pw.TextStyle(
              fontSize: 9,
              color: PdfColors.grey700,
            ),
          ),
          pw.SizedBox(height: 16),
          _pdfSection(
            'Child details',
            [
              'Name: ${_textValue(child['name'])}',
              'Age: ${_textValue(child['age'])}',
              'Gender: ${_textValue(child['gender'])}',
              'Date of birth: ${_textValue(child['dateOfBirth'])}',
            ],
          ),
          _pdfSection(
            'Symptoms',
            symptoms.isEmpty
                ? ['No symptom records']
                : symptoms.map((row) {
                    final duration =
                        row['durationValue'] == null
                            ? ''
                            : ' Duration: ${row['durationValue']} ${row['durationUnit']}';
                    return '${row['recordedAt']} - ${row['symptom']} '
                        '(Severity: ${row['severity']}${duration})'
                        '${row['description'] == null ? '' : '\nDescription: ${row['description']}'}'
                        '${row['observationDetails'] == null ? '' : '\nObservations: ${row['observationDetails']}'}';
                  }).toList(),
          ),
          _pdfSection(
            'Temperature',
            temperatures.isEmpty
                ? ['No temperature records']
                : temperatures.map((row) {
                    final celsius =
                        double.tryParse(row['temperatureCelsius'].toString());
                    final fahrenheit =
                        celsius == null ? '' : ' / ${(celsius * 9 / 5 + 32).toStringAsFixed(1)} F';
                    return '${row['recordedAt']} - ${row['temperatureCelsius']} C$fahrenheit';
                  }).toList(),
          ),
          _pdfSection(
            'Medication history',
            medications.isEmpty
                ? ['No medication records']
                : medications.map((row) {
                    return '${row['givenAt']} - ${row['medicineName']} '
                        '(Dosage: ${row['prescribedDosage']})'
                        '${row['prescriber'] == null ? '' : '\nPrescriber: ${row['prescriber']}'}'
                        '${row['notes'] == null ? '' : '\nNotes: ${row['notes']}'}';
                  }).toList(),
          ),
          _pdfSection(
            'Previous medical history',
            history.isEmpty
                ? ['No previous medical history']
                : history.map((row) {
                    return '${row['type']} - ${row['title']} '
                        '(Status: ${row['status']})'
                        '${row['occurredOn'] == null ? '' : '\nOccurred: ${row['occurredOn']}'}'
                        '${row['resolvedOn'] == null ? '' : '\nResolved: ${row['resolvedOn']}'}'
                        '${row['provider'] == null ? '' : '\nProvider: ${row['provider']}'}'
                        '${row['hospital'] == null ? '' : '\nHospital: ${row['hospital']}'}';
                  }).toList(),
          ),
          _pdfSection(
            'Appointments',
            appointments.isEmpty
                ? ['No appointments']
                : appointments.map((row) {
                    return '${row['appointmentAt']} - Dr. ${row['doctorName']} '
                        'at ${row['hospital']} (Status: ${row['status']})';
                  }).toList(),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            'This report contains parent-recorded health information and is for sharing with a qualified healthcare professional.',
            style: const pw.TextStyle(
              fontSize: 9,
              color: PdfColors.grey700,
            ),
          ),
        ],
      ),
    );
    return document.save();
  }

  Future<void> _downloadReport() async {
    try {
      final bytes = await _buildPdf();
      final directory = await getApplicationDocumentsDirectory();
      final safeName =
          widget.childName.replaceAll(RegExp(r'[^\w\-]'), '_');
      final file = File(
        '${directory.path}/ChildHealthReport_${safeName}_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await file.writeAsBytes(bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Report saved to ${file.path}')),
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

  Future<void> _shareReport() async {
    try {
      final bytes = await _buildPdf();
      await Printing.sharePdf(
        bytes: bytes,
        filename:
            'ChildHealthReport_${widget.childName.replaceAll(RegExp(r'[^\w\-]'), '_')}.pdf',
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

  Future<void> _previewReport() async {
    await Printing.layoutPdf(
      onLayout: (_) => _buildPdf(),
      name: 'Child Health Report',
    );
  }

  Widget _countTile(String label, dynamic count, IconData icon) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Icon(icon, color: const Color(0xFF4A86F7)),
              const SizedBox(height: 6),
              Text(
                '${(count is List) ? count.length : 0}',
                style: const TextStyle(
                  color: navy,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF73849A),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Child Health Report')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _report == null
              ? const Center(
                  child: Text('Report data could not be loaded'),
                )
              : RefreshIndicator(
                  onRefresh: _loadReport,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Card(
                        color: const Color(0xFF183B66),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Complete Health Report',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                widget.childName,
                                style: const TextStyle(
                                  color: Color(0xFFDDE7F2),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _countTile(
                            'Symptoms',
                            _report!['symptoms'],
                            Icons.sick_outlined,
                          ),
                          _countTile(
                            'Temperatures',
                            _report!['temperatures'],
                            Icons.thermostat_rounded,
                          ),
                          _countTile(
                            'Medications',
                            _report!['medications'],
                            Icons.medication_outlined,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _countTile(
                            'Medical history',
                            _report!['medicalHistory'],
                            Icons.history_edu_outlined,
                          ),
                          _countTile(
                            'Appointments',
                            _report!['appointments'],
                            Icons.event_available_outlined,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _previewReport,
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Preview PDF'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _downloadReport,
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('Download PDF'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _shareReport,
                        icon: const Icon(Icons.share_outlined),
                        label: const Text('Share with doctor'),
                      ),
                    ],
                  ),
                ),
    );
  }
}
