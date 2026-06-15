import 'package:flutter/material.dart';
import 'package:shadow_app/models/ShadowTheme.dart';
import 'package:shadow_app/pages/on_Boarding_page.dart';
import 'package:shadow_app/pages/goal_input_page.dart';
import 'package:shadow_app/pages/daily_quest_page.dart';
import 'package:shadow_app/pages/profile_android.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShadowTheme.bg,
      appBar: AppBar(
        backgroundColor: ShadowTheme.surface,
        elevation: 0,
        title: const Text('Shadow System',
            style: TextStyle(
                color: ShadowTheme.textPrimary, fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 8),
          _tile(
            context,
            icon: Icons.auto_awesome,
            label: 'Generate Skill Tree (AI)',
            subtitle: 'Goal → Assessment → Tree',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const GoalInputPage())),
          ),
          _tile(
            context,
            icon: Icons.shield_moon_rounded,
            label: 'Daily Quests',
            subtitle: 'Practice today\'s quests',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const DailyQuestPage())),
          ),
          _tile(
            context,
            icon: Icons.person_rounded,
            label: 'Profile',
            subtitle: 'View your XP and stats',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ProfileAndroid())),
          ),
          _tile(
            context,
            icon: Icons.play_arrow_rounded,
            label: 'Onboarding',
            subtitle: 'Welcome / sign-in flow',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const OnBoardingPage())),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context,
      {required IconData icon,
      required String label,
      required String subtitle,
      required VoidCallback onTap}) {
    return Card(
      color: ShadowTheme.surface,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0x267B61FF))),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        leading: CircleAvatar(
          backgroundColor: ShadowTheme.accent.withOpacity(0.15),
          child: Icon(icon, color: ShadowTheme.accent),
        ),
        title: Text(label,
            style: const TextStyle(
                color: ShadowTheme.textPrimary,
                fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle,
            style: const TextStyle(color: ShadowTheme.textSecondary)),
        trailing: const Icon(Icons.arrow_forward_ios_rounded,
            color: ShadowTheme.accent, size: 16),
        onTap: onTap,
      ),
    );
  }
}
