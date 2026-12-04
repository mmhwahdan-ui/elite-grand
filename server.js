const http = require('http');
const https = require('https');
const fs = require('fs');
const path = require('path');

const PORT = process.env.PORT || 8080;
const WEB_DIR = fs.existsSync(path.join(__dirname, 'public'))
  ? path.join(__dirname, 'public')
  : path.join(__dirname, 'build', 'web');
const DATA_FILE = path.join(__dirname, 'data.json');
const FIREBASE_URL = 'https://elite-grand-8a6c3-default-rtdb.firebaseio.com/elite_grand.json';

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript',
  '.json': 'application/json',
  '.css': 'text/css',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.wasm': 'application/wasm',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
};

// Clean any invalid 0.0 or near-zero coordinates (e.g. from GPS errors or Null Island)
function sanitizeCoordinates(item) {
  if (!item || typeof item !== 'object') return item;
  const zeroProps = [
    'lastLatitude', 'lastLongitude', 'lastLocationAccuracy', 'lastLocationUpdate', 'lastLocationSource',
    'lastLoginLatitude', 'lastLoginLongitude', 'lastLoginAccuracy',
    'checkInLatitude', 'checkInLongitude', 'checkInAccuracy', 'checkInAt',
    'checkOutLatitude', 'checkOutLongitude', 'checkOutAccuracy', 'checkOutAt'
  ];
  for (const p of zeroProps) {
    if (item[p] === 0 || item[p] === 0.0 || (typeof item[p] === 'number' && Math.abs(item[p]) < 0.001)) {
      delete item[p];
    }
  }
  return item;
}

// Smart Merge helper function: merges incoming list with server list by unique ID, skipping deleted items
function smartMerge(serverList, incomingList, deletedSet, dateField = 'updatedAt') {
  const map = new Map();

  for (const rawItem of (serverList || [])) {
    const item = sanitizeCoordinates(rawItem);
    if (item && item.id && (!deletedSet || !deletedSet.has(item.id))) {
      map.set(item.id, item);
    }
  }

  for (const rawItem of (incomingList || [])) {
    const item = sanitizeCoordinates(rawItem);
    if (!item || !item.id || (deletedSet && deletedSet.has(item.id))) continue;

    if (!map.has(item.id)) {
      map.set(item.id, item);
    } else {
      const existing = map.get(item.id);
      const incomingTime = new Date(item[dateField] || item.createdAt || item.timestamp || 0).getTime();
      const existingTime = new Date(existing[dateField] || existing.createdAt || existing.timestamp || 0).getTime();

      if (incomingTime >= existingTime) {
        map.set(item.id, sanitizeCoordinates({ ...existing, ...item }));
      }
    }
  }

  return Array.from(map.values());
}

// Push local state to Firebase Cloud 24/7
function pushToFirebase(jsonStr) {
  try {
    const buf = Buffer.from(jsonStr, 'utf8');
    const req = https.request(FIREBASE_URL, {
      method: 'PUT',
      headers: {
        'Content-Type': 'application/json; charset=utf-8',
        'Content-Length': buf.length
      }
    });
    req.on('error', () => {});
    req.write(buf);
    req.end();
  } catch (_) {}
}

