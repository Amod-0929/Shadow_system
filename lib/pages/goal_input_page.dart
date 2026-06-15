import 'package:flutter/material.dart';
import 'package:shadow_app/models/ShadowTheme.dart';
import 'package:shadow_app/pages/assessment_page.dart';

class GoalInputPage extends StatefulWidget {
  const GoalInputPage({super.key});

  @override
  State<GoalInputPage> createState() => _GoalInputPageState();
}

class _GoalInputPageState extends State<GoalInputPage> {
  final TextEditingController _goalController = TextEditingController();
  String _domain = 'Data Structures';
  double _hoursPerWeek = 5;

  static const List<String> _domains = [
    // Computer Science & Software
    'Data Structures',
    'Algorithms',
    'Web Development',
    'Mobile Development',
    'Game Development',
    'DevOps & Cloud',
    'Cybersecurity',
    'Databases & SQL',
    'Operating Systems',
    'Computer Networks',
    'Systems Programming',
    'Competitive Programming',

    // AI / Data
    'Machine Learning',
    'Deep Learning',
    'Data Science',
    'Data Analytics',
    'Artificial Intelligence',
    'Natural Language Processing',
    'Computer Vision',
    'Prompt Engineering',

    // Math
    'Mathematics',
    'Calculus',
    'Linear Algebra',
    'Probability & Statistics',
    'Discrete Mathematics',
    'Number Theory',

    // Sciences
    'Physics',
    'Chemistry',
    'Biology',
    'Astronomy',
    'Environmental Science',
    'Neuroscience',

    // Engineering
    'Electrical Engineering',
    'Mechanical Engineering',
    'Civil Engineering',
    'Robotics',
    'Embedded Systems',
    'Electronics',

    // Business & Finance
    'Business',
    'Entrepreneurship',
    'Marketing',
    'Digital Marketing',
    'Finance',
    'Personal Finance',
    'Investing',
    'Accounting',
    'Economics',
    'Product Management',
    'Project Management',

    // Design & Creative
    'UI/UX Design',
    'Graphic Design',
    'Illustration',
    'Animation',
    'Photography',
    'Video Editing',
    '3D Modeling',
    'Architecture',

    // Humanities & Social
    'History',
    'Philosophy',
    'Psychology',
    'Sociology',
    'Political Science',
    'Law',
    'Geography',
    'Anthropology',

    // Language & Writing
    'Language',
    'English',
    'Spanish',
    'French',
    'German',
    'Mandarin',
    'Japanese',
    'Hindi',
    'Creative Writing',
    'Public Speaking',
    'Journalism',

    // Music
    'Music Theory',
    'Guitar',
    'Piano',
    'Singing',
    'Music Production',
    'DJing',

    // Lifestyle & Skills
    'Fitness',
    'Nutrition',
    'Yoga',
    'Meditation',
    'Cooking',
    'Baking',
    'Chess',
    'Drawing',
    'Painting',
    'Gardening',
    'Woodworking',

    // Academic Exam Prep
    'SAT Prep',
    'GRE Prep',
    'IELTS / TOEFL',
    'School Curriculum',

    'Custom',
  ];

  void _next() {
    final goal = _goalController.text.trim();
    if (goal.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a goal first')),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AssessmentPage(
          goal: goal,
          domain: _domain,
          hoursPerWeek: _hoursPerWeek.round(),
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
        title: const Text('New Goal',
            style: TextStyle(color: ShadowTheme.textPrimary)),
        iconTheme: const IconThemeData(color: ShadowTheme.accent),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('What do you want to learn?',
                style: TextStyle(
                    color: ShadowTheme.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            TextField(
              controller: _goalController,
              maxLines: 3,
              style: const TextStyle(color: ShadowTheme.textPrimary),
              decoration: InputDecoration(
                hintText: 'e.g. Learn data structures in 4 weeks',
                hintStyle: const TextStyle(color: ShadowTheme.textSecondary),
                filled: true,
                fillColor: ShadowTheme.surface,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 24),
            const Text('Domain',
                style: TextStyle(
                    color: ShadowTheme.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: ShadowTheme.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _domain,
                  isExpanded: true,
                  dropdownColor: ShadowTheme.surface,
                  style: const TextStyle(color: ShadowTheme.textPrimary),
                  items: _domains
                      .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                      .toList(),
                  onChanged: (v) => setState(() => _domain = v ?? _domain),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('Hours per week: ${_hoursPerWeek.round()}',
                style: const TextStyle(
                    color: ShadowTheme.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            Slider(
              value: _hoursPerWeek,
              min: 1,
              max: 30,
              divisions: 29,
              activeColor: ShadowTheme.accent,
              label: '${_hoursPerWeek.round()} h',
              onChanged: (v) => setState(() => _hoursPerWeek = v),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _next,
                style: ElevatedButton.styleFrom(
                  backgroundColor: ShadowTheme.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Next: Assessment',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
