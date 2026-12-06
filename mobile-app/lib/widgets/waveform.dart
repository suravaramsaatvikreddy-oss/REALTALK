import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Animated speaking indicator. Bars dance while [active], flatten when idle.
class Waveform extends StatefulWidget {
  const Waveform({
    super.key,
    required this.active,
    this.color = Colors.greenAccent,
    this.height = 40,
    this.bars = 24,
    this.barWidth = 4,
  });

  final bool active;
  final Color color;
  final double height;
  final int bars;
  final double barWidth;

  @override
  State<Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<Waveform> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value * 2 * math.pi;
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(widget.bars, (i) {
              double f = 0.08;
              if (widget.active) {
                final v = math.sin(t * 2 + i * 0.9).abs() * 0.55 +
                    math.sin(t * 3 + i * 1.7).abs() * 0.45;
                f = 0.15 + v * 0.85;
              }
              return Container(
                width: widget.barWidth,
                height: widget.height * f,
                margin: EdgeInsets.symmetric(horizontal: widget.barWidth * 0.3),
                decoration: BoxDecoration(
                  color: widget.color.withOpacity(widget.active ? 1 : 0.3),
                  borderRadius: BorderRadius.circular(widget.barWidth),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
