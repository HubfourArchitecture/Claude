// Mock of the HoloLens Windows Device Portal for integration tests of
// src/shared/powershell/WhatsAppXR.Wdp.psm1. NOT a real device - it encodes our
// reading of the documented API, so a PASS here proves client mechanics
// (TLS pinning, auth, CSRF, multipart, polling), not protocol fidelity.
//
// Usage: node wdp_mock.mjs <pfxPath> <pfxPassword> <port> <user> <password>
// Writes "READY <port>" to stdout when listening.
import https from 'node:https';
import fs from 'node:fs';

const [pfxPath, pfxPass, portArg, user, pass] = process.argv.slice(2);
const port = Number(portArg || 18443);
const csrf = 'mock-csrf-' + Math.random().toString(36).slice(2);
let installPolls = 0;
let installed = false;
const log = [];

const pkgs = () => ({
  InstalledPackages: [
    { Name: 'Microsoft.MicrosoftEdge.Stable', PackageFamilyName: 'Microsoft.MicrosoftEdge.Stable_8wekyb3d8bbwe',
      PackageFullName: 'Microsoft.MicrosoftEdge.Stable_140.0.1.0_arm64__8wekyb3d8bbwe',
      PackageRelativeId: 'Microsoft.MicrosoftEdge.Stable_8wekyb3d8bbwe!App', Version: { Major: 140, Minor: 0, Build: 1, Revision: 0 } },
    ...(installed ? [{ Name: 'Hubfour.WhatsAppXR', PackageFamilyName: 'Hubfour.WhatsAppXR_abc', PackageFullName: 'Hubfour.WhatsAppXR_1.0.0.0_arm64__abc',
      PackageRelativeId: 'Hubfour.WhatsAppXR_abc!App', Version: { Major: 1, Minor: 0, Build: 0, Revision: 0 } }] : [])
  ]
});

function authorized(req) {
  const h = req.headers.authorization || '';
  if (!h.startsWith('Basic ')) return false;
  const [u, p] = Buffer.from(h.slice(6), 'base64').toString().split(':');
  return u === 'auto-' + user && p === pass; // mock only accepts the "auto-" prefix
}

const server = https.createServer({ pfx: fs.readFileSync(pfxPath), passphrase: pfxPass }, (req, res) => {
  const url = new URL(req.url, 'https://x');
  const send = (code, obj) => {
    const headers = { 'Set-Cookie': `CSRF-Token=${csrf}; Path=/` };
    if (obj !== undefined) headers['Content-Type'] = 'application/json';
    res.writeHead(code, headers);
    res.end(obj === undefined ? undefined : JSON.stringify(obj));
  };
  let body = [];
  req.on('data', (c) => body.push(c));
  req.on('end', () => {
    body = Buffer.concat(body);
    if (url.pathname === '/_log') return send(200, log);
    if (!authorized(req)) { res.writeHead(401, { 'WWW-Authenticate': 'Basic realm="Windows Device Portal"' }); return res.end(); }
    if (req.method !== 'GET' && req.headers['x-csrf-token'] !== csrf) return send(403, { Reason: 'CSRF token missing/invalid' });
    log.push({ method: req.method, path: url.pathname, query: Object.fromEntries(url.searchParams) });
    const key = `${req.method} ${url.pathname}`;
    switch (key) {
      case 'GET /api/os/info': return send(200, { ComputerName: 'HOLOLENS-MOCK', OsEdition: 'Holographic', OsEditionId: 136, OsVersion: '10.0.22621.1000.arm64fre.ni_release', Platform: 'HoloLens 2' });
      case 'GET /api/os/devicefamily': return send(200, { DeviceType: 'Windows.Holographic' });
      case 'GET /api/power/battery': return send(200, { AcOnline: 1, Charging: 1, MaximumCapacity: 100, RemainingCapacity: 80 });
      case 'GET /api/app/packagemanager/packages': return send(200, pkgs());
      case 'POST /api/app/packagemanager/package': {
        const ok = (req.headers['content-type'] || '').startsWith('multipart/form-data') && body.includes(Buffer.from(url.searchParams.get('package') || '\u0000'));
        if (!ok) return send(400, { Reason: 'expected multipart with package file' });
        installPolls = 0; installed = true; return send(200, undefined);
      }
      case 'GET /api/app/packagemanager/state':
        installPolls++;
        if (installPolls < 2) { res.writeHead(204); return res.end(); }
        return send(200, { Code: 0, CodeText: 'Success', Reason: 'Success', Success: true });
      case 'DELETE /api/app/packagemanager/package':
        installed = false; return send(200, undefined);
      case 'POST /api/taskmanager/app': {
        const appid = Buffer.from(url.searchParams.get('appid') || '', 'base64').toString();
        const pkg = Buffer.from(url.searchParams.get('package') || '', 'base64').toString();
        const known = pkgs().InstalledPackages.some((p) => p.PackageRelativeId === appid && p.PackageFullName === pkg);
        return known ? send(200, undefined) : send(400, { Reason: `unknown app ${appid} / ${pkg}` });
      }
      case 'GET /api/debug/dump/usermode/dumps': return send(200, { CrashDumps: [] });
      default: return send(404, { Reason: 'not mocked: ' + key });
    }
  });
});
server.listen(port, '127.0.0.1', () => console.log(`READY ${port}`));
