import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../config.dart';
import '../models.dart';
import '../prefs.dart';
import 'sound_service.dart';

/// Owns the signaling socket, the WebRTC mesh (one RTCPeerConnection per peer),
/// the push-to-talk state machine and ping handling.
///
/// Topology: full mesh. The peer that JOINS sends an offer to every peer already
/// in the room, so there is never offer glare.
class WalkieService extends ChangeNotifier {
  WalkieService(this._sound);

  final SoundService _sound;

  io.Socket? _socket;
  MediaStream? _localStream;
  final Map<String, RTCPeerConnection> _pcs = {};
  final Map<String, List<RTCIceCandidate>> _pending = {};
  final Set<String> _remoteSet = {};
  bool _wantConnected = false;
  Timer? _pingTimer;

  // ---- public state ----
  LinkState link = LinkState.idle;
  String room = '';
  String name = '';
  String serverUrl = '';
  String selfId = '';
  String? lastError;
  int reconnectAttempt = 0;
  bool exclusiveMode = true;
  bool transmitting = false;
  final Map<String, PeerInfo> peers = {};
  final Map<String, String> speakers = {}; // id -> name (includes self when talking)
  PingEvent? activePing;

  bool get isConnected => link == LinkState.connected;
  bool get channelBusyByOthers => speakers.keys.any((id) => id != selfId);

