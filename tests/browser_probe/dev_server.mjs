// Minimal static server for the browser probe (Node >= 18, no dependencies).
// Serves tests/browser_probe on http://127.0.0.1:<port>, a WebSocket echo on /ws
// and accepts POST /report (written to logs/). Binds to loopback only.
import http from 'node:http';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const logsDir = path.resolve(here, '..', '..', 'logs');
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.svg': 'image/svg+xml', '.webmanifest': 'application/manifest+json' };

export function startServer(port = 8765, host = '127.0.0.1') {
  const server = http.createServer((req, res) => {
    const url = new URL(req.url, 'http://x');
    if (req.method === 'POST' && url.pathname === '/report') {
      let body = '';
      req.on('data', (c) => { body += c; if (body.length > 1e6) req.destroy(); });
      req.on('end', () => {
        try { JSON.parse(body); } catch { res.writeHead(400).end('bad json'); return; }
        fs.mkdirSync(logsDir, { recursive: true });
        const file = path.join(logsDir, `browser_probe_${new Date().toISOString().replace(/[:.]/g, '-')}.json`);
        fs.writeFileSync(file, body);
        res.writeHead(204).end();
      });
      return;
    }
    let p = url.pathname === '/' ? '/index.html' : url.pathname;
    const file = path.join(here, path.normalize(p).replace(/^([/\\])+/, ''));
    if (!file.startsWith(here) || !fs.existsSync(file) || fs.statSync(file).isDirectory() || file.endsWith('.mjs')) { res.writeHead(404).end(); return; }
    res.writeHead(200, { 'Content-Type': types[path.extname(file)] || 'application/octet-stream', 'Cache-Control': 'no-store' });
    fs.createReadStream(file).pipe(res);
  });

  // RFC 6455 echo for small unfragmented text frames - enough for the probe.
  server.on('upgrade', (req, socket) => {
    if (new URL(req.url, 'http://x').pathname !== '/ws') { socket.destroy(); return; }
    const accept = crypto.createHash('sha1').update(req.headers['sec-websocket-key'] + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
    socket.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
    socket.on('data', (buf) => {
      const opcode = buf[0] & 0x0f;
      if (opcode === 0x8) { socket.end(Buffer.from([0x88, 0x00])); return; }
      let len = buf[1] & 0x7f; let off = 2;
      if (len === 126) { len = buf.readUInt16BE(2); off = 4; }
      const mask = buf.subarray(off, off + 4); off += 4;
      const data = Buffer.alloc(len);
      for (let i = 0; i < len; i++) data[i] = buf[off + i] ^ mask[i % 4];
      const header = len < 126 ? Buffer.from([0x81, len]) : Buffer.from([0x81, 126, len >> 8, len & 0xff]);
      socket.write(Buffer.concat([header, data]));
    });
    socket.on('error', () => {});
  });

  return new Promise((resolve) => server.listen(port, host, () => resolve(server)));
}

if (process.argv[1] && fileURLToPath(import.meta.url) === path.resolve(process.argv[1])) {
  const port = Number(process.argv[2] || 8765);
  startServer(port).then(() => console.log(`XR probe on http://127.0.0.1:${port}/ (Ctrl+C to stop)`));
}
