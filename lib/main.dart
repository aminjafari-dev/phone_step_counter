import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:phone_step_counter/liquid_glass.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const StepCounterApp());
}

class StepCounterApp extends StatelessWidget {
  const StepCounterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Step Counter',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF000000),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6F7BFF),
          brightness: Brightness.dark,
        ),
      ),
      home: const Home(),
    );
  }
}


class Home extends StatelessWidget {
  const Home({super.key});

  @override
  Widget build(BuildContext context) {
    return const LiquidGlassTest();
  }
}


class StepCounterHomePage extends StatefulWidget {
  const StepCounterHomePage({super.key});

  @override
  State<StepCounterHomePage> createState() => _StepCounterHomePageState();
}

class _StepCounterHomePageState extends State<StepCounterHomePage> {
  static const int dailyGoal = 10000;
  static const String _baselineDateKeyName = 'baseline_date';
  static const String _baselineStepKeyName = 'baseline_steps';
  static const double _glassSquareSize = 100;

  StreamSubscription<StepCount>? _stepCountSubscription;
  int _stepsToday = 0;
  int _baselineSteps = 0;
  int _selectedNavIndex = 0;
  bool _isLoading = true;
  bool _hasPermission = false;
  String? _errorMessage;
  Offset _glassOffset = const Offset(24, 96);

  @override
  void initState() {
    super.initState();
    _initializeStepTracking();
  }

  @override
  void dispose() {
    _stepCountSubscription?.cancel();
    super.dispose();
  }

  Future<void> _initializeStepTracking() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final granted = await _requestActivityPermission();
    if (!granted) {
      if (!mounted) return;
      setState(() {
        _hasPermission = false;
        _isLoading = false;
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _hasPermission = true;
    });

    await _restoreBaseline();
    _startStepStream();
  }

  Future<bool> _requestActivityPermission() async {
    var status = await Permission.activityRecognition.status;
    if (status.isGranted) return true;

    status = await Permission.activityRecognition.request();
    return status.isGranted;
  }

  Future<void> _restoreBaseline() async {
    final prefs = await SharedPreferences.getInstance();
    final dateKey = _todayKey();
    final savedDate = prefs.getString(_baselineDateKeyName);
    final savedBaseline = prefs.getInt(_baselineStepKeyName);

    if (savedDate == dateKey && savedBaseline != null) {
      _baselineSteps = savedBaseline;
    } else {
      _baselineSteps = 0;
      await prefs.setString(_baselineDateKeyName, dateKey);
      await prefs.remove(_baselineStepKeyName);
    }
  }

  void _startStepStream() {
    _stepCountSubscription?.cancel();
    _stepCountSubscription = Pedometer.stepCountStream.listen(
      _onStepCount,
      onError: _onStepError,
      cancelOnError: false,
    );
  }

  Future<void> _onStepCount(StepCount event) async {
    final prefs = await SharedPreferences.getInstance();
    final dateKey = _todayKey();
    final savedDate = prefs.getString(_baselineDateKeyName);

    if (savedDate != dateKey) {
      _baselineSteps = event.steps;
      await prefs.setString(_baselineDateKeyName, dateKey);
      await prefs.setInt(_baselineStepKeyName, _baselineSteps);
    } else if (_baselineSteps == 0) {
      _baselineSteps = prefs.getInt(_baselineStepKeyName) ?? event.steps;
      await prefs.setInt(_baselineStepKeyName, _baselineSteps);
    }

    final calculated = event.steps - _baselineSteps;
    if (!mounted) return;
    setState(() {
      _stepsToday = calculated < 0 ? 0 : calculated;
      _isLoading = false;
      _errorMessage = null;
    });
  }

