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
      copyRecursiveSync(path.join(src, childItemName), path.join(dest, childItemName));
    });
  } else {
    fs.copyFileSync(src, dest);
  }
}

console.log('Copying build/web to docs/ and public/...');
if (fs.existsSync('web/sw.js')) {
  fs.copyFileSync('web/sw.js', 'build/web/sw.js');
  fs.copyFileSync('web/sw.js', 'build/web/flutter_service_worker.js');
}
copyRecursiveSync('build/web', 'docs');
copyRecursiveSync('build/web', 'public');
if (fs.existsSync('web/sw.js')) {
  fs.copyFileSync('web/sw.js', 'docs/sw.js');
  fs.copyFileSync('web/sw.js', 'public/sw.js');
  fs.copyFileSync('web/sw.js', 'docs/flutter_service_worker.js');
  fs.copyFileSync('web/sw.js', 'public/flutter_service_worker.js');
}

if (fs.existsSync('web/index.html')) {
  const rawIndex = fs.readFileSync('web/index.html', 'utf8');
  fs.writeFileSync('build/web/index.html', rawIndex.replace('$FLUTTER_BASE_HREF', '/'), 'utf8');
  fs.writeFileSync('docs/index.html', rawIndex.replace('$FLUTTER_BASE_HREF', '/elite-grand/'), 'utf8');
  fs.writeFileSync('public/index.html', rawIndex.replace('$FLUTTER_BASE_HREF', '/'), 'utf8');
}

if (fs.existsSync('web/register.html')) {
  fs.copyFileSync('web/register.html', 'build/web/register.html');
  fs.copyFileSync('web/register.html', 'docs/register.html');
  fs.copyFileSync('web/register.html', 'public/register.html');
}

console.log('Web deployment files updated successfully!');
