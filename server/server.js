'use strict';

const http = require('http');
const { Server } = require('socket.io');

const PORT = process.env.PORT || 3000;

// roomId -> { peers: Map<socketId, {id, name}>, speakers: Set<socketId> }
const rooms = new Map();

const httpServer = http.createServer((req, res) => {
  if (req.url === '/' || req.url === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, rooms: rooms.size, uptime: process.uptime() }));
    return;
  }
  res.writeHead(404);
  res.end();
});

const io = new Server(httpServer, {
  cors: { origin: '*' },
  pingInterval: 10000,
  pingTimeout: 8000,
  maxHttpBufferSize: 1e5,
});

function cleanRoom(v) {
  return String(v || '').trim().toUpperCase().replace(/[^A-Z0-9_-]/g, '').slice(0, 32);
}

function cleanName(v) {
  // eslint-disable-next-line no-control-regex
  const n = String(v || '').replace(/[\u0000-\u001f]/g, '').trim().slice(0, 24);
  return n || 'Anonymous';
}

function speakersOf(roomId) {
  const r = rooms.get(roomId);
  if (!r) return [];
  return [...r.speakers]
    .map((id) => r.peers.get(id))
    .filter(Boolean)
    .map((p) => ({ id: p.id, name: p.name }));
}

function broadcastSpeakers(roomId) {
  io.to(roomId).emit('speakers', speakersOf(roomId));
}

function leaveRoom(socket) {
  const roomId = socket.data.room;
  if (!roomId) return;
  socket.data.room = null;
  socket.leave(roomId);
  const r = rooms.get(roomId);
  if (!r) return;
  const wasSpeaking = r.speakers.delete(socket.id);
  r.peers.delete(socket.id);
  io.to(roomId).emit('peer-left', { id: socket.id });
  if (wasSpeaking) broadcastSpeakers(roomId);
  if (r.peers.size === 0) rooms.delete(roomId);
}

io.on('connection', (socket) => {
  socket.data.room = null;
  socket.data.name = 'Anonymous';

  socket.on('join', (payload, ack) => {
    const roomId = cleanRoom(payload && payload.room);
    const name = cleanName(payload && payload.name);
    if (!roomId) {
      if (typeof ack === 'function') ack({ ok: false, error: 'Invalid room id' });
      return;
    }
    if (socket.data.room) leaveRoom(socket);

    socket.data.room = roomId;
    socket.data.name = name;
    socket.join(roomId);

    if (!rooms.has(roomId)) rooms.set(roomId, { peers: new Map(), speakers: new Set() });
    const r = rooms.get(roomId);
    const others = [...r.peers.values()].map((p) => ({ id: p.id, name: p.name }));
    r.peers.set(socket.id, { id: socket.id, name });

    // Tell the joiner who is here (joiner will send WebRTC offers to all of them).
    socket.emit('room-state', {
      self: socket.id,
      room: roomId,
      peers: others,
      speakers: speakersOf(roomId),
    });
    // Tell everybody else a new peer arrived (they wait for its offer).
    socket.to(roomId).emit('peer-joined', { id: socket.id, name });
    if (typeof ack === 'function') ack({ ok: true });
    console.log(`[join] ${name} (${socket.id}) -> ${roomId} (${r.peers.size} peers)`);
  });

  // WebRTC SDP / ICE relay
  socket.on('signal', (payload) => {
    const roomId = socket.data.room;
    if (!roomId || !payload || typeof payload.to !== 'string') return;
    const r = rooms.get(roomId);
    if (!r || !r.peers.has(payload.to)) return;
    io.to(payload.to).emit('signal', { from: socket.id, data: payload.data });
  });

  // Push-to-talk with optional exclusive channel lock
  socket.on('ptt-start', (payload, ack) => {
    const roomId = socket.data.room;
    const r = roomId && rooms.get(roomId);
    if (!r) {
      if (typeof ack === 'function') ack({ ok: false, error: 'Not in a room' });
      return;
    }
    const exclusive = !!(payload && payload.exclusive);
    const othersTalking = [...r.speakers].some((id) => id !== socket.id);
    if (exclusive && othersTalking) {
      if (typeof ack === 'function') ack({ ok: false, error: 'busy', speakers: speakersOf(roomId) });
      return;
    }
    r.speakers.add(socket.id);
    broadcastSpeakers(roomId);
    if (typeof ack === 'function') ack({ ok: true });
  });

  socket.on('ptt-end', () => {
    const roomId = socket.data.room;
    const r = roomId && rooms.get(roomId);
    if (!r) return;
    if (r.speakers.delete(socket.id)) broadcastSpeakers(roomId);
  });

  // Instant ping: whole room, or one peer via { to }
  socket.on('ping-peer', (payload, ack) => {
    const roomId = socket.data.room;
    const r = roomId && rooms.get(roomId);
    if (!r) {
      if (typeof ack === 'function') ack({ ok: false });
      return;
    }
    const msg = { from: socket.id, name: socket.data.name, direct: false, at: Date.now() };
    if (payload && typeof payload.to === 'string') {
      if (!r.peers.has(payload.to)) {
        if (typeof ack === 'function') ack({ ok: false, error: 'peer gone' });
        return;
      }
      msg.direct = true;
      io.to(payload.to).emit('ping-alert', msg);
    } else {
      socket.to(roomId).emit('ping-alert', msg);
    }
    if (typeof ack === 'function') ack({ ok: true });
  });

  socket.on('disconnect', () => {
    leaveRoom(socket);
  });
});

httpServer.listen(PORT, () => {
  console.log(`Walkie signaling server listening on :${PORT}`);
});
