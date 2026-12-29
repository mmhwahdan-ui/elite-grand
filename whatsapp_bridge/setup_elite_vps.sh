#!/usr/bin/env bash
set -euo pipefail

echo "============================================================"
echo "🩺 تجهيز سيرفر جسر واتساب مستقل 24/7 — إيليت هوم كير للتمريض"
echo "   (منفصل تماماً عن أي مشروع أو شركة أخرى)"
echo "============================================================"

sudo timedatectl set-timezone Africa/Cairo || true

if ! command -v node >/dev/null 2>&1 || [ "$(node -v | sed 's/v//' | cut -d. -f1)" -lt 20 ]; then
  echo "🟢 تثبيت Node.js 22 LTS..."
  curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y nodejs
fi

if ! command -v pm2 >/dev/null 2>&1; then
  echo "🔒 تثبيت PM2 للتشغيل الدائم 24/7..."
  sudo npm install -g pm2
fi

APP_DIR="/opt/elite_grand_wa_bridge"
sudo mkdir -p "$APP_DIR"
sudo chown -R "$USER:$USER" "$APP_DIR"
cp -r ./* "$APP_DIR/"
cd "$APP_DIR"
npm install --omit=dev

pm2 delete elite-grand-wa >/dev/null 2>&1 || true
TZ=Africa/Cairo pm2 start server.js --name elite-grand-wa --max-memory-restart 350M --time
pm2 save

echo "✅ تم تشغيل جسر واتساب إيليت هوم كير المستقل 24/7 بنجاح!"
pm2 status
