import 'package:flutter/material.dart';

import '../config.dart';
import '../prefs.dart';
import '../services/walkie_service.dart';

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key, required this.service});
  final WalkieService service;

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final _room = TextEditingController();
  final _name = TextEditingController();
  final _server = TextEditingController(text: AppConfig.defaultServerUrl);
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final saved = await Prefs.load();
    if (!mounted) return;
    setState(() {
      _room.text = saved.room;
      _name.text = saved.name;
      if (saved.server.isNotEmpty) _server.text = saved.server;
      _loading = false;
    });
    // "Join once & stay connected": rejoin automatically if we were connected last time.
    if (saved.autoJoin && saved.room.isNotEmpty && saved.name.isNotEmpty) {
      _connect();
    }
  }

  Future<void> _connect() async {
    final room = _room.text.trim();
    final name = _name.text.trim();
    final url = _server.text.trim();
    if (room.isEmpty || name.isEmpty || url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a Room ID, a Display Name and a server URL.')),
      );
      return;
    }
    setState(() => _busy = true);
    await widget.service.connect(room: room, name: name, url: url);
    if (mounted) setState(() => _busy = false);
  }

  @override
  void dispose() {
    _room.dispose();
    _name.dispose();
    _server.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final err = widget.service.lastError;
    return Scaffold(
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(Icons.settings_input_antenna, size: 72, color: Colors.indigoAccent),
                        const SizedBox(height: 12),
                        const Text(
                          'WALKIE TALKIE',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 3),
                        ),
                        const SizedBox(height: 32),
                        TextField(
                          controller: _room,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Room ID',
                            hintText: 'ALPHA-01',
                            prefixIcon: Icon(Icons.tag),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _name,
                          maxLength: 24,
                          decoration: const InputDecoration(
                            labelText: 'Display Name',
                            prefixIcon: Icon(Icons.person),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        Theme(
                          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: const Text('Server'),
                            children: [
                              TextField(
                                controller: _server,
                                keyboardType: TextInputType.url,
                                decoration: const InputDecoration(
                                  labelText: 'Signaling server URL',
                                  prefixIcon: Icon(Icons.dns),
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ),
                        ),
                        if (err != null) ...[
                          const SizedBox(height: 8),
                          Text(err, style: const TextStyle(color: Colors.redAccent)),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 56,
                          child: FilledButton.icon(
                            onPressed: _busy ? null : _connect,
                            icon: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.power_settings_new),
                            label: const Text('CONNECT', style: TextStyle(fontSize: 18, letterSpacing: 2)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
