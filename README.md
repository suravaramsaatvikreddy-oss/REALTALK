# Walkie Talkie

Push-to-talk voice (WebRTC mesh) + instant ping, Flutter client, Node/Socket.IO signaling.

```
/server        Node.js + Socket.IO signaling, presence, PTT lock, ping
/mobile-app    Flutter app (Android)
/.github       CI that builds app-release.apk
```

See the chat answer for the full deployment guide. Quick local test:

```bash
cd server && npm install && npm start      # http://localhost:3000/health
```
