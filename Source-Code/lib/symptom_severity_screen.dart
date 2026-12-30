import 'package:flutter/material.dart';

class SeverityObservationResult {
  const SeverityObservationResult({
    required this.severity,
    required this.observationDetails,
    required this.notes,
  });

  final String severity;
  final String observationDetails;
  final String notes;
}

class SymptomSeverityScreen extends StatefulWidget {
  const SymptomSeverityScreen({
    required this.initialSeverity,
    required this.initialObservationDetails,
    required this.initialNotes,
    super.key,
  });

  final String initialSeverity;
  final String initialObservationDetails;
  final String initialNotes;

  @override
  State<SymptomSeverityScreen> createState() => _SymptomSeverityScreenState();
}

class _SymptomSeverityScreenState extends State<SymptomSeverityScreen> {
  static const navy = Color(0xFF183B66);

  late String _severity;
  late TextEditingController _observationController;
  late TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    _severity = widget.initialSeverity;
    _observationController =
        TextEditingController(text: widget.initialObservationDetails);
    _notesController = TextEditingController(text: widget.initialNotes);
  }

  @override
  void dispose() {
    _observationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const options = [
      (
        'Mild',
        'Symptoms are noticeable but manageable',
        Color(0xFF5AAE7D),
      ),
      (
        'Moderate',
        'Symptoms affect comfort or daily activity',
        Color(0xFFF0A44A),
      ),
      (
        'Severe',
        'Symptoms are intense or significantly affecting the child',
        Color(0xFFD85A67),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Symptom Severity')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Select severity',
              style: TextStyle(
                color: navy,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            ...options.map(
              (option) => Card(
                color: _severity == option.$1
                    ? option.$3.withOpacity(0.10)
                    : null,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _severity = option.$1),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Radio<String>(
                          value: option.$1,
                          groupValue: _severity,
                          activeColor: option.$3,
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _severity = value);
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                option.$1,
                                style: TextStyle(
                                  color: option.$3,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                option.$2,
                                style: const TextStyle(
                                  color: Color(0xFF73849A),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _observationController,
              maxLines: 4,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Parent observation',
                alignLabelWithHint: true,
                hintText: 'Describe what you noticed',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _notesController,
              maxLines: 4,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Additional notes',
                alignLabelWithHint: true,
                hintText: 'Anything else you want to record',
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Record observations only. This screen does not provide or store a medical diagnosis.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF73849A),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: () {
                  Navigator.pop(
                    context,
                    SeverityObservationResult(
                      severity: _severity,
                      observationDetails:
                          _observationController.text.trim(),
                      notes: _notesController.text.trim(),
                    ),
                  );
                },
                child: const Text('Save observations'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
