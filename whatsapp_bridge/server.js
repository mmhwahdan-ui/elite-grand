'use strict';

const fs = require('fs');
const path = require('path');
const http = require('http');
const https = require('https');
const dns = require('dns');
const crypto = require('crypto');
const QRCode = require('qrcode');
const pino = require('pino');
const baileys = require('@whiskeysockets/baileys');

// Prefer IPv4 on Windows so Firebase/WhatsApp connections never stall on broken IPv6 routes
if (typeof dns.setDefaultResultOrder === 'function') {
  dns.setDefaultResultOrder('ipv4first');
}

const makeWASocket = baileys.default || baileys.makeWASocket;
const {
  useMultiFileAuthState,
  makeCacheableSignalKeyStore,
  DisconnectReason,
  fetchLatestBaileysVersion,
  fetchLatestWaWebVersion,
  downloadMediaMessage
} = baileys;

const logger = pino({ level: 'silent' });

// ============================================================================
// Elite Grand Home Care — Standalone WhatsApp Groups Bridge (100% Isolated!)
// - Dedicated Firebase DB: elite-grand-nursing-default-rtdb.firebaseio.com
// - Allowed management users ONLY: wahdan, shimaa, zezo
// - Strict Whitelist: ONLY WhatsApp groups explicitly added inside Elite Grand
// ============================================================================

const PORT = Number(process.env.ELITE_WA_PORT || 8096);
const FIREBASE_DB_BASE =
  process.env.ELITE_FIREBASE_BASE ||
  'https://elite-grand-nursing-default-rtdb.firebaseio.com/elite_grand';
const FIREBASE_API_KEY =
  process.env.ELITE_FIREBASE_API_KEY ||
  'AIzaSyDY45ivuH8KAnsozvdJhjkGqVYqDMJTTXU';

const ALLOWED_USERS = {
  wahdan: { id: 'usr_wahdan', username: 'wahdan', displayName: 'أ/ وهدان', role: 'المدير العام' },
  shimaa: { id: 'usr_shimaa', username: 'shimaa', displayName: 'أ/ شيماء', role: 'مديرة المتابعة' },
  zezo: { id: 'usr_zezo', username: 'zezo', displayName: 'أ/ زيزو', role: 'المدير المالي' }
};

const SESSIONS_ROOT = path.join(__dirname, 'sessions');
const MEDIA_DIR = path.join(__dirname, 'media');
const SENT_IDS_FILE = path.join(__dirname, 'sent_ids.json');

for (const dir of [SESSIONS_ROOT, MEDIA_DIR]) {
  if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
}

// ============================================================================
// Firebase Anonymous Auth + Surgical Native HTTPS Helpers (IPv4, 0 undici bugs!)
// ============================================================================
let _idToken = '';
let _refreshToken = '';
let _tokenExpiresAt = 0;

function httpsJsonRequest(urlStr, { method = 'GET', headers = {}, body = null, timeoutMs = 15000 } = {}) {
  return new Promise((resolve, reject) => {
    const u = new URL(urlStr);
    const reqHeaders = { ...headers };
    let payloadBuf = null;
    if (body !== null && body !== undefined) {
      payloadBuf = Buffer.isBuffer(body) ? body : Buffer.from(String(body), 'utf8');
      reqHeaders['Content-Length'] = payloadBuf.length;
    }
    const req = https.request(
      {
        hostname: u.hostname,
        port: u.port || 443,
        path: u.pathname + u.search,
        method,
        headers: reqHeaders,
        family: 4,
        timeout: timeoutMs
      },
      (res) => {
        const chunks = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => {
          resolve({
            status: res.statusCode || 0,
            text: Buffer.concat(chunks).toString('utf8')
          });
        });
      }
    );
    req.on('timeout', () => {
      req.destroy(new Error('HTTPS request timeout'));
    });
    req.on('error', (err) => reject(err));
    if (payloadBuf) req.write(payloadBuf);
    req.end();
  });
}

