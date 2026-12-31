const fs = require('fs');
const path = require('path');

function copyRecursiveSync(src, dest) {
  const exists = fs.existsSync(src);
  const stats = exists && fs.statSync(src);
  const isDirectory = exists && stats.isDirectory();
  if (isDirectory) {
    if (!fs.existsSync(dest)) {
      fs.mkdirSync(dest, { recursive: true });
    }
    fs.readdirSync(src).forEach((childItemName) => {
      // Skip large debug symbol files (~8.4 MB) that browsers never download in production
      if (childItemName.endsWith('.symbols') || childItemName.endsWith('.map')) {
        return;
      }
      copyRecursiveSync(path.join(src, childItemName), path.join(dest, childItemName));
    });
  } else {
    fs.copyFileSync(src, dest);
  }
}

function removeLegacyDebugFiles(dir) {
  if (!fs.existsSync(dir)) return;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      removeLegacyDebugFiles(full);
    } else if (
      entry.name.endsWith('.symbols') ||
      entry.name.endsWith('.map') ||
      (!fs.existsSync('build/web/main.dart.wasm') && (entry.name === 'main.dart.wasm' || entry.name === 'main.dart.mjs'))
    ) {
      try { fs.unlinkSync(full); } catch (_) {}
    }
  }
}

// Extract currentAppVersion automatically from lib/data/app_guide_data.dart
let appVersion = 'v82';
try {
  const guideSrc = fs.readFileSync('lib/data/app_guide_data.dart', 'utf8');
  const m = guideSrc.match(/currentAppVersion\s*=\s*'([^']+)'/);
  if (m && m[1]) appVersion = m[1];
} catch (_) {}

const buildId = `${appVersion}_${Date.now()}`;
const versionPayload = JSON.stringify(
  {
    version: appVersion,
    buildId,
    updatedAt: new Date().toISOString(),
  },
  null,
  2
);

console.log(`Copying build/web to docs/ and public/ (${buildId})...`);
if (fs.existsSync('web/sw.js')) {
  fs.copyFileSync('web/sw.js', 'build/web/sw.js');
}
copyRecursiveSync('build/web', 'docs');
copyRecursiveSync('build/web', 'public');
removeLegacyDebugFiles('docs');
removeLegacyDebugFiles('public');

// Write app_version.json (uncached manifest checked automatically by every open client for force-updates)
for (const dir of ['build/web', 'docs', 'public']) {
  if (fs.existsSync(dir)) {
    fs.writeFileSync(path.join(dir, 'app_version.json'), versionPayload, 'utf8');
  }
}

if (fs.existsSync('web/sw.js')) {
  fs.copyFileSync('web/sw.js', 'docs/sw.js');
  fs.copyFileSync('web/sw.js', 'public/sw.js');
  // Keep flutter_service_worker.js identical to sw.js ONLY as a safety fallback for older tabs
  // still migrating off Flutter's legacy SW; new flutter_bootstrap.js uses --pwa-strategy=none
  fs.copyFileSync('web/sw.js', 'docs/flutter_service_worker.js');
  fs.copyFileSync('web/sw.js', 'public/flutter_service_worker.js');
}

if (fs.existsSync('web/index.html')) {
  const rawIndex = fs
    .readFileSync('web/index.html', 'utf8')
    .replaceAll('__EG_APP_VERSION__', appVersion)
    .replaceAll('__EG_BUILD_ID__', buildId);
  fs.writeFileSync('build/web/index.html', rawIndex.replace('$FLUTTER_BASE_HREF', '/'), 'utf8');
  fs.writeFileSync('docs/index.html', rawIndex.replace('$FLUTTER_BASE_HREF', '/elite-grand/'), 'utf8');
  fs.writeFileSync('public/index.html', rawIndex.replace('$FLUTTER_BASE_HREF', '/'), 'utf8');
}

if (fs.existsSync('web/register.html')) {
  fs.copyFileSync('web/register.html', 'build/web/register.html');
  fs.copyFileSync('web/register.html', 'docs/register.html');
  fs.copyFileSync('web/register.html', 'public/register.html');
}

console.log(`Web deployment files updated successfully! (${buildId})`);