  void _onStepError(dynamic error) {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _errorMessage = 'Step sensor is unavailable on this device.';
    });
  }

  String _todayKey() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_stepsToday / dailyGoal).clamp(0.0, 1.0);
    final remaining = dailyGoal - _stepsToday;

    return Scaffold(
      bottomNavigationBar: NavigationBar(
        height: 72,
        selectedIndex: _selectedNavIndex,
        onDestinationSelected: (index) {
          setState(() {
            _selectedNavIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.directions_walk_outlined),
            selectedIcon: Icon(Icons.directions_walk),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights),
            label: 'Insights',
          ),
          NavigationDestination(
            icon: Icon(Icons.flag_outlined),
            selectedIcon: Icon(Icons.flag),
            label: 'Goals',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxX = (constraints.maxWidth - _glassSquareSize).clamp(
              0.0,
              double.infinity,
            );
            final maxY = (constraints.maxHeight - _glassSquareSize).clamp(
              0.0,
              double.infinity,
            );

            final clampedOffset = Offset(
              _glassOffset.dx.clamp(0.0, maxX),
              _glassOffset.dy.clamp(0.0, maxY),
            );

            return Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Today',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFF9FAFB),
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Keep moving, you are doing great.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: const Color(0xFFD1D5DB),
                        ),
                      ),
                      if (_isLoading) ...[
                        const SizedBox(height: 16),
                        const LinearProgressIndicator(
                          borderRadius: BorderRadius.all(Radius.circular(999)),
                          minHeight: 5,
                        ),
                      ],
                      if (!_hasPermission) ...[
                        const SizedBox(height: 16),
                        _PermissionCard(onGrantTap: _initializeStepTracking),
                      ] else if (_errorMessage != null) ...[
                        const SizedBox(height: 16),
                        _ErrorCard(
                          message: _errorMessage!,
                          onRetryTap: _initializeStepTracking,
                        ),
                      ],
                      const SizedBox(height: 28),
                      _StepRing(
                        progress: progress,
                        steps: _stepsToday,
                        goal: dailyGoal,
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: _StatCard(
                              title: 'Distance',
                              value:
                                  '${(_stepsToday * 0.00075).toStringAsFixed(2)} km',
                              icon: Icons.route_rounded,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatCard(
                              title: 'Calories',
                              value:
                                  '${(_stepsToday * 0.04).toStringAsFixed(0)} kcal',
                              icon: Icons.local_fire_department_rounded,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _ProgressInfo(
                        progress: progress,
                        remainingSteps: remaining > 0 ? remaining : 0,
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: clampedOffset.dx,
                  top: clampedOffset.dy,
                  child: GestureDetector(
                    onPanUpdate: (details) {
                      setState(() {
                        _glassOffset = Offset(
                          (_glassOffset.dx + details.delta.dx).clamp(0.0, maxX),
                          (_glassOffset.dy + details.delta.dy).clamp(0.0, maxY),
                        );
                      });
                    },
                    child: const _LiquidGlassSquare(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({required this.onGrantTap});

  final VoidCallback onGrantTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.privacy_tip_outlined, color: Color(0xFF9A3412)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Allow Activity Recognition to read your phone step counter.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF7C2D12),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(onPressed: onGrantTap, child: const Text('Allow')),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetryTap});

  final String message;
  final VoidCallback onRetryTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFB91C1C)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF7F1D1D),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(onPressed: onRetryTap, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _StepRing extends StatelessWidget {
  const _StepRing({
    required this.progress,
    required this.steps,
    required this.goal,
  });

  final double progress;
  final int steps;
  final int goal;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFF7F9FF)],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.blueGrey.withValues(alpha: 0.08),
            blurRadius: 36,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Center(
        child: SizedBox(
          width: 230,
          height: 230,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size.square(230),
                painter: _RingPainter(progress.clamp(0.0, 1.0)),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.directions_walk_rounded,
                    color: Color(0xFF6F7BFF),
                    size: 26,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$steps',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF111827),
                    ),
                  ),
                  Text(
                    'of $goal steps',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF6B7280),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - stroke) / 2;

    final backgroundPaint = Paint()
      ..color = const Color(0xFFE6EBF5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    final progressPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF8591FF), Color(0xFF5BC7FF)],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, backgroundPaint);

    final start = -math.pi / 2;
    final sweep = 2 * math.pi * progress;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      start,
      sweep,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE7ECF5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFF6F7BFF)),
          const SizedBox(height: 12),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF111827),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF6B7280)),
          ),
        ],
      ),
    );
  }
}

class _ProgressInfo extends StatelessWidget {
  const _ProgressInfo({required this.progress, required this.remainingSteps});

  final double progress;
  final int remainingSteps;

  @override
  Widget build(BuildContext context) {
    final percent = (progress * 100).clamp(0, 100).toStringAsFixed(0);
    final label = remainingSteps == 0
        ? 'Goal reached. Great work!'
        : '$remainingSteps steps left to reach your goal.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2FF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_outline_rounded,
            color: Color(0xFF5463DF),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$percent% completed. $label',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF374151),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiquidGlassSquare extends StatelessWidget {
  const _LiquidGlassSquare();

  @override
  Widget build(BuildContext context) {
    return LiquidGlass.withOwnLayer(
      settings:  LiquidGlassSettings(
        thickness: 20,
        glassColor: Colors.black.withValues(alpha: 0.2),
        lightIntensity: 1.3,
        blur: 0,
      ),
      shape: LiquidRoundedSuperellipse(borderRadius: 220),
      child: SizedBox.square(
        dimension: 100,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(80),
            border: Border.all(color: Colors.black.withValues(alpha: 0.02), width: 10),
          ),
        ),
      ),
    );
  }
}