// Pull latest changes from Firebase Cloud into local backup file (Read-Only poll; never overwrites Firebase!)
function syncWithFirebase() {
  https.get(FIREBASE_URL, (res) => {
    const chunks = [];
    res.on('data', chunk => chunks.push(chunk));
    res.on('end', () => {
      if (res.statusCode >= 200 && res.statusCode < 300) {
        try {
          const body = Buffer.concat(chunks).toString('utf8');
          if (!body || body === 'null') return;
          const remote = JSON.parse(body);
          fs.readFile(DATA_FILE, 'utf8', (err, localRaw) => {
            let local = {
              clients: [],
              payments: [],
              expenses: [],
              serviceDays: [],
              nurseTransactions: [],
              partnerLoans: [],
              partnerSettlements: [],
              users: [],
              caregivers: [],
              chatMessages: [],
              caseOffers: [],
              managementInstructions: [],
              notifications: [],
              deletedIds: [],
              openingBalances: { bank: 0, wallet: 0, cash: 0 }
            };
            if (!err && localRaw) {
              try { local = JSON.parse(localRaw); } catch (_) {}
            }
            const allDeleted = Array.from(new Set([
              ...(Array.isArray(local.deletedIds) ? local.deletedIds : []),
              ...(Array.isArray(remote.deletedIds) ? remote.deletedIds : [])
            ]));
            const deletedSet = new Set(allDeleted);

            const mergedUsers = smartMerge(local.users, remote.users, deletedSet, 'id')
              .filter(u => u && (!u.caregiverId || !deletedSet.has(u.caregiverId)));

            const merged = {
              lastUpdated: remote.lastUpdated || local.lastUpdated || new Date().toISOString(),
              deletedIds: allDeleted,
              openingBalances: remote.openingBalances || local.openingBalances || { bank: 0, wallet: 0, cash: 0 },
              clients: smartMerge(local.clients, remote.clients, deletedSet, 'updatedAt'),
              payments: smartMerge(local.payments, remote.payments, deletedSet, 'createdAt'),
              expenses: smartMerge(local.expenses, remote.expenses, deletedSet, 'createdAt'),
              serviceDays: smartMerge(local.serviceDays, remote.serviceDays, deletedSet, 'createdAt'),
              nurseTransactions: smartMerge(local.nurseTransactions, remote.nurseTransactions, deletedSet, 'createdAt'),
              partnerLoans: smartMerge(local.partnerLoans, remote.partnerLoans, deletedSet, 'createdAt'),
              partnerSettlements: smartMerge(local.partnerSettlements, remote.partnerSettlements, deletedSet, 'createdAt'),
              users: mergedUsers,
              caregivers: smartMerge(local.caregivers, remote.caregivers, deletedSet, 'updatedAt'),
              chatMessages: smartMerge(local.chatMessages, remote.chatMessages, new Set(), 'timestamp').slice(-300),
              caseOffers: smartMerge(local.caseOffers, remote.caseOffers, deletedSet, 'createdAt'),
              managementInstructions: smartMerge(local.managementInstructions, remote.managementInstructions, new Set(), 'updatedAt'),
              notifications: smartMerge(local.notifications, remote.notifications, new Set(), 'timestamp').slice(0, 150),
            };
            const mergedStr = JSON.stringify(merged, null, 2);
            fs.writeFile(DATA_FILE, mergedStr, 'utf8', () => {});
          });
        } catch (_) {}
      }
    });
  }).on('error', () => {});
}

// Background poll from Firebase every 8 seconds
setInterval(syncWithFirebase, 8000);
syncWithFirebase();

