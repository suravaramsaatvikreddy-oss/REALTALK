import 'package:flutter/material.dart';

/// Big hold-to-talk button. Uses raw pointer events (no gesture arena delay) for minimum latency.
class PttButton extends StatelessWidget {
  const PttButton({
    super.key,
    required this.enabled,
    required this.transmitting,
    required this.busy,
    required this.onDown,
    required this.onUp,
  });

  final bool enabled;
  final bool transmitting;
  final bool busy;
  final VoidCallback onDown;
  final VoidCallback onUp;

  @override
  Widget build(BuildContext context) {
    final Color base;
    final String label;
    final IconData icon;
    if (!enabled) {
      base = Colors.blueGrey.shade700;
      label = 'OFFLINE';
      icon = Icons.wifi_off;
    } else if (transmitting) {
      base = Colors.redAccent;
      label = 'TRANSMITTING';
      icon = Icons.mic;
    } else if (busy) {
      base = Colors.orange.shade800;
      label = 'CHANNEL BUSY';
      icon = Icons.block;
    } else {
      base = Colors.indigo.shade500;
      label = 'HOLD TO TALK';
      icon = Icons.mic_none;
    }

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        if (enabled) onDown();
      },
      onPointerUp: (_) => onUp(),
      onPointerCancel: (_) => onUp(),
      child: AnimatedScale(
        scale: transmitting ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 80),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 220,
          height: 220,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [base.withOpacity(0.95), Color.lerp(base, Colors.black, 0.45)!],
              center: const Alignment(-0.3, -0.4),
              radius: 0.95,
            ),
            boxShadow: [
              BoxShadow(
                color: base.withOpacity(transmitting ? 0.75 : 0.35),
                blurRadius: transmitting ? 40 : 18,
                spreadRadius: transmitting ? 8 : 2,
              ),
            ],
            border: Border.all(color: Colors.white24, width: 3),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 72, color: Colors.white),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
