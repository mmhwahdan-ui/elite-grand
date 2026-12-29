@echo off
chcp 65001 >nul
title جسر جروبات واتساب - إيليت هوم كير للتمريض المنزلي (مستقل)
cd /d "%~dp0whatsapp_bridge"
if not exist "node_modules" (
  echo 📦 جاري تثبيت مكتبات جسر واتساب إيليت هوم كير لأول مرة...
  call npm install --omit=dev
)
echo 🚀 جاري تشغيل جسر جروبات واتساب إيليت هوم كير (منفصل تماماً عن أي نظام آخر)...
node server.js
pause
