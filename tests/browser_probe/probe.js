/*
 * XR Browser Probe - synthetic capability test for the WhatsApp XR project.
 * - Makes NO external network requests (only same-origin: sw.js, /ws, /report).
 * - Reads no personal data; device labels are counted, never stored.
 * Results use the project status vocabulary: PASS, FAIL, UNSUPPORTED, WARN, INFO,
 * PENDING (needs a user click).
 */
(function () {
  'use strict';

  var results = [];
  var order = [];
  var deferredInstall = null;

  function $(id) { return document.getElementById(id); }

  function set(group, check, status, detail) {
    var key = group + '|' + check;
    var item = { group: group, check: check, status: status, detail: detail == null ? '' : String(detail) };
    var idx = order.indexOf(key);
    if (idx === -1) { order.push(key); results.push(item); } else { results[idx] = item; }
    render();
  }

  function render() {
    var tbody = $('rows');
    var html = '';
    var lastGroup = null;
    var counts = {};
    results.forEach(function (r) {
      counts[r.status] = (counts[r.status] || 0) + 1;
      if (r.group !== lastGroup) { html += '<tr class="group"><td colspan="3">' + esc(r.group) + '</td></tr>'; lastGroup = r.group; }
      html += '<tr><td>' + esc(r.check) + '</td><td><span class="st ' + esc(r.status) + '">' + esc(r.status) +
        '</span></td><td class="detail">' + esc(r.detail) + '</td></tr>';
    });
    tbody.innerHTML = html;
    $('summary').innerHTML = Object.keys(counts).sort().map(function (k) { return k + ': <b>' + counts[k] + '</b>'; }).join(' &nbsp; ');
    $('json').textContent = JSON.stringify(report(), null, 2);
  }

  function esc(s) {
    return String(s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; });
  }

  function toast(msg) {
    var t = $('toast'); t.textContent = msg; t.style.display = 'block';
    clearTimeout(toast._t); toast._t = setTimeout(function () { t.style.display = 'none'; }, 3500);
  }

  function report() {
    return {
      probeVersion: 1,
      generated: new Date().toISOString(),
      userAgent: navigator.userAgent,
      secureContext: window.isSecureContext,
      origin: location.origin,
      results: results
    };
  }

  function withTimeout(p, ms, label) {
    return Promise.race([p, new Promise(function (_, rej) { setTimeout(function () { rej(new Error('timeout ' + ms + ' ms' + (label ? ' (' + label + ')' : ''))); }, ms); })]);
  }

  function needsSecure(group, check) {
    if (!window.isSecureContext) { set(group, check, 'WARN', 'not testable: page is not a secure context (use https or localhost)'); return true; }
    return false;
  }

  // ---------------------------------------------------------------- tests
  function testEnvironment() {
    var g = 'Umgebung';
    set(g, 'User-Agent', 'INFO', navigator.userAgent);
    set(g, 'Secure Context', window.isSecureContext ? 'PASS' : 'WARN', location.origin);
    set(g, 'Viewport / DPR', 'INFO', window.innerWidth + 'x' + window.innerHeight + ' @' + window.devicePixelRatio + ', screen ' + screen.width + 'x' + screen.height);
    set(g, 'Eingabe', 'INFO', 'maxTouchPoints=' + (navigator.maxTouchPoints || 0) + ', pointer:coarse=' + matchMedia('(pointer: coarse)').matches +
      ', hover=' + matchMedia('(hover: hover)').matches);
    set(g, 'Display-Modus', 'INFO', matchMedia('(display-mode: standalone)').matches ? 'standalone (installed app)' : 'browser tab');
    if (navigator.userAgentData && navigator.userAgentData.getHighEntropyValues) {
      return navigator.userAgentData.getHighEntropyValues(['platform', 'platformVersion', 'architecture', 'bitness', 'model', 'fullVersionList'])
        .then(function (v) {
          var brands = (v.fullVersionList || []).map(function (b) { return b.brand + ' ' + b.version; }).join(', ');
          set(g, 'UA Client Hints', 'INFO', v.platform + ' ' + v.platformVersion + ' arch=' + v.architecture + ' ' + v.bitness + 'bit model=' + (v.model || '-') + ' | ' + brands);
        }).catch(function (e) { set(g, 'UA Client Hints', 'WARN', e.message); });
    }
    set(g, 'UA Client Hints', 'UNSUPPORTED', 'navigator.userAgentData missing');
    return Promise.resolve();
  }

  function testJavaScript() {
    var g = 'JavaScript';
    var features = {
      'ES2017 async/await': 'return (async function(){ await 1; return true; })() instanceof Promise',
      'ES2020 optional chaining / nullish': 'var o={a:{b:1}}; return o?.a?.b === 1 && (null ?? 2) === 2',
      'ES2020 BigInt': 'return typeof BigInt(1) === "bigint"',
      'ES2021 WeakRef': 'return typeof WeakRef === "function"',
      'ES2022 class fields / at()': 'class A { #x = 1; get x(){ return this.#x; } }; return new A().x === 1 && [1,2].at(-1) === 2',
      'WebAssembly': 'return typeof WebAssembly === "object" && typeof WebAssembly.instantiate === "function"',
      'Web Crypto subtle': 'return !!(window.crypto && crypto.subtle)',
      'TextEncoder / Streams': 'return typeof TextEncoder === "function" && typeof ReadableStream === "function"'
    };
    Object.keys(features).forEach(function (k) {
      try { set(g, k, new Function(features[k])() ? 'PASS' : 'FAIL', ''); } catch (e) { set(g, k, 'UNSUPPORTED', e.message); }
    });
    return Promise.resolve();
  }

  function testWebSocket() {
    var g = 'Netzwerk';
    if (typeof WebSocket !== 'function') { set(g, 'WebSocket', 'UNSUPPORTED', 'WebSocket missing'); return Promise.resolve(); }
    var url = (location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/ws';
    if (location.protocol === 'file:') { set(g, 'WebSocket', 'INFO', 'API present; echo test needs the probe server'); return Promise.resolve(); }
    return withTimeout(new Promise(function (resolve, reject) {
      var ws = new WebSocket(url);
      var t0 = performance.now();
      ws.onopen = function () { ws.send('xr-probe'); };
      ws.onmessage = function (ev) { ws.close(); ev.data === 'xr-probe' ? resolve(Math.round(performance.now() - t0)) : reject(new Error('unexpected echo')); };
      ws.onerror = function () { reject(new Error('connection error')); };
    }), 4000, 'ws').then(function (ms) { set(g, 'WebSocket (Echo)', 'PASS', 'round trip ' + ms + ' ms via ' + url); })
      .catch(function (e) { set(g, 'WebSocket (Echo)', 'WARN', 'API present, echo failed: ' + e.message + ' (server without /ws?)'); });
  }

  function testStorage() {
    var g = 'Speicher';
    try { localStorage.setItem('xr-probe', '1'); localStorage.removeItem('xr-probe'); set(g, 'localStorage', 'PASS', ''); }
    catch (e) { set(g, 'localStorage', 'FAIL', e.message); }
    var idb = !window.indexedDB ? Promise.resolve(set(g, 'IndexedDB', 'UNSUPPORTED', 'indexedDB missing')) :
      withTimeout(new Promise(function (resolve, reject) {
        var name = 'xr-probe-' + Date.now();
        var req = indexedDB.open(name, 1);
        req.onupgradeneeded = function () { req.result.createObjectStore('s'); };
        req.onerror = function () { reject(req.error || new Error('open failed')); };
        req.onsuccess = function () {
          var db = req.result;
          var tx = db.transaction('s', 'readwrite');
          tx.objectStore('s').put({ v: 42 }, 'k');
          tx.oncomplete = function () {
            var r = db.transaction('s').objectStore('s').get('k');
            r.onsuccess = function () {
              db.close();
              indexedDB.deleteDatabase(name);
              r.result && r.result.v === 42 ? resolve() : reject(new Error('read back mismatch'));
            };
          };
          tx.onerror = function () { reject(tx.error); };
        };
      }), 4000, 'idb').then(function () { set(g, 'IndexedDB (write/read/delete)', 'PASS', ''); })
        .catch(function (e) { set(g, 'IndexedDB (write/read/delete)', 'FAIL', e.message); });
    var est = (navigator.storage && navigator.storage.estimate) ? navigator.storage.estimate().then(function (s) {
      set(g, 'Speicherkontingent', 'INFO', Math.round((s.quota || 0) / 1048576) + ' MB quota, ' + Math.round((s.usage || 0) / 1048576) + ' MB used');
      return navigator.storage.persisted ? navigator.storage.persisted() : null;
    }).then(function (p) { if (p !== null && p !== undefined) set(g, 'Persistenter Speicher', 'INFO', p ? 'granted' : 'not granted (best effort)'); })
      : Promise.resolve(set(g, 'Speicherkontingent', 'UNSUPPORTED', 'navigator.storage missing'));
    var cacheP = window.caches ? window.caches.open('xr-probe').then(function () { return window.caches.delete('xr-probe'); })
      .then(function () { set(g, 'Cache API', 'PASS', ''); }).catch(function (e) { set(g, 'Cache API', 'FAIL', e.message); })
      : Promise.resolve(set(g, 'Cache API', window.isSecureContext ? 'UNSUPPORTED' : 'WARN', 'caches missing'));
    return Promise.all([idb, est, cacheP]);
  }

  function testServiceWorker() {
    var g = 'PWA';
    if (!('serviceWorker' in navigator)) {
      set(g, 'Service Worker', window.isSecureContext ? 'UNSUPPORTED' : 'WARN', window.isSecureContext ? 'API missing' : 'requires secure context');
      return Promise.resolve();
    }
    return withTimeout(navigator.serviceWorker.register('sw.js').then(function () { return navigator.serviceWorker.ready; })
      .then(function (reg) {
        return new Promise(function (resolve, reject) {
          var ch = new MessageChannel();
          navigator.serviceWorker.addEventListener('message', function onMsg(ev) {
            if (ev.data === 'pong') { navigator.serviceWorker.removeEventListener('message', onMsg); resolve(reg); }
          });
          (reg.active || reg.waiting || reg.installing).postMessage('ping');
          setTimeout(function () { reject(new Error('no pong')); }, 3000);
          void ch;
        });
      }), 8000, 'sw').then(function () { set(g, 'Service Worker (register + message)', 'PASS', ''); })
      .catch(function (e) { set(g, 'Service Worker (register + message)', 'FAIL', e.message); })
      .then(function () {
        set(g, 'Push API', ('PushManager' in window) ? 'PASS' : 'UNSUPPORTED', 'presence only (no subscription created)');
        set(g, 'Badging API', ('setAppBadge' in navigator) ? 'PASS' : 'UNSUPPORTED', 'presence only');
        set(g, 'Installierbarkeit', deferredInstall ? 'PASS' : 'INFO', deferredInstall ? 'beforeinstallprompt received' : 'no beforeinstallprompt (yet) - check browser menu "Install as app"');
      });
  }

  function testNotificationsPassive() {
    var g = 'Benachrichtigungen';
    if (!('Notification' in window)) { set(g, 'Notification API', window.isSecureContext ? 'UNSUPPORTED' : 'WARN', 'API missing'); return; }
    set(g, 'Notification API', 'PASS', 'permission=' + Notification.permission);
    set(g, 'Testbenachrichtigung', 'PENDING', 'press "Benachrichtigung testen"');
  }

  function testMedia() {
    var g = 'Medien';
    var a = document.createElement('audio');
    var v = document.createElement('video');
    var types = {
      'Audio OGG/Opus (Sprachnachrichten)': [a, 'audio/ogg; codecs="opus"'],
      'Audio MP4/AAC': [a, 'audio/mp4; codecs="mp4a.40.2"'],
      'Audio MPEG': [a, 'audio/mpeg'],
      'Video MP4/H.264': [v, 'video/mp4; codecs="avc1.42E01E, mp4a.40.2"'],
      'Video WebM/VP9': [v, 'video/webm; codecs="vp9"'],
      'Video MP4/HEVC': [v, 'video/mp4; codecs="hvc1.1.6.L93.B0"']
    };
    Object.keys(types).forEach(function (k) {
      var r = types[k][0].canPlayType(types[k][1]);
      set(g, k, r === 'probably' ? 'PASS' : (r === 'maybe' ? 'WARN' : 'UNSUPPORTED'), 'canPlayType=' + (r || '""'));
    });
    if (window.MediaRecorder && MediaRecorder.isTypeSupported) {
      var rec = ['audio/webm;codecs=opus', 'audio/ogg;codecs=opus', 'audio/mp4'].filter(function (t) { return MediaRecorder.isTypeSupported(t); });
      set(g, 'MediaRecorder (Aufnahme)', rec.length ? 'PASS' : 'FAIL', rec.join(', ') || 'no audio type');
    } else { set(g, 'MediaRecorder (Aufnahme)', 'UNSUPPORTED', 'MediaRecorder missing'); }
    try {
      var Ctx = window.AudioContext || window.webkitAudioContext;
      if (!Ctx) throw new Error('missing');
      var c = new Ctx(); set(g, 'Web Audio', 'PASS', 'sampleRate=' + c.sampleRate); c.close();
    } catch (e) { set(g, 'Web Audio', 'UNSUPPORTED', e.message); }
    var hasGum = !!(navigator.mediaDevices && navigator.mediaDevices.getUserMedia);
    set(g, 'getUserMedia', hasGum ? 'PASS' : (window.isSecureContext ? 'UNSUPPORTED' : 'WARN'), hasGum ? 'API present; press "Mikrofon testen"' : 'missing');
    set(g, 'Mikrofonzugriff', 'PENDING', 'press "Mikrofon testen"');
    if (navigator.mediaDevices && navigator.mediaDevices.enumerateDevices) {
      return navigator.mediaDevices.enumerateDevices().then(function (d) {
        var c = { audioinput: 0, audiooutput: 0, videoinput: 0 };
        d.forEach(function (x) { c[x.kind] = (c[x.kind] || 0) + 1; });
        set(g, 'Geraete (Anzahl)', 'INFO', 'mic=' + c.audioinput + ' speaker=' + c.audiooutput + ' camera=' + c.videoinput);
      }).catch(function (e) { set(g, 'Geraete (Anzahl)', 'WARN', e.message); });
    }
    return Promise.resolve();
  }

  function testWebRTC() {
    var g = 'WebRTC';
    if (typeof RTCPeerConnection !== 'function') { set(g, 'RTCPeerConnection', 'UNSUPPORTED', 'missing'); return Promise.resolve(); }
    set(g, 'RTCPeerConnection', 'PASS', '');
    if (window.RTCRtpReceiver && RTCRtpReceiver.getCapabilities) {
      var vc = (RTCRtpReceiver.getCapabilities('video') || { codecs: [] }).codecs.map(function (c) { return c.mimeType.replace('video/', ''); });
      var ac = (RTCRtpReceiver.getCapabilities('audio') || { codecs: [] }).codecs.map(function (c) { return c.mimeType.replace('audio/', ''); });
      var uniq = function (a) { return a.filter(function (x, i) { return a.indexOf(x) === i && !/rtx|red|ulpfec|flexfec|CN|telephone-event/i.test(x); }); };
      set(g, 'Video-Decoder', vc.some(function (c) { return /H264/i.test(c); }) ? 'PASS' : 'WARN', uniq(vc).join(', '));
      set(g, 'Audio-Codecs', ac.some(function (c) { return /opus/i.test(c); }) ? 'PASS' : 'WARN', uniq(ac).join(', '));
    } else { set(g, 'Codec-Abfrage', 'UNSUPPORTED', 'RTCRtpReceiver.getCapabilities missing'); }
    // Local loopback: two peer connections in this page, no STUN/TURN, no network beyond host candidates.
    var a = new RTCPeerConnection({ iceServers: [] });
    var b = new RTCPeerConnection({ iceServers: [] });
    a.onicecandidate = function (e) { if (e.candidate) b.addIceCandidate(e.candidate).catch(function () {}); };
    b.onicecandidate = function (e) { if (e.candidate) a.addIceCandidate(e.candidate).catch(function () {}); };
    var t0 = performance.now();
    var done = new Promise(function (resolve, reject) {
      b.ondatachannel = function (ev) { ev.channel.onmessage = function (m) { m.data === 'xr' ? resolve() : reject(new Error('bad payload')); }; };
      var ch = a.createDataChannel('probe');
      ch.onopen = function () { ch.send('xr'); };
    });
    return withTimeout(a.createOffer().then(function (o) { return a.setLocalDescription(o); })
      .then(function () { return b.setRemoteDescription(a.localDescription); })
      .then(function () { return b.createAnswer(); })
      .then(function (ans) { return b.setLocalDescription(ans); })
      .then(function () { return a.setRemoteDescription(b.localDescription); })
      .then(function () { return done; }), 8000, 'rtc')
      .then(function () { set(g, 'Loopback DataChannel (DTLS)', 'PASS', Math.round(performance.now() - t0) + ' ms'); })
      .catch(function (e) { set(g, 'Loopback DataChannel (DTLS)', 'FAIL', e.message); })
      .then(function () { a.close(); b.close(); });
  }

  function testXrAndInput() {
    var g = 'XR / Eingabe';
    set(g, 'Gamepad API', ('getGamepads' in navigator) ? 'PASS' : 'UNSUPPORTED', 'presence only (controllers)');
    var SR = window.SpeechRecognition || window.webkitSpeechRecognition;
    set(g, 'Web Speech Recognition', SR ? 'PASS' : 'UNSUPPORTED', SR ? 'API present; press "Spracheingabe testen"' : 'missing - use OS dictation / keyboard mic');
    set(g, 'Clipboard API', (navigator.clipboard && navigator.clipboard.writeText) ? 'PASS' : 'UNSUPPORTED', '');
    set(g, 'Screen Wake Lock', ('wakeLock' in navigator) ? 'PASS' : 'UNSUPPORTED', '');
    set(g, 'Page Visibility', ('visibilityState' in document) ? 'PASS' : 'UNSUPPORTED', 'state=' + document.visibilityState);
    if (navigator.xr && navigator.xr.isSessionSupported) {
      return Promise.all(['immersive-ar', 'immersive-vr'].map(function (m) {
        return navigator.xr.isSessionSupported(m).then(function (ok) { set(g, 'WebXR ' + m, ok ? 'PASS' : 'UNSUPPORTED', ''); })
          .catch(function (e) { set(g, 'WebXR ' + m, 'WARN', e.message); });
      }));
    }
    set(g, 'WebXR', window.isSecureContext ? 'UNSUPPORTED' : 'WARN', 'navigator.xr missing');
    return Promise.resolve();
  }

  // ---------------------------------------------------------------- interactive tests (user gesture)
  function micTest() {
    var g = 'Medien';
    if (needsSecure(g, 'Mikrofonzugriff')) return;
    navigator.mediaDevices.getUserMedia({ audio: true }).then(function (stream) {
      var Ctx = window.AudioContext || window.webkitAudioContext;
      var ctx = new Ctx(); var src = ctx.createMediaStreamSource(stream); var an = ctx.createAnalyser();
      src.connect(an); var buf = new Uint8Array(an.fftSize); var peak = 0; var n = 0;
      set(g, 'Mikrofonzugriff', 'PENDING', 'recording level for 3 s - please speak');
      var iv = setInterval(function () {
        an.getByteTimeDomainData(buf);
        for (var i = 0; i < buf.length; i++) { peak = Math.max(peak, Math.abs(buf[i] - 128)); }
        if (++n >= 30) {
          clearInterval(iv); stream.getTracks().forEach(function (t) { t.stop(); }); ctx.close();
          set(g, 'Mikrofonzugriff', peak > 4 ? 'PASS' : 'WARN', 'peak level ' + peak + '/128 (audio is not stored or sent)');
        }
      }, 100);
    }).catch(function (e) { set(g, 'Mikrofonzugriff', 'FAIL', e.name + ': ' + e.message); });
  }

  function camTest() {
    var g = 'Medien';
    if (needsSecure(g, 'Kamerazugriff')) return;
    navigator.mediaDevices.getUserMedia({ video: true }).then(function (stream) {
      var s = stream.getVideoTracks()[0].getSettings();
      stream.getTracks().forEach(function (t) { t.stop(); });
      set(g, 'Kamerazugriff', 'PASS', (s.width || '?') + 'x' + (s.height || '?') + ' @' + (s.frameRate || '?') + 'fps (no frame stored)');
    }).catch(function (e) { set(g, 'Kamerazugriff', 'FAIL', e.name + ': ' + e.message); });
  }

  function notifyTest() {
    var g = 'Benachrichtigungen';
    if (!('Notification' in window)) { set(g, 'Testbenachrichtigung', 'UNSUPPORTED', ''); return; }
    Notification.requestPermission().then(function (p) {
      if (p !== 'granted') { set(g, 'Testbenachrichtigung', 'FAIL', 'permission=' + p); return; }
      var opts = { body: 'Synthetische Testbenachrichtigung', tag: 'xr-probe' };
      var pageNotification = function (swError) {
        try {
          new Notification('XR Probe', opts);
          set(g, 'Testbenachrichtigung', 'PASS', 'page Notification shown' + (swError ? ' (service worker path failed: ' + swError + ')' : '') + ' - verify it appeared in the headset');
        } catch (e) {
          set(g, 'Testbenachrichtigung', 'FAIL', (swError ? 'service worker: ' + swError + '; ' : '') + 'page: ' + e.message);
        }
      };
      if (navigator.serviceWorker && navigator.serviceWorker.controller) {
        navigator.serviceWorker.ready.then(function (r) { return r.showNotification('XR Probe', opts); })
          .then(function () { set(g, 'Testbenachrichtigung', 'PASS', 'service worker notification shown - verify it appeared in the headset'); })
          .catch(function (e) { pageNotification(e.message); });
      } else {
        pageNotification(null);
      }
    });
  }

  function speechTest() {
    var g = 'XR / Eingabe';
    var SR = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!SR) { set(g, 'Spracheingabe (Diktat)', 'UNSUPPORTED', 'Web Speech API missing'); return; }
    var r = new SR(); r.lang = 'de-AT'; r.interimResults = false; r.maxAlternatives = 1;
    set(g, 'Spracheingabe (Diktat)', 'PENDING', 'listening - say "Test eins zwei drei"');
    r.onresult = function (e) { var txt = e.results[0][0].transcript; set(g, 'Spracheingabe (Diktat)', 'PASS', 'recognised ' + txt.split(/\s+/).length + ' words (text not stored)'); };
    r.onerror = function (e) { set(g, 'Spracheingabe (Diktat)', 'FAIL', e.error + ' (note: Chromium speech recognition may use a cloud service)'); };
    try { r.start(); } catch (e) { set(g, 'Spracheingabe (Diktat)', 'FAIL', e.message); }
  }

  function runAll() {
    return testEnvironment()
      .then(testJavaScript)
      .then(testWebSocket)
      .then(testStorage)
      .then(testServiceWorker)
      .then(testNotificationsPassive)
      .then(testMedia)
      .then(testWebRTC)
      .then(testXrAndInput)
      .then(function () { window.__xrProbeDone = true; document.body.setAttribute('data-done', '1'); toast('Automatische Tests abgeschlossen'); })
      .catch(function (e) { set('Probe', 'Interner Fehler', 'FAIL', e && e.stack || e); window.__xrProbeDone = true; });
  }

  window.addEventListener('beforeinstallprompt', function (e) {
    e.preventDefault(); deferredInstall = e; $('btnInstall').disabled = false;
    set('PWA', 'Installierbarkeit', 'PASS', 'beforeinstallprompt received');
  });
  window.addEventListener('appinstalled', function () { set('PWA', 'Installation', 'PASS', 'appinstalled event'); });

  $('btnRun').addEventListener('click', runAll);
  $('btnMic').addEventListener('click', micTest);
  $('btnCam').addEventListener('click', camTest);
  $('btnNotify').addEventListener('click', notifyTest);
  $('btnSpeech').addEventListener('click', speechTest);
  $('btnInstall').addEventListener('click', function () {
    if (!deferredInstall) return;
    deferredInstall.prompt();
    deferredInstall.userChoice.then(function (c) { set('PWA', 'Installation', c.outcome === 'accepted' ? 'PASS' : 'WARN', 'user choice: ' + c.outcome); });
  });
  $('btnCopy').addEventListener('click', function () {
    var txt = JSON.stringify(report(), null, 2);
    (navigator.clipboard ? navigator.clipboard.writeText(txt) : Promise.reject(new Error('no clipboard')))
      .then(function () { toast('JSON kopiert'); }).catch(function () { toast('Kopieren nicht moeglich - JSON unten markieren'); });
  });
  $('btnSend').addEventListener('click', function () {
    fetch('report', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(report()) })
      .then(function (r) { toast(r.ok ? 'Bericht an PC gesendet' : 'Senden fehlgeschlagen: HTTP ' + r.status); })
      .catch(function (e) { toast('Senden fehlgeschlagen: ' + e.message); });
  });

  $('ctx').textContent = (window.isSecureContext ? 'secure context' : 'NOT a secure context') + ' - ' + location.origin;
  window.__xrProbe = { run: runAll, report: report };
  runAll();
})();