async function getFirebaseToken(forceRefresh = false) {
  const now = Date.now();
  if (!forceRefresh && _idToken && now < _tokenExpiresAt) {
    return _idToken;
  }

  if (!forceRefresh && _refreshToken) {
    try {
      const res = await httpsJsonRequest(
        `https://securetoken.googleapis.com/v1/token?key=${FIREBASE_API_KEY}`,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
          body: `grant_type=refresh_token&refresh_token=${encodeURIComponent(_refreshToken)}`
        }
      );
      if (res.status >= 200 && res.status < 300) {
        const data = JSON.parse(res.text || '{}');
        if (data.id_token) {
          _idToken = data.id_token;
          if (data.refresh_token) _refreshToken = data.refresh_token;
          const expSec = Number(data.expires_in || 3600);
          _tokenExpiresAt = Date.now() + Math.max(60, expSec - 300) * 1000;
          return _idToken;
        }
      }
    } catch (_) {}
  }

  const res = await httpsJsonRequest(
    `https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${FIREBASE_API_KEY}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ returnSecureToken: true })
    }
  );
  if (res.status < 200 || res.status >= 300) {
    throw new Error(`Firebase Anonymous Auth failed: HTTP ${res.status}`);
  }
  const data = JSON.parse(res.text || '{}');
  _idToken = data.idToken || '';
  _refreshToken = data.refreshToken || '';
  const expSec = Number(data.expiresIn || 3600);
  _tokenExpiresAt = Date.now() + Math.max(60, expSec - 300) * 1000;
  return _idToken;
}

async function fbRequest(subPath, method = 'GET', bodyObj = undefined) {
  const cleanSub = String(subPath || '').replace(/^\/+/, '');
  const doReq = async (forceAuth) => {
    const tok = await getFirebaseToken(forceAuth);
    const url = `${FIREBASE_DB_BASE}/${cleanSub}.json?auth=${encodeURIComponent(tok)}`;
    const headers = { Accept: 'application/json' };
    let body = null;
    if (bodyObj !== undefined) {
      headers['Content-Type'] = 'application/json; charset=utf-8';
      body = JSON.stringify(bodyObj);
    }
    return httpsJsonRequest(url, { method, headers, body, timeoutMs: 15000 });
  };

  let lastErr = null;
  for (let attempt = 1; attempt <= 2; attempt++) {
    try {
      let res = await doReq(false);
      if (res.status === 401 || res.status === 403) {
        res = await doReq(true);
      }
      if (res.status < 200 || res.status >= 300) {
        throw new Error(`Firebase ${method} ${cleanSub} failed (${res.status}): ${(res.text || '').slice(0, 120)}`);
      }
      const txt = res.text || '';
      if (!txt || txt === 'null') return null;
      try {
        return JSON.parse(txt);
      } catch (_) {
        return txt;
      }
    } catch (err) {
      lastErr = err;
      if (attempt < 2) await new Promise(r => setTimeout(r, 600));
    }
  }
  throw lastErr;
}

// ============================================================================
// Utilities
// ============================================================================
function normalizePhoneDigits(raw) {
  if (!raw) return '';
  let str = String(raw).trim().split('@')[0].split(':')[0];
  let digits = str.replace(/\D+/g, '');
  if (!digits) return '';
  if (digits.startsWith('00')) digits = digits.slice(2);
  if (digits.length === 11 && /^01[0125]/.test(digits)) digits = '20' + digits.slice(1);
  else if (digits.length === 10 && /^1[0125]/.test(digits)) digits = '20' + digits;
  return digits;
}

function phonesMatch(a, b) {
  const na = normalizePhoneDigits(a);
  const nb = normalizePhoneDigits(b);
  if (!na || !nb) return false;
  if (na === nb) return true;
  return na.length >= 10 && nb.length >= 10 && na.slice(-10) === nb.slice(-10);
}

function unwrapMessageContent(message) {
  if (!message || typeof message !== 'object') return null;
  let m = message;
  for (let i = 0; i < 6; i++) {
    if (m.ephemeralMessage?.message) { m = m.ephemeralMessage.message; continue; }
    if (m.viewOnceMessage?.message) { m = m.viewOnceMessage.message; continue; }
    if (m.viewOnceMessageV2?.message) { m = m.viewOnceMessageV2.message; continue; }
    if (m.viewOnceMessageV2Extension?.message) { m = m.viewOnceMessageV2Extension.message; continue; }
    if (m.documentWithCaptionMessage?.message) { m = m.documentWithCaptionMessage.message; continue; }
    if (m.editedMessage?.message) { m = m.editedMessage.message; continue; }
    break;
  }
  return m;
}

function normArray(v) {
  if (Array.isArray(v)) return v.filter(Boolean);
  if (v && typeof v === 'object') return Object.values(v).filter(Boolean);
  return [];
}

// ============================================================================
// Elite Grand Multi-Session WhatsApp Groups Bridge
// ============================================================================
class EliteGrandWhatsAppBridge {
  constructor() {
    this.bootTimeMs = Date.now();
    this.sessions = new Map(); // username ('wahdan'|'shimaa'|'zezo') -> session state
    this.availableGroups = new Map(); // groupJid -> { jid, subject, size, ownerUserId, updatedAt }
    this.linkedRooms = []; // cached from Firebase whatsappBridge/groupRooms
    this.globalLidToPhone = new Map();
    this.sentMessagesCache = new Map();
    this.processedWaIds = new Set();
    this.handledCommandIds = new Set();
    this.sentChatMsgIds = new Set();
    this.cachedWaVersion = null;
    this._pollInFlight = false;
    this._pollTimer = null;
    this._hbTimer = null;
    this._loadSentIds();
  }

  _loadSentIds() {
    try {
      if (fs.existsSync(SENT_IDS_FILE)) {
        const parsed = JSON.parse(fs.readFileSync(SENT_IDS_FILE, 'utf8'));
        for (const id of (parsed.processedWaIds || []).slice(-1000)) this.processedWaIds.add(String(id));
        for (const id of (parsed.sentChatMsgIds || []).slice(-1000)) this.sentChatMsgIds.add(String(id));
      }
    } catch (_) {}
  }

  _saveSentIds() {
    try {
      fs.writeFileSync(
        SENT_IDS_FILE,
        JSON.stringify({
          processedWaIds: Array.from(this.processedWaIds).slice(-1000),
          sentChatMsgIds: Array.from(this.sentChatMsgIds).slice(-1000)
        }),
        'utf8'
      );
    } catch (_) {}
  }

  async _getWaVersion() {
    if (this.cachedWaVersion) return this.cachedWaVersion;
    try {
      if (typeof fetchLatestWaWebVersion === 'function') {
        const { version } = await fetchLatestWaWebVersion();
        if (Array.isArray(version) && version.length === 3) {
          this.cachedWaVersion = version;
          return version;
        }
      }
    } catch (_) {}
    try {
      const { version } = await fetchLatestBaileysVersion();
      this.cachedWaVersion = version;
      return version;
    } catch (_) {
      return [2, 3000, 1059545064];
    }
  }

  _getSession(username) {
    const key = String(username || '').toLowerCase().trim();
    if (!ALLOWED_USERS[key]) {
      throw new Error(`المستخدم غير مصرح له بربط واتساب الإدارة: ${username}`);
    }
    let sess = this.sessions.get(key);
    if (!sess) {
      sess = {
        userId: key,
        displayName: ALLOWED_USERS[key].displayName,
        status: 'disconnected', // 'disconnected' | 'connecting' | 'qr' | 'connected'
        phone: '',
        qrDataUrl: '',
        lastError: '',
        updatedAt: Date.now(),
        sock: null,
        reconnectTimer: null,
        reconnectAttempts: 0,
        lidToPhone: new Map()
      };
      this.sessions.set(key, sess);
    }
    return sess;
  }

  _pickConnectedSession(preferredUsers = []) {
    for (const u of preferredUsers) {
      const key = String(u || '').toLowerCase().trim();
      const s = this.sessions.get(key);
      if (s && s.status === 'connected' && s.sock) return s;
    }
    for (const s of this.sessions.values()) {
      if (s && s.status === 'connected' && s.sock) return s;
    }
    return null;
  }

  getPublicSessionsMap() {
    const out = {};
    for (const key of Object.keys(ALLOWED_USERS)) {
      const s = this.sessions.get(key);
      out[key] = {
        userId: key,
        displayName: ALLOWED_USERS[key].displayName,
        status: s?.status || 'disconnected',
        phone: s?.phone || '',
        qrDataUrl: s?.status === 'qr' ? (s?.qrDataUrl || '') : '',
        lastError: s?.lastError || '',
        updatedAt: s?.updatedAt || Date.now()
      };
    }
    return out;
  }

  async publishHeartbeat() {
    try {
      await fbRequest('whatsappBridge/bridgeHeartbeatAt', 'PUT', Date.now());
    } catch (err) {
      console.error('[Elite-WA] ⚠️ فشل تحديث نبض السيرفر:', err.message);
    }
  }

  async publishBridgeMeta() {
    try {
      await fbRequest('whatsappBridge', 'PATCH', {
        bridgeHeartbeatAt: Date.now(),
        whitelistOnly: true,
        company: 'elite_grand_nursing',
        sessions: this.getPublicSessionsMap(),
        availableGroups: Array.from(this.availableGroups.values()).sort((a, b) =>
          String(a.subject || '').localeCompare(String(b.subject || ''), 'ar')
        )
      });
    } catch (err) {
      console.error('[Elite-WA] ⚠️ فشل نشر حالة الجسر:', err.message);
    }
  }

  async init() {
    console.log('============================================================');
    console.log('🩺 جسر جروبات واتساب — إيليت هوم كير للتمريض المنزلي (مستقل 100%)');
    console.log(`☁️  Firebase: ${FIREBASE_DB_BASE}`);
    console.log('👥 المستخدمون المصرح لهم فقط: أ/ وهدان • أ/ شيماء • أ/ زيزو');
    console.log('🔒 سياسة الخصوصية: مزامنة الجروبات المشتركة المختارة فقط (Whitelist)');
    console.log('============================================================');

    // Load existing bridge state & seed already-synced chat message IDs
    try {
      const existingBridge = await fbRequest('whatsappBridge', 'GET');
      if (existingBridge) {
        this.linkedRooms = normArray(existingBridge.groupRooms).filter(r => r.id && r.groupJid);
        for (const g of normArray(existingBridge.availableGroups)) {
          if (g && g.jid) this.availableGroups.set(g.jid, g);
        }
        // Mark old commands before boot as handled
        for (const c of normArray(existingBridge.commands)) {
          if (c && c.id && (c.handledAtMs || Number(c.createdAtMs || 0) < this.bootTimeMs - 15000)) {
            this.handledCommandIds.add(String(c.id));
          }
        }
      }
      const existingMsgs = await fbRequest('chatMessages', 'GET');
      for (const m of normArray(existingMsgs)) {
        if (m?.id) this.sentChatMsgIds.add(String(m.id));
        if (m?.waMessageId) this.processedWaIds.add(String(m.waMessageId));
      }
      console.log(`[Elite-WA] ✅ جاهز | الجروبات المربوطة حالياً: ${this.linkedRooms.length}`);
    } catch (err) {
      console.error('[Elite-WA] ⚠️ تعذر قراءة الحالة الأولية من السحابة:', err.message);
    }

    // Auto-restore any previously paired management sessions
    for (const key of Object.keys(ALLOWED_USERS)) {
      const credsPath = path.join(SESSIONS_ROOT, key, 'creds.json');
      if (fs.existsSync(credsPath)) {
        console.log(`[Elite-WA] 🔄 إعادة الاتصال التلقائي بجلسة: ${ALLOWED_USERS[key].displayName} (${key})`);
        this.connectUser(key).catch(err => {
          console.error(`[Elite-WA] ❌ خطأ استعادة جلسة ${key}:`, err.message);
        });
      }
    }

    await this.publishBridgeMeta();

    // Fast polling loop (2.5s) for commands & linked group list updates
    this._pollTimer = setInterval(() => this.pollCloudCommands(), 2500);
    // Heartbeat every 20s
    this._hbTimer = setInterval(() => this.publishHeartbeat(), 20000);
  }

  async connectUser(username, { force = false } = {}) {
    const key = String(username || '').toLowerCase().trim();
    const sess = this._getSession(key);

    if (sess.reconnectTimer) {
      clearTimeout(sess.reconnectTimer);
      sess.reconnectTimer = null;
    }

    if (sess.status === 'connected' && sess.sock && !force) {
      await this.publishBridgeMeta();
      return sess;
    }

    if (sess.sock) {
      try {
        sess.sock.ev.removeAllListeners();
        sess.sock.end();
      } catch (_) {}
      sess.sock = null;
    }

    const sessionDir = path.join(SESSIONS_ROOT, key);
    if (force && fs.existsSync(sessionDir)) {
      fs.rmSync(sessionDir, { recursive: true, force: true });
    } else if (fs.existsSync(path.join(sessionDir, 'creds.json'))) {
      // If a previous QR scan failed half-way (not registered), wipe stale creds so new QR pairs cleanly!
      try {
        const rawCreds = JSON.parse(fs.readFileSync(path.join(sessionDir, 'creds.json'), 'utf8'));
        if (!rawCreds || (!rawCreds.registered && !rawCreds.me)) {
          fs.rmSync(sessionDir, { recursive: true, force: true });
        }
      } catch (_) {
        fs.rmSync(sessionDir, { recursive: true, force: true });
      }
    }
    if (!fs.existsSync(sessionDir)) {
      fs.mkdirSync(sessionDir, { recursive: true });
    }

    sess.status = 'connecting';
    sess.qrDataUrl = '';
    sess.lastError = '';
    sess.updatedAt = Date.now();
    await this.publishBridgeMeta();

    const { state: authState, saveCreds } = await useMultiFileAuthState(sessionDir);
    const version = await this._getWaVersion();

    const retryMap = new Map();
    const msgRetryCounterCache = {
      get: (k) => retryMap.get(k),
      set: (k, v) => {
        retryMap.set(k, v);
        if (retryMap.size > 500) retryMap.delete(retryMap.keys().next().value);
      },
      del: (k) => retryMap.delete(k),
      flushAll: () => retryMap.clear()
    };

    const sock = makeWASocket({
      version,
      auth: {
        creds: authState.creds,
        keys: typeof makeCacheableSignalKeyStore === 'function'
          ? makeCacheableSignalKeyStore(authState.keys, logger)
          : authState.keys
      },
      logger,
      printQRInTerminal: false,
      browser: ['Elite Grand Home Care', 'Chrome', '128.0.0'],
      connectTimeoutMs: 60000,
      defaultQueryTimeoutMs: 60000,
      keepAliveIntervalMs: 25000,
      syncFullHistory: false,
      markOnlineOnConnect: false,
      generateHighQualityLinkPreview: false,
      msgRetryCounterCache,
      getMessage: async (msgKey) => {
        const kid = msgKey?.id ? String(msgKey.id) : '';
        return kid ? (this.sentMessagesCache.get(kid) || undefined) : undefined;
      }
    });

    sess.sock = sock;

    sock.ev.on('creds.update', async () => {
      try { await saveCreds(); } catch (_) {}
    });

    const recordLid = (c) => {
      if (!c) return;
      const id = String(c.id || '');
      const lid = String(c.lid || '');
      const pnRaw = String(c.phoneNumber || '');
      if (id.endsWith('@lid') && pnRaw) {
        const lk = id.split('@')[0].split(':')[0];
        const pn = normalizePhoneDigits(pnRaw);
        if (lk && pn) { sess.lidToPhone.set(lk, pn); this.globalLidToPhone.set(lk, pn); }
      } else if (lid && (id.endsWith('@s.whatsapp.net') || pnRaw)) {
        const lk = lid.split('@')[0].split(':')[0];
        const pn = normalizePhoneDigits(pnRaw || id);
        if (lk && pn) { sess.lidToPhone.set(lk, pn); this.globalLidToPhone.set(lk, pn); }
      }
    };

    sock.ev.on('contacts.upsert', (list) => (list || []).forEach(recordLid));
    sock.ev.on('contacts.update', (list) => (list || []).forEach(recordLid));
    sock.ev.on('lid-mapping.update', (m) => {
      if (m?.lid && m?.pn) {
        const lk = String(m.lid).split('@')[0].split(':')[0];
        const pn = normalizePhoneDigits(m.pn);
        if (lk && pn) { sess.lidToPhone.set(lk, pn); this.globalLidToPhone.set(lk, pn); }
      }
    });

    sock.ev.on('connection.update', async (update) => {
      if (sess.sock !== sock) return;
      const { connection, lastDisconnect, qr } = update;

      if (qr) {
        try {
          sess.qrDataUrl = await QRCode.toDataURL(qr, {
            width: 300,
            margin: 2,
            color: { dark: '#0a2540', light: '#ffffff' }
          });
          sess.status = 'qr';
          sess.lastError = '';
          sess.updatedAt = Date.now();
          console.log(`[Elite-WA] 📱 كود QR جاهز للمسح — ${sess.displayName} (${key})`);
          await this.publishBridgeMeta();
        } catch (err) {
          sess.lastError = err.message;
        }
      }

      if (connection === 'open') {
        const myPhone = normalizePhoneDigits(sock.user?.id || '');
        const myLid = String(sock.user?.lid || '');
        if (myLid && myPhone) {
          const lk = myLid.split('@')[0].split(':')[0];
          if (lk) { sess.lidToPhone.set(lk, myPhone); this.globalLidToPhone.set(lk, myPhone); }
        }
        sess.status = 'connected';
        sess.phone = myPhone;
        sess.qrDataUrl = '';
        sess.lastError = '';
        sess.reconnectAttempts = 0;
        sess.updatedAt = Date.now();
        console.log(`[Elite-WA] 🟢 متصل بنجاح: ${sess.displayName} (${key}) | الرقم: ${myPhone}`);
        await this.publishBridgeMeta();

        // Auto-fetch WhatsApp groups 2 seconds after connection so the picker is ready immediately
        setTimeout(() => {
          this.fetchUserGroups(key).catch(e =>
            console.warn(`[Elite-WA] تعذر جلب الجروبات تلقائياً (${key}):`, e.message)
          );
        }, 2000);
      }

      if (connection === 'close') {
        const statusCode = lastDisconnect?.error?.output?.statusCode || lastDisconnect?.error?.statusCode || 0;
        const isLoggedOut = statusCode === DisconnectReason.loggedOut || statusCode === 401;
        const isRestartRequired = statusCode === DisconnectReason.restartRequired || statusCode === 515;
        console.log(`[Elite-WA] ⚠️ انقطع الاتصال لـ ${sess.displayName} (${key}) | code=${statusCode}`);

        sess.sock = null;
        sess.qrDataUrl = '';
        sess.updatedAt = Date.now();

        if (isLoggedOut) {
          sess.status = 'disconnected';
          sess.phone = '';
          sess.lastError = 'تم تسجيل الخروج من واتساب — امسح كود QR مرة أخرى.';
          try { fs.rmSync(sessionDir, { recursive: true, force: true }); } catch (_) {}
          await this.publishBridgeMeta();
        } else {
          sess.status = 'connecting';
          sess.lastError = isRestartRequired
            ? 'جاري إتمام الربط الآن...'
            : `جاري إعادة الاتصال التلقائي (${statusCode || '...'})`;
          await this.publishBridgeMeta();
          const delayMs = isRestartRequired
            ? 500
            : Math.min(30000, 2500 * Math.pow(1.5, Math.min(sess.reconnectAttempts, 5)));
          sess.reconnectAttempts += 1;
          sess.reconnectTimer = setTimeout(() => {
            this.connectUser(key).catch(() => {});
          }, delayMs);
        }
      }
    });

    sock.ev.on('messages.upsert', async ({ messages, type }) => {
      if (type !== 'notify' || !Array.isArray(messages)) return;
      for (const msg of messages) {
        try {
          await this._handleIncomingMessage(key, sess, sock, msg);
        } catch (err) {
          console.error(`[Elite-WA] خطأ معالجة رسالة واردة (${key}):`, err.message);
        }
      }
    });

    return sess;
  }

  async disconnectUser(username) {
    const key = String(username || '').toLowerCase().trim();
    const sess = this._getSession(key);
    if (sess.reconnectTimer) {
      clearTimeout(sess.reconnectTimer);
      sess.reconnectTimer = null;
    }
    if (sess.sock) {
      try {
        await Promise.race([
          sess.sock.logout().catch(() => {}),
          new Promise(r => setTimeout(r, 2500))
        ]);
      } catch (_) {}
      try {
        sess.sock.ev.removeAllListeners();
        sess.sock.end();
      } catch (_) {}
      sess.sock = null;
    }
    try {
      const sessionDir = path.join(SESSIONS_ROOT, key);
      if (fs.existsSync(sessionDir)) fs.rmSync(sessionDir, { recursive: true, force: true });
    } catch (_) {}
    sess.status = 'disconnected';
    sess.phone = '';
    sess.qrDataUrl = '';
    sess.lastError = '';
    sess.updatedAt = Date.now();
    console.log(`[Elite-WA] 🔌 تم فصل جلسة ${sess.displayName} (${key})`);
    await this.publishBridgeMeta();
  }

  async fetchUserGroups(preferredUser = '') {
    const sess = this._pickConnectedSession([preferredUser, 'wahdan', 'shimaa', 'zezo']);
    if (!sess || !sess.sock) {
      throw new Error('لا توجد جلسة واتساب متصلة حالياً — اربط رقم وهدان أو شيماء أو زيزو بكود QR أولاً.');
    }
    const groupsObj = await sess.sock.groupFetchAllParticipating();
    const list = [];
    for (const [jid, meta] of Object.entries(groupsObj || {})) {
      if (!jid || !jid.endsWith('@g.us')) continue;
      const item = {
        jid,
        subject: String(meta?.subject || jid).trim(),
        size: Array.isArray(meta?.participants) ? meta.participants.length : Number(meta?.size || 0),
        ownerUserId: sess.userId,
        updatedAt: Date.now()
      };
      this.availableGroups.set(jid, item);
      list.push(item);
    }
    list.sort((a, b) => a.subject.localeCompare(b.subject, 'ar'));
    console.log(`[Elite-WA] 👥 تم جلب ${list.length} جروب واتساب من جلسة ${sess.displayName}`);
    await this.publishBridgeMeta();
    return list;
  }

  async sendTestGroupMessage(groupJid, roomName = '', preferredUser = '') {
    const targetJid = String(groupJid || '').trim();
    if (!targetJid.endsWith('@g.us')) throw new Error('معرف الجروب غير صالح');
    const sess = this._pickConnectedSession([preferredUser, 'wahdan', 'shimaa', 'zezo']);
    if (!sess || !sess.sock) throw new Error('لا توجد جلسة واتساب متصلة لإرسال رسالة الاختبار');

    const text =
      `✅ *اختبار ربط نظام إيليت هوم كير للتمريض المنزلي*\n` +
      `📌 الجروب: *${roomName || targetJid}*\n` +
      `👥 فريق الإدارة: أ/ وهدان • أ/ شيماء • أ/ زيزو\n` +
      `💬 تم ربط هذا الجروب بنجاح مع غرفة محادثة النظام (مستقل تماماً).`;
    const sent = await sess.sock.sendMessage(targetJid, { text });
    if (sent?.key?.id) {
      const sid = String(sent.key.id);
      this.processedWaIds.add(sid);
      if (sent.message) this.sentMessagesCache.set(sid, sent.message);
      this._saveSentIds();
    }
    console.log(`[Elite-WA] ✅ تم إرسال رسالة اختبار إلى الجروب: ${roomName || targetJid}`);
    return { ok: true, waMessageId: sent?.key?.id || '' };
  }

  async sendOutboundToLinkedGroup({ groupJid, text, senderUsername, senderDisplayName, chatMsgId }) {
    const targetJid = String(groupJid || '').trim();
    if (!targetJid.endsWith('@g.us')) return false;
    if (chatMsgId && this.sentChatMsgIds.has(String(chatMsgId))) return true;

    const senderKey = String(senderUsername || '').toLowerCase().trim();
    const ownSess = this.sessions.get(senderKey);
    const hasOwn = ownSess && ownSess.status === 'connected' && ownSess.sock;
    const sess = hasOwn ? ownSess : this._pickConnectedSession(['wahdan', 'shimaa', 'zezo']);
    if (!sess || !sess.sock) {
      console.warn(`[Elite-WA] ⚠️ لا توجد جلسة واتساب متصلة لإرسال الرسالة للجروب (${targetJid})`);
      return false;
    }

    // If sent via a colleague's connected session, clearly sign sender name so the group knows who wrote it
    const bodyText = hasOwn
      ? String(text || '').trim()
      : `*${senderDisplayName || ALLOWED_USERS[senderKey]?.displayName || 'الإدارة'}:*\n${String(text || '').trim()}`;

    const sent = await sess.sock.sendMessage(targetJid, { text: bodyText });
    if (sent?.key?.id) {
      const sid = String(sent.key.id);
      this.processedWaIds.add(sid);
      if (sent.message) this.sentMessagesCache.set(sid, sent.message);
    }
    if (chatMsgId) this.sentChatMsgIds.add(String(chatMsgId));
    this._saveSentIds();
    console.log(`[Elite-WA] 📤 تم إرسال رسالة من (${senderDisplayName || senderKey}) إلى الجروب (${targetJid})`);
    return true;
  }

  async _resolveParticipantPhone(sess, sock, msg) {
    const key = msg?.key || {};
    const candidates = [key.participantAlt, msg.senderPn, key.participant].filter(Boolean);
    for (const c of candidates) {
      const s = String(c);
      if (s.endsWith('@s.whatsapp.net') || /^\+?\d{9,15}$/.test(s)) {
        const n = normalizePhoneDigits(s);
        if (n) return n;
      }
    }
    const rawPart = String(key.participant || '');
    if (rawPart.endsWith('@lid')) {
      const lk = rawPart.split('@')[0].split(':')[0];
      const mapped = sess.lidToPhone.get(lk) || this.globalLidToPhone.get(lk);
      if (mapped) return mapped;
      try {
        const pn = await sock?.signalRepository?.lidMapping?.getPNForLID?.(rawPart);
        if (pn) {
          const norm = normalizePhoneDigits(pn);
          if (norm) {
            sess.lidToPhone.set(lk, norm);
            this.globalLidToPhone.set(lk, norm);
            return norm;
          }
        }
      } catch (_) {}
    }
    return '';
  }

  _matchManagementUserByPhone(phone) {
    if (!phone) return null;
    for (const [key, sess] of this.sessions.entries()) {
      if (sess.phone && phonesMatch(sess.phone, phone)) {
        return ALLOWED_USERS[key];
      }
    }
    return null;
  }

  async _handleIncomingMessage(sessionKey, sess, sock, msg) {
    if (!msg || !msg.message || !msg.key) return;
    const remoteJid = String(msg.key.remoteJid || '');
    // STRICT WHITELIST: ONLY linked shared WhatsApp groups (@g.us) — NEVER private chats, family groups, or Al-Asimah groups!
    if (!remoteJid.endsWith('@g.us')) return;

    const waId = String(msg.key.id || '');
    if (!waId || this.processedWaIds.has(waId)) return;

    const linkedRoom = this.linkedRooms.find(
      r => r && r.groupJid === remoteJid && r.twoWaySync !== false
    );
    if (!linkedRoom) return;

    const content = unwrapMessageContent(msg.message);
    if (!content) return;
    if (content.protocolMessage || content.senderKeyDistributionMessage || content.reactionMessage) {
      return;
    }

    let text = '';
    let mediaNote = '';
    let inlineImageDataUrl = '';

    if (typeof content.conversation === 'string') {
      text = content.conversation;
    } else if (content.extendedTextMessage?.text) {
      text = content.extendedTextMessage.text;
    } else if (content.imageMessage) {
      text = content.imageMessage.caption || '';
      mediaNote = '🖼️ صورة من واتساب';
      try {
        const buf = await downloadMediaMessage(msg, 'buffer', {}, { logger, reuploadRequest: sock.updateMediaMessage });
        if (buf && buf.length > 0 && buf.length <= 450 * 1024) {
          const mime = content.imageMessage.mimetype || 'image/jpeg';
          inlineImageDataUrl = `data:${mime};base64,${buf.toString('base64')}`;
        }
      } catch (_) {}
    } else if (content.documentMessage) {
      text = content.documentMessage.caption || '';
      const fname = content.documentMessage.fileName || 'ملف مرفق';
      mediaNote = `📄 ملف من واتساب: ${fname}`;
    } else if (content.audioMessage) {
      mediaNote = '🎙️ رسالة صوتية من واتساب';
    } else if (content.videoMessage) {
      text = content.videoMessage.caption || '';
      mediaNote = '🎬 فيديو من واتساب';
    } else {
      return;
    }

    text = String(text || '').trim();
    const finalText = text && mediaNote ? `${mediaNote}\n${text}` : (text || mediaNote);
    if (!finalText) return;

    // Reserve immediately to prevent multi-session duplicates when Wahdan + Shimaa + Zezo are all connected in the same group!
    this.processedWaIds.add(waId);
    this._saveSentIds();

    let senderMeta;
    if (msg.key.fromMe) {
      senderMeta = ALLOWED_USERS[sessionKey];
    } else {
      const partPhone = await this._resolveParticipantPhone(sess, sock, msg);
      const matchedMgmt = this._matchManagementUserByPhone(partPhone);
      if (matchedMgmt) {
        senderMeta = matchedMgmt;
      } else {
        const pushLabel = String(msg.pushName || '').trim();
        senderMeta = {
          id: partPhone ? `wa_${partPhone}` : `wa_${crypto.randomBytes(3).toString('hex')}`,
          username: partPhone ? `wa_${partPhone}` : 'wa_member',
          displayName: pushLabel || (partPhone ? `+${partPhone}` : 'عضو بالجروب'),
          role: 'واتساب الجروب'
        };
      }
    }

    const nowIso = new Date().toISOString();
    const newMsg = {
      id: `msg_wag_${Date.now().toString(36)}_${crypto.randomBytes(2).toString('hex')}`,
      senderId: senderMeta.id,
      senderUsername: senderMeta.username,
      senderDisplayName: senderMeta.displayName,
      senderRole: senderMeta.role,
      recipientId: linkedRoom.id,
      recipientName: linkedRoom.name,
      text: finalText,
      tag: 'wa_group',
      relatedClientName: null,
      caseOfferId: null,
      threadId: linkedRoom.groupJid,
      isSupervisorAction: senderMeta.username === 'wahdan',
      timestamp: nowIso,
      isRead: false,
      source: 'whatsapp',
      waMessageId: waId,
      waGroupJid: linkedRoom.groupJid,
      ...(inlineImageDataUrl ? { attachmentDataUrl: inlineImageDataUrl } : {})
    };

    try {
      const currentMsgs = normArray(await fbRequest('chatMessages', 'GET'));
      const dup = currentMsgs.some(m => m && (m.waMessageId === waId || m.id === newMsg.id));
      if (dup) return;

      currentMsgs.push(newMsg);
      const trimmed = currentMsgs.slice(-300);
      await fbRequest('chatMessages', 'PUT', trimmed);
      await fbRequest('lastUpdated', 'PUT', nowIso);
      this.sentChatMsgIds.add(newMsg.id);
      this._saveSentIds();
      console.log(`[Elite-WA] 📥 رسالة جروب [${linkedRoom.name}] من ${senderMeta.displayName}: ${finalText.slice(0, 60)}`);
    } catch (err) {
      console.error('[Elite-WA] ❌ فشل حفظ رسالة الجروب في السحابة:', err.message);
    }
  }

  async pollCloudCommands() {
    if (this._pollInFlight) return;
    this._pollInFlight = true;
    try {
      const bridgeNode = await fbRequest('whatsappBridge', 'GET');
      if (!bridgeNode || typeof bridgeNode !== 'object') return;

      // Keep linked rooms whitelist up-to-date
      this.linkedRooms = normArray(bridgeNode.groupRooms).filter(r => r && r.id && r.groupJid);

      const cmds = normArray(bridgeNode.commands);
      const pending = cmds.filter(c => {
        if (!c || !c.id) return false;
        if (c.handledAtMs || this.handledCommandIds.has(String(c.id))) return false;
        return Number(c.createdAtMs || 0) >= this.bootTimeMs - 120000;
      });

      if (pending.length === 0) return;

      for (const cmd of pending) {
        const cid = String(cmd.id);
        this.handledCommandIds.add(cid);
        let cmdError = '';
        try {
          if (cmd.action === 'connect' || cmd.action === 'reconnect') {
            await this.connectUser(cmd.userId, { force: cmd.action === 'reconnect' });
          } else if (cmd.action === 'disconnect') {
            await this.disconnectUser(cmd.userId);
          } else if (cmd.action === 'fetch_groups') {
            await this.fetchUserGroups(cmd.userId || '');
          } else if (cmd.action === 'test_group' && cmd.groupJid) {
            await this.sendTestGroupMessage(cmd.groupJid, cmd.roomName || '', cmd.userId || '');
          } else if (cmd.action === 'send_group_message' && cmd.groupJid && cmd.text) {
            await this.sendOutboundToLinkedGroup({
              groupJid: cmd.groupJid,
              text: cmd.text,
              senderUsername: cmd.senderUsername || cmd.userId || '',
              senderDisplayName: cmd.senderDisplayName || '',
              chatMsgId: cmd.chatMsgId || ''
            });
          }
        } catch (err) {
          cmdError = err.message;
          console.error(`[Elite-WA] ❌ خطأ تنفيذ أمر (${cmd.action}):`, err.message);
        }

        // Mark command handled in Firebase (keep last 25 commands)
        try {
          const latestCmds = normArray(await fbRequest('whatsappBridge/commands', 'GET'));
          const cutoff = Date.now() - 15 * 60 * 1000;
          const updated = latestCmds
            .filter(x => x && x.id && Number(x.createdAtMs || 0) >= cutoff)
            .map(x =>
              String(x.id) === cid
                ? { ...x, handledAtMs: Date.now(), ...(cmdError ? { error: cmdError } : { ok: true }) }
                : x
            )
            .slice(-25);
          await fbRequest('whatsappBridge/commands', 'PUT', updated);
        } catch (_) {}
      }
    } catch (err) {
      // Quietly handle transient network blips
      if (!String(err.message || '').includes('fetch failed')) {
        console.error('[Elite-WA] ⚠️ خطأ فحص أوامر السحابة:', err.message);
      }
    } finally {
      this._pollInFlight = false;
    }
  }

  stop() {
    if (this._pollTimer) clearInterval(this._pollTimer);
    if (this._hbTimer) clearInterval(this._hbTimer);
    for (const s of this.sessions.values()) {
      if (s.reconnectTimer) clearTimeout(s.reconnectTimer);
      try { s.sock?.end?.(); } catch (_) {}
    }
  }
}

// ============================================================================
// Boot Standalone HTTP Health Server + Bridge
// ============================================================================
const bridge = new EliteGrandWhatsAppBridge();

const server = http.createServer((req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  if (req.url === '/health' || req.url === '/') {
    res.end(
      JSON.stringify({
        ok: true,
        service: 'elite-grand-whatsapp-bridge',
        isolated: true,
        port: PORT,
        sessions: bridge.getPublicSessionsMap(),
        linkedRoomsCount: bridge.linkedRooms.length,
        availableGroupsCount: bridge.availableGroups.size
      })
    );
    return;
  }
  res.statusCode = 404;
  res.end(JSON.stringify({ ok: false, error: 'Not Found' }));
});

server.listen(PORT, '127.0.0.1', () => {
  console.log(`[Elite-WA] 🌐 خادم الفحص المحلي يعمل على http://127.0.0.1:${PORT}/health`);
  bridge.init().catch(err => console.error('[Elite-WA] خطأ التهيئة:', err));
});

process.on('SIGINT', () => {
  bridge.stop();
  server.close(() => process.exit(0));
});
process.on('SIGTERM', () => {
  bridge.stop();
  server.close(() => process.exit(0));
});