const server = http.createServer((req, res) => {
  // CORS Headers
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Accept, Authorization');

  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    res.end();
    return;
  }

  const urlPath = req.url.split('?')[0];

  // --- Central Cloud Sync API Endpoint with Smart Merge & Tombstones ---
  if (urlPath === '/api/data' || urlPath === '/api/data/') {
    if (req.method === 'GET') {
      fs.readFile(DATA_FILE, 'utf8', (err, data) => {
        if (err) {
          res.writeHead(500, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify({ error: 'Database read error' }));
          return;
        }
        try {
          const parsed = JSON.parse(data);
          const deletedSet = new Set(parsed.deletedIds || []);
          parsed.clients = (parsed.clients || []).filter(c => c && !deletedSet.has(c.id));
          parsed.payments = (parsed.payments || []).filter(p => p && !deletedSet.has(p.id) && !deletedSet.has(p.clientId));
          parsed.expenses = (parsed.expenses || []).filter(e => e && !deletedSet.has(e.id));
          parsed.serviceDays = (parsed.serviceDays || []).filter(d => d && !deletedSet.has(d.id) && !deletedSet.has(d.clientId));
          parsed.nurseTransactions = (parsed.nurseTransactions || []).filter(t => t && !deletedSet.has(t.id));
          parsed.partnerLoans = (parsed.partnerLoans || []).filter(l => l && !deletedSet.has(l.id));
          parsed.partnerSettlements = (parsed.partnerSettlements || []).filter(s => s && !deletedSet.has(s.id));
          parsed.caregivers = (parsed.caregivers || []).filter(c => c && !deletedSet.has(c.id));
          parsed.notifications = parsed.notifications || [];
          if (!parsed.openingBalances) {
            parsed.openingBalances = { bank: 0, wallet: 0, cash: 0 };
          }
          
          res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8' });
          res.end(JSON.stringify(parsed, null, 2));
        } catch (_) {
          res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8' });
          res.end(data);
        }
      });
      return;
    }

    if (req.method === 'PUT' || req.method === 'POST') {
      const chunks = [];
      req.on('data', (chunk) => {
        chunks.push(chunk);
      });
      req.on('end', () => {
        try {
          const body = Buffer.concat(chunks).toString('utf8');
          const incoming = JSON.parse(body);

          fs.readFile(DATA_FILE, 'utf8', (readErr, currentRaw) => {
            let current = {
              clients: [],
              payments: [],
              expenses: [],
              serviceDays: [],
              nurseTransactions: [],
              partnerLoans: [],
              partnerSettlements: [],
              users: [],
              caregivers: [],
              notifications: [],
              deletedIds: [],
              openingBalances: { bank: 0, wallet: 0, cash: 0 }
            };
            if (!readErr && currentRaw) {
              try {
                current = JSON.parse(currentRaw);
              } catch (_) {}
            }

            const allDeletedIds = Array.from(new Set([
              ...(Array.isArray(current.deletedIds) ? current.deletedIds : []),
              ...(Array.isArray(incoming.deletedIds) ? incoming.deletedIds : []),
            ]));
            const deletedSet = new Set(allDeletedIds);

            if (incoming.isFinancialReset) {
              current.payments = [];
              current.expenses = [];
              current.nurseTransactions = [];
              current.partnerLoans = [];
              current.partnerSettlements = [];
              current.serviceDays = [];
              current.openingBalances = { bank: 0, wallet: 0, cash: 0 };
            }

            const mergedClients = smartMerge(current.clients, incoming.clients, deletedSet, 'updatedAt');
            const mergedPayments = incoming.isFinancialReset ? [] : smartMerge(current.payments, incoming.payments, deletedSet, 'createdAt');
            const mergedExpenses = incoming.isFinancialReset ? [] : smartMerge(current.expenses, incoming.expenses, deletedSet, 'createdAt');
            const mergedServiceDays = incoming.isFinancialReset ? [] : smartMerge(current.serviceDays, incoming.serviceDays, deletedSet, 'createdAt');
            const mergedNurseTransactions = incoming.isFinancialReset ? [] : smartMerge(current.nurseTransactions, incoming.nurseTransactions, deletedSet, 'createdAt');
            const mergedPartnerLoans = incoming.isFinancialReset ? [] : smartMerge(current.partnerLoans, incoming.partnerLoans, deletedSet, 'createdAt');
            const mergedPartnerSettlements = incoming.isFinancialReset ? [] : smartMerge(current.partnerSettlements, incoming.partnerSettlements, deletedSet, 'createdAt');
            const mergedUsers = smartMerge(current.users, incoming.users, new Set(), 'id');
            const mergedCaregivers = smartMerge(current.caregivers || [], incoming.caregivers || [], deletedSet, 'updatedAt');
            const mergedChatMessages = smartMerge(current.chatMessages || [], incoming.chatMessages || [], new Set(), 'timestamp').slice(-300);
            const mergedCaseOffers = smartMerge(current.caseOffers || [], incoming.caseOffers || [], deletedSet, 'createdAt');
            const mergedInstructions = smartMerge(current.managementInstructions || [], incoming.managementInstructions || [], new Set(), 'updatedAt');
            const mergedNotifications = smartMerge(current.notifications, incoming.notifications, new Set(), 'timestamp').slice(0, 150);
            const mergedOpeningBalances = incoming.openingBalances || current.openingBalances || { bank: 0, wallet: 0, cash: 0 };

            const mergedData = {
              lastUpdated: new Date().toISOString(),
              deletedIds: allDeletedIds,
              openingBalances: mergedOpeningBalances,
              clients: mergedClients,
              payments: mergedPayments,
              expenses: mergedExpenses,
              serviceDays: mergedServiceDays,
              nurseTransactions: mergedNurseTransactions,
              partnerLoans: mergedPartnerLoans,
              partnerSettlements: mergedPartnerSettlements,
              users: mergedUsers,
              caregivers: mergedCaregivers,
              chatMessages: mergedChatMessages,
              caseOffers: mergedCaseOffers,
              managementInstructions: mergedInstructions,
              notifications: mergedNotifications,
            };

            const jsonString = JSON.stringify(mergedData, null, 2);

            fs.writeFile(DATA_FILE, jsonString, 'utf8', (writeErr) => {
              if (writeErr) {
                res.writeHead(500, { 'Content-Type': 'application/json' });
                res.end(JSON.stringify({ error: 'Database write error' }));
                return;
              }
              pushToFirebase(jsonString);
              res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8' });
              res.end(jsonString);
            });
          });
        } catch (parseErr) {
          res.writeHead(400, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify({ error: 'Invalid JSON format' }));
        }
      });
      return;
    }
  }

  // --- Static Web Files Serving ---
  let reqPath = decodeURI(urlPath);
  if (reqPath.startsWith('/elite-grand')) {
    reqPath = reqPath.replace(/^\/elite-grand/, '');
  }
  if (reqPath === '/' || reqPath === '') {
    reqPath = '/index.html';
  }

  let filePath = path.join(WEB_DIR, reqPath);

  fs.stat(filePath, (err, stats) => {
    if (err || !stats.isFile()) {
      filePath = path.join(WEB_DIR, 'index.html');
    }

    const ext = path.extname(filePath).toLowerCase();
    const contentType = MIME_TYPES[ext] || 'application/octet-stream';

    fs.readFile(filePath, (readErr, content) => {
      if (readErr) {
        res.writeHead(500);
        res.end('Server Error');
        return;
      }
      res.writeHead(200, {
        'Content-Type': contentType,
        'Cache-Control': 'no-cache, no-store, must-revalidate',
        'Pragma': 'no-cache',
        'Expires': '0',
      });
      res.end(content);
    });
  });
});

server.listen(PORT, () => {
  console.log(`Elite Grand Server & Firebase Cloud Sync running at http://localhost:${PORT}`);
});
