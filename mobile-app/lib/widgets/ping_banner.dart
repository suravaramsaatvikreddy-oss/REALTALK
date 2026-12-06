import 'package:flutter/material.dart';

import '../models.dart';

/// Full-screen amber flash + top banner shown when a ping arrives.
class PingOverlay extends StatefulWidget {
  const PingOverlay({super.key, required this.ping, required this.onDismiss});

  final PingEvent? ping;
  final VoidCallback onDismiss;

  @override
  State<PingOverlay> createState() => _PingOverlayState();
}

class _PingOverlayState extends State<PingOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 350))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ping = widget.ping;
    if (ping == null) return const SizedBox.shrink();
    final text = ping.direct
        ? '${ping.fromName} pinged you!'
        : '${ping.fromName} pinged the channel!';
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: widget.onDismiss,
            child: Container(
              color: Colors.amber.withOpacity(0.10 + 0.28 * _c.value),
              alignment: Alignment.topCenter,
              child: SafeArea(
                child: Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                  decoration: BoxDecoration(
                    color: Color.lerp(Colors.amber.shade700, Colors.orange.shade900, _c.value),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 16)],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.notifications_active, color: Colors.white, size: 30),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          text,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
