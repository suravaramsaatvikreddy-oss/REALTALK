import 'package:flutter/material.dart';

import '../models.dart';
import '../services/walkie_service.dart';
import '../widgets/ping_banner.dart';
import '../widgets/ptt_button.dart';
import '../widgets/waveform.dart';

class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key, required this.service});
  final WalkieService service;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> with WidgetsBindingObserver {
  WalkieService get s => widget.service;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      s.ensureConnected();
    } else if (state == AppLifecycleState.paused) {
      s.stopTalking();
    }
  }

  Widget _statusChip() {
    final Color c;
    final String t;
    switch (s.link) {
      case LinkState.connected:
        c = Colors.greenAccent;
        t = 'ONLINE';
        break;
      case LinkState.reconnecting:
        c = Colors.orangeAccent;
        t = s.reconnectAttempt > 0 ? 'RECONNECTING (${s.reconnectAttempt})' : 'RECONNECTING';
        break;
      default:
        c = Colors.blueGrey;
        t = 'CONNECTING';
    }
    return Chip(
      avatar: CircleAvatar(backgroundColor: c, radius: 6),
      label: Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _peerTile({
    required String id,
    required String name,
    required bool self,
    required bool online,
    required bool linked,
    required bool speaking,
  }) {
    return ListTile(
      dense: true,
      leading: Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            backgroundColor: speaking ? Colors.redAccent : Colors.indigo.shade700,
            child: Text(name.isEmpty ? '?' : name[0].toUpperCase()),
          ),
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                color: online ? Colors.greenAccent : Colors.grey,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.black, width: 2),
              ),
            ),
          ),
        ],
      ),
      title: Text(self ? '$name (you)' : name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        speaking
            ? 'Talking…'
            : self
                ? 'This device'
                : (linked ? 'Audio link ready' : 'Linking audio…'),
        style: TextStyle(color: speaking ? Colors.redAccent : Colors.white54),
      ),
      trailing: speaking
          ? SizedBox(
              width: 70,
              child: Waveform(active: true, color: Colors.redAccent, height: 24, bars: 8, barWidth: 3),
            )
          : (self
              ? null
              : IconButton(
                  tooltip: 'Ping $name',
                  icon: const Icon(Icons.notifications_active_outlined, color: Colors.amberAccent),
                  onPressed: () {
                    s.pingPeer(id);
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(duration: const Duration(seconds: 1), content: Text('Pinged $name')),
                      );
                  },
                )),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final others = s.speakers.entries.where((e) => e.key != s.selfId).toList();
        final String status;
        final Color statusColor;
        if (s.transmitting) {
          status = 'TRANSMITTING';
          statusColor = Colors.redAccent;
        } else if (others.isNotEmpty) {
          status = '${others.map((e) => e.value).join(', ')} talking';
          statusColor = Colors.orangeAccent;
        } else {
          status = 'Channel clear';
          statusColor = Colors.greenAccent;
        }
        final anyoneTalking = s.transmitting || others.isNotEmpty;
        final peerList = s.peers.values.toList()..sort((a, b) => a.name.compareTo(b.name));

        return Scaffold(
          appBar: AppBar(
            title: Text('Room ${s.room}'),
            actions: [
              Padding(padding: const EdgeInsets.only(right: 4), child: _statusChip()),
              IconButton(
                tooltip: 'Leave room',
                icon: const Icon(Icons.logout),
                onPressed: () async {
                  await s.disconnect();
                },
              ),
            ],
          ),
          body: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Row(
                      children: [
                        const Icon(Icons.group, size: 18, color: Colors.white54),
                        const SizedBox(width: 6),
                        Text('${peerList.length + 1} in room',
                            style: const TextStyle(color: Colors.white54)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        _peerTile(
                          id: s.selfId,
                          name: s.name,
                          self: true,
                          online: s.isConnected,
                          linked: true,
                          speaking: s.transmitting,
                        ),
                        for (final p in peerList)
                          _peerTile(
                            id: p.id,
                            name: p.name,
                            self: false,
                            online: true,
                            linked: p.linked,
                            speaking: s.speakers.containsKey(p.id),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    color: statusColor.withOpacity(0.12),
                    child: Column(
                      children: [
                        Text(status,
                            style: TextStyle(
                                color: statusColor, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                        const SizedBox(height: 6),
                        Waveform(active: anyoneTalking, color: statusColor, height: 36),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  PttButton(
                    enabled: s.isConnected,
                    transmitting: s.transmitting,
                    busy: s.exclusiveMode && s.channelBusyByOthers,
                    onDown: s.startTalking,
                    onUp: s.stopTalking,
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 52,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: Colors.amber.shade800),
                              onPressed: s.isConnected
                                  ? () {
                                      s.pingRoom();
                                      ScaffoldMessenger.of(context)
                                        ..hideCurrentSnackBar()
                                        ..showSnackBar(const SnackBar(
                                            duration: Duration(seconds: 1),
                                            content: Text('Pinged the channel')));
                                    }
                                  : null,
                              icon: const Icon(Icons.notifications_active),
                              label: const Text('PING ROOM',
                                  style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('Channel lock', style: TextStyle(fontSize: 11)),
                            Switch(value: s.exclusiveMode, onChanged: s.setExclusive),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 16 + MediaQuery.of(context).padding.bottom),
                ],
              ),
              PingOverlay(ping: s.activePing, onDismiss: s.dismissPing),
            ],
          ),
        );
      },
    );
  }
}
