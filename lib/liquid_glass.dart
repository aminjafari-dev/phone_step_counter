import 'package:flutter/material.dart';
import 'package:gradient_borders/gradient_borders.dart';

class LiquidGlassTest extends StatelessWidget {
  const LiquidGlassTest({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: Image.asset('assets/img/background2.jpeg', fit: BoxFit.cover),
          ),
          Align(alignment: Alignment.center, child: const ButtonGlass()),
        ],
      ),
    );
  }
}

class ButtonGlass extends StatelessWidget {
  const ButtonGlass({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 140,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(14),
        border: GradientBoxBorder(
          width: 2,
          gradient: LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0.05),
              Colors.white,
              Colors.white.withValues(alpha: 0.05),
            ],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
        ),
      ),
      child: const Center(
        child: Text(
          'Button',
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
      ),
    );
  }
}
