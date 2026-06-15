import 'package:flutter/material.dart';

class GlowingChest extends StatelessWidget {
  const GlowingChest({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 220,
      width: 220,
      child: Stack(
        alignment: Alignment.center,
        children: [

          /// glow behind chest
          Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.amber.withOpacity(0.35),
                  blurRadius: 90,
                  spreadRadius: 12,
                ),
              ],
            ),
          ),

          /// chest body
          Positioned(
            bottom: 0,
            child: Container(
              width: 170,
              height: 100,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFFFF3A1),
                    Color(0xFFFFD700),
                    Color(0xFFDAA520),
                  ],
                ),
                borderRadius: BorderRadius.circular(25),
                border: Border.all(
                  color: const Color(0xFFB8860B),
                  width: 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 6),
                  )
                ],
              ),
            ),
          ),

          /// chest lid
          Positioned(
            bottom: 80,
            child: Container(
              width: 170,
              height: 60,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFFFF3A1),
                    Color(0xFFFFD700),
                    Color(0xFFB8860B),
                  ],
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(120),
                  topRight: Radius.circular(120),
                ),
                border: Border.all(
                  color: const Color(0xFF8B7500),
                  width: 3,
                ),
              ),
            ),
          ),

          /// lock
          Positioned(
            bottom: 85,
            child: Container(
              width: 40,
              height: 25,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFFFFF8DC),
                    Color(0xFFFFD700),
                    Color(0xFFB8860B),
                  ],
                ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFF8B7500),
                  width: 2,
                ),
              ),
            ),
          ),

          /// floating particles
          Positioned(
            top: 20,
            child: _particle(18),
          ),

          Positioned(
            left: 40,
            top: 70,
            child: _particle(12),
          ),

          Positioned(
            right: 40,
            top: 70,
            child: _particle(12),
          ),
        ],
      ),
    );
  }

  Widget _particle(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.amberAccent.withOpacity(0.8),
        shape: BoxShape.circle,
      ),
    );
  }
}