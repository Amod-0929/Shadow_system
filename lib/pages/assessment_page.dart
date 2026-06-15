import 'package:flutter/material.dart';
import 'package:shadow_app/models/ShadowTheme.dart';
import 'package:shadow_app/pages/generating_page.dart';

class AssessmentPage extends StatefulWidget {
  final String goal;
  final String domain;
  final int hoursPerWeek;

  const AssessmentPage({
    super.key,
    required this.goal,
    required this.domain,
    required this.hoursPerWeek,
  });

  @override
  State<AssessmentPage> createState() => _AssessmentPageState();
}

class _AssessmentPageState extends State<AssessmentPage> {
  // 0 = none, 1 = some, 2 = strong
  final Map<String, int> _answers = {
    'basics': 0,
    'intermediate': 0,
    'advanced': 0,
  };

  static const List<Map<String, String>> _questions = [
    {'key': 'basics', 'q': 'How comfortable are you with the basics?'},
    {'key': 'intermediate', 'q': 'How comfortable are you with intermediate topics?'},
    {'key': 'advanced', 'q': 'How comfortable are you with advanced topics?'},
  ];

  static const List<String> _labels = ['None', 'Some', 'Strong'];

  void _submit() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GeneratingPage(
          goal: widget.goal,
          domain: widget.domain,
          hoursPerWeek: widget.hoursPerWeek,
          assessment: Map<String, int>.from(_answers),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShadowTheme.bg,
      appBar: AppBar(
        backgroundColor: ShadowTheme.surface,
        title: const Text('Assessment',
            style: TextStyle(color: ShadowTheme.textPrimary)),
        iconTheme: const IconThemeData(color: ShadowTheme.accent),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Tell us your prior knowledge so we can tune the tree.',
            style: TextStyle(color: ShadowTheme.textSecondary),
          ),
          const SizedBox(height: 16),
          ..._questions.map((q) {
            final key = q['key']!;
            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: ShadowTheme.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(q['q']!,
                      style: const TextStyle(
                          color: ShadowTheme.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  Row(
                    children: List.generate(3, (i) {
                      final selected = _answers[key] == i;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: OutlinedButton(
                            onPressed: () =>
                                setState(() => _answers[key] = i),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: selected
                                  ? ShadowTheme.accent
                                  : Colors.transparent,
                              foregroundColor: selected
                                  ? Colors.white
                                  : ShadowTheme.textSecondary,
                              side: BorderSide(
                                  color: selected
                                      ? ShadowTheme.accent
                                      : ShadowTheme.surfaceAlt),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text(_labels[i]),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: ShadowTheme.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Generate Skill Tree',
                  style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}
