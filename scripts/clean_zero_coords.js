const fs = require('fs');
const path = require('path');
const https = require('https');

const FIREBASE_URL = 'https://elite-grand-8a6c3-default-rtdb.firebaseio.com/elite_grand.json';
const filePath = path.join(__dirname, '..', 'data.json');

function sanitizeObject(obj) {
  if (!obj || typeof obj !== 'object') return;
  const zeroProps = [
    'lastLatitude', 'lastLongitude', 'lastLocationAccuracy', 'lastLocationUpdate', 'lastLocationSource',
    'lastLoginLatitude', 'lastLoginLongitude', 'lastLoginAccuracy',
    'checkInLatitude', 'checkInLongitude', 'checkInAccuracy', 'checkInAt',
    'checkOutLatitude', 'checkOutLongitude', 'checkOutAccuracy', 'checkOutAt'
  ];
  for (const p of zeroProps) {
    if (obj[p] === 0 || obj[p] === 0.0 || (typeof obj[p] === 'number' && Math.abs(obj[p]) < 0.001)) {
      delete obj[p];
    }
  }
}

// 1. Fetch from Firebase first
https.get(FIREBASE_URL, (res) => {
  let chunks = [];
  res.on('data', d => chunks.push(d));
  res.on('end', () => {
    let remoteData = {};
    try {
      remoteData = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    } catch (e) {
      console.error('Failed to parse Firebase data:', e);
    }

    // Clean remote data
    if (Array.isArray(remoteData.caregivers)) {
      remoteData.caregivers.forEach(sanitizeObject);
    }
    if (Array.isArray(remoteData.serviceDays)) {
      remoteData.serviceDays.forEach(sanitizeObject);
    }

    // Also clean local data.json
    let localData = remoteData;
    if (fs.existsSync(filePath)) {
      try {
        localData = JSON.parse(fs.readFileSync(filePath, 'utf8'));
        if (Array.isArray(localData.caregivers)) {
          localData.caregivers.forEach(sanitizeObject);
        }
        if (Array.isArray(localData.serviceDays)) {
          localData.serviceDays.forEach(sanitizeObject);
        }
      } catch (e) {}
    }

    // Combine / update local
    fs.writeFileSync(filePath, JSON.stringify(localData, null, 2), 'utf8');
    console.log('Saved sanitized data.json locally.');

    // Push cleaned data to Firebase
    const payload = Buffer.from(JSON.stringify(remoteData, null, 2), 'utf8');
    const req = https.request(FIREBASE_URL, {
      method: 'PUT',
      headers: {
        'Content-Type': 'application/json; charset=utf-8',
        'Content-Length': payload.length
      }
    }, (putRes) => {
      console.log('Firebase PUT response status:', putRes.statusCode);
      putRes.on('data', () => {});
      putRes.on('end', () => {
        console.log('Firebase cloud successfully sanitized and cleaned of all 0.0 coordinates!');
      });
    });

    req.on('error', (err) => {
      console.error('Error uploading to Firebase:', err);
    });

    req.write(payload);
    req.end();
  });
}).on('error', (err) => {
  console.error('Error fetching from Firebase:', err);
});