  void setExclusive(bool v) {
    exclusiveMode = v;
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // Connection lifecycle
  // ------------------------------------------------------------------

  Future<void> connect({required String room, required String name, required String url}) async {
    this.room = room.trim().toUpperCase();
    this.name = name.trim();
    serverUrl = url.trim();
    lastError = null;
    reconnectAttempt = 0;
    _wantConnected = true;
    link = LinkState.connecting;
    notifyListeners();

    try {
      await _prepareAudio();
    } catch (e) {
      lastError = e.toString();
      _wantConnected = false;
      link = LinkState.idle;
      notifyListeners();
      return;
    }

    await Prefs.saveSession(this.room, this.name, serverUrl);
    _openSocket();
  }

  Future<void> _prepareAudio() async {
    if (_localStream != null) return;
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      throw 'Microphone permission denied. Enable it in Android settings.';
    }
    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': {
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
      'video': false,
    });
    for (final t in stream.getAudioTracks()) {
      t.enabled = false; // PTT: muted by default
    }
    _localStream = stream;
    try {
      await Helper.setSpeakerphoneOn(true);
    } catch (_) {}
    try {
      await WakelockPlus.enable();
    } catch (_) {}
  }

  void _openSocket() {
    _socket?.dispose();
    final s = io.io(
      serverUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setReconnectionAttempts(1000000)
          .setReconnectionDelay(1000) // exponential: 1s, 2s, 4s ... capped below
          .setReconnectionDelayMax(15000)
          .setRandomizationFactor(0.5)
          .setTimeout(10000)
          .build(),
    );
    _socket = s;

    s.onConnect((_) {
      reconnectAttempt = 0;
      lastError = null;
      selfId = s.id ?? '';
      // Any previous peer connections belong to the old socket id: rebuild from scratch.
      _closeAllPeers();
      peers.clear();
      speakers.clear();
      s.emit('join', {'room': room, 'name': name});
    });

    s.onDisconnect((reason) {
      _forceStopTalking();
      if (!_wantConnected) return;
      link = LinkState.reconnecting;
      notifyListeners();
      // When the server itself closed the socket, socket.io does not auto-reconnect.
      if (reason == 'io server disconnect') {
        Future.delayed(const Duration(seconds: 2), () {
          if (_wantConnected && _socket == s && !s.connected) s.connect();
        });
      }
    });

    s.onConnectError((err) {
      if (!_wantConnected) return;
      reconnectAttempt++;
      lastError = 'Cannot reach server';
      link = LinkState.reconnecting;
      notifyListeners();
    });

    s.on('room-state', (data) {
      final m = Map<String, dynamic>.from(data as Map);
      selfId = (m['self'] as String?) ?? selfId;
      peers.clear();
      for (final p in (m['peers'] as List? ?? const [])) {
        final pm = Map<String, dynamic>.from(p as Map);
        peers[pm['id'] as String] = PeerInfo(pm['id'] as String, (pm['name'] as String?) ?? 'Peer');
      }
      _applySpeakers(m['speakers'] as List? ?? const [], silent: true);
      link = LinkState.connected;
      notifyListeners();
      for (final id in peers.keys.toList()) {
        _connectTo(id);
      }
    });

    s.on('peer-joined', (data) {
      final m = Map<String, dynamic>.from(data as Map);
      peers[m['id'] as String] = PeerInfo(m['id'] as String, (m['name'] as String?) ?? 'Peer');
      notifyListeners();
    });

    s.on('peer-left', (data) {
      final id = (data as Map)['id'] as String;
      peers.remove(id);
      speakers.remove(id);
      _pending.remove(id);
      _disposePc(id);
      notifyListeners();
    });

    s.on('signal', (data) {
      _onSignal(Map<String, dynamic>.from(data as Map));
    });

    s.on('speakers', (data) {
      _applySpeakers(data as List, silent: false);
      notifyListeners();
    });

    s.on('ping-alert', (data) {
      final m = Map<String, dynamic>.from(data as Map);
      _showPing(PingEvent(
        fromId: m['from'] as String,
        fromName: (m['name'] as String?) ?? 'Someone',
        direct: m['direct'] == true,
      ));
    });

    s.connect();
  }

  /// Called when the app returns to the foreground.
  void ensureConnected() {
    if (!_wantConnected) return;
    final s = _socket;
    if (s == null) {
      _openSocket();
    } else if (!s.connected) {
      link = LinkState.reconnecting;
      notifyListeners();
      s.connect();
    }
  }

  Future<void> disconnect() async {
    _wantConnected = false;
    _forceStopTalking();
    await Prefs.setAutoJoin(false);
    _socket?.dispose();
    _socket = null;
    await _closeAllPeers();
    try {
      for (final t in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _localStream?.dispose();
    } catch (_) {}
    _localStream = null;
    try {
      await WakelockPlus.disable();
    } catch (_) {}
    peers.clear();
    speakers.clear();
    selfId = '';
    activePing = null;
    link = LinkState.idle;
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // WebRTC mesh
  // ------------------------------------------------------------------

  Future<RTCPeerConnection> _createPc(String peerId) async {
    final pc = await createPeerConnection({
      'iceServers': AppConfig.iceServers,
      'sdpSemantics': 'unified-plan',
    });

    final stream = _localStream;
    if (stream != null) {
      for (final t in stream.getAudioTracks()) {
        await pc.addTrack(t, stream);
      }
    }

    pc.onIceCandidate = (RTCIceCandidate c) {
      if (c.candidate == null) return;
      _sendSignal(peerId, {'type': 'candidate', 'candidate': c.toMap()});
    };

    pc.onTrack = (RTCTrackEvent e) {
      if (e.track.kind == 'audio') {
        e.track.enabled = true; // remote audio plays through the speakerphone automatically
      }
    };

    pc.onConnectionState = (RTCPeerConnectionState state) {
      final info = peers[peerId];
      if (info != null) {
        info.linked = state == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
        notifyListeners();
      }
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed &&
          _wantConnected &&
          peers.containsKey(peerId) &&
          _pcs[peerId] == pc &&
          selfId.compareTo(peerId) < 0) {
        // Deterministic side retries so both ends never offer at once.
        Future.delayed(const Duration(seconds: 1), () {
          if (_wantConnected && peers.containsKey(peerId) && _pcs[peerId] == pc) {
            _connectTo(peerId);
          }
        });
      }
    };

    _pcs[peerId] = pc;
    return pc;
  }

  Future<void> _connectTo(String peerId) async {
    try {
      await _disposePc(peerId);
      final pc = await _createPc(peerId);
      final offer = await pc.createOffer({'offerToReceiveAudio': true});
      await pc.setLocalDescription(offer);
      _sendSignal(peerId, {'type': 'offer', 'sdp': offer.sdp});
    } catch (e) {
      debugPrint('connectTo($peerId) failed: $e');
    }
  }

  Future<void> _onSignal(Map<String, dynamic> payload) async {
    final from = payload['from'] as String;
    final data = Map<String, dynamic>.from(payload['data'] as Map);
    try {
      switch (data['type']) {
        case 'offer':
          await _disposePc(from);
          final pc = await _createPc(from);
          await pc.setRemoteDescription(RTCSessionDescription(data['sdp'] as String, 'offer'));
          _remoteSet.add(from);
          await _flushPending(from, pc);
          final answer = await pc.createAnswer({'offerToReceiveAudio': true});
          await pc.setLocalDescription(answer);
          _sendSignal(from, {'type': 'answer', 'sdp': answer.sdp});
          break;
        case 'answer':
          final pc = _pcs[from];
          if (pc == null) return;
          await pc.setRemoteDescription(RTCSessionDescription(data['sdp'] as String, 'answer'));
          _remoteSet.add(from);
          await _flushPending(from, pc);
          break;
        case 'candidate':
          final c = Map<String, dynamic>.from(data['candidate'] as Map);
          final cand = RTCIceCandidate(
            c['candidate'] as String?,
            c['sdpMid'] as String?,
            c['sdpMLineIndex'] as int?,
          );
          final pc = _pcs[from];
          if (pc != null && _remoteSet.contains(from)) {
            await pc.addCandidate(cand);
          } else {
            _pending.putIfAbsent(from, () => []).add(cand);
          }
          break;
      }
    } catch (e) {
      debugPrint('signal error from $from: $e');
    }
  }

  Future<void> _flushPending(String peerId, RTCPeerConnection pc) async {
    final list = _pending.remove(peerId);
    if (list == null) return;
    for (final c in list) {
      try {
        await pc.addCandidate(c);
      } catch (_) {}
    }
  }

  void _sendSignal(String to, Map<String, dynamic> data) {
    _socket?.emit('signal', {'to': to, 'data': data});
  }

  Future<void> _disposePc(String peerId) async {
    _remoteSet.remove(peerId);
    final pc = _pcs.remove(peerId);
    if (pc == null) return;
    try {
      pc.onIceCandidate = null;
      pc.onTrack = null;
      pc.onConnectionState = null;
      await pc.close();
    } catch (_) {}
  }

  Future<void> _closeAllPeers() async {
    for (final id in _pcs.keys.toList()) {
      await _disposePc(id);
    }
    _pending.clear();
    _remoteSet.clear();
  }

  // ------------------------------------------------------------------
  // Push-to-talk
  // ------------------------------------------------------------------

  void _setMic(bool on) {
    for (final t in _localStream?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = on;
    }
  }

  /// Returns false when the press was refused (channel busy / offline).
  /// Intentionally synchronous so the mic opens the instant the finger lands.
  bool startTalking() {
    if (!isConnected || transmitting || _socket == null) return false;
    if (exclusiveMode && channelBusyByOthers) {
      _sound.denied();
      _sound.vibrateShort();
      return false;
    }
    _setMic(true);
    transmitting = true;
    speakers[selfId] = name;
    _sound.txStart();
    _sound.vibrateShort();
    notifyListeners();

    _socket!.emitWithAck('ptt-start', {'exclusive': exclusiveMode}, ack: (res) {
      if (res is Map && res['ok'] == false && transmitting) {
        // Server says someone else got the channel first.
        _forceStopTalking();
        _sound.denied();
        notifyListeners();
      }
    });
    return true;
  }

  void stopTalking() {
    if (!transmitting) return;
    _setMic(false);
    transmitting = false;
    speakers.remove(selfId);
    _socket?.emit('ptt-end');
    _sound.txEnd();
    notifyListeners();
  }

  void _forceStopTalking() {
    if (!transmitting) return;
    _setMic(false);
    transmitting = false;
    speakers.remove(selfId);
  }

  void _applySpeakers(List list, {required bool silent}) {
    final before = Set<String>.from(speakers.keys.where((id) => id != selfId));
    final next = <String, String>{};
    for (final e in list) {
      final m = Map<String, dynamic>.from(e as Map);
      next[m['id'] as String] = (m['name'] as String?) ?? 'Peer';
    }
    if (transmitting) next[selfId] = name;
    speakers
      ..clear()
      ..addAll(next);
    if (silent) return;
    final after = Set<String>.from(speakers.keys.where((id) => id != selfId));
    if (before.isEmpty && after.isNotEmpty && !transmitting) {
      _sound.rxStart();
    } else if (before.isNotEmpty && after.isEmpty && !transmitting) {
      _sound.rxEnd();
    }
  }

  // ------------------------------------------------------------------
  // Ping
  // ------------------------------------------------------------------

  /// Works even when nobody holds the mic: it is a pure WebSocket event.
  void pingRoom() {
    if (!isConnected) return;
    _socket?.emit('ping-peer', {});
  }

  void pingPeer(String peerId) {
    if (!isConnected) return;
    _socket?.emit('ping-peer', {'to': peerId});
  }

  void _showPing(PingEvent e) {
    activePing = e;
    notifyListeners();
    _sound.ping();
    _sound.vibratePing();
    _pingTimer?.cancel();
    _pingTimer = Timer(const Duration(seconds: 5), () {
      activePing = null;
      notifyListeners();
    });
  }

  void dismissPing() {
    _pingTimer?.cancel();
    activePing = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _pingTimer?.cancel();
    _socket?.dispose();
    super.dispose();
  }
}
