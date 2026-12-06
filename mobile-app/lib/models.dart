enum LinkState { idle, connecting, connected, reconnecting }

class PeerInfo {
  PeerInfo(this.id, this.name);
  final String id;
  final String name;

  /// True when the WebRTC audio link to this peer is established.
  bool linked = false;
}

class PingEvent {
  PingEvent({required this.fromId, required this.fromName, required this.direct});
  final String fromId;
  final String fromName;
  final bool direct;
}
