@echo off
rem Joins the XNRT data of all your WoW accounts on this PC: raid logs (Raid and History tabs), team names, the
rem lockouts of all your characters. Waits until every game window is closed, then merges. Backups go to
rem private\backups. Rules: tools\sync-accounts.lua.
cd /d "%~dp0"
where node >nul 2>nul || set "PATH=%PATH%;C:\Program Files\nodejs"
where node >nul 2>nul || (
  echo Node.js is not installed on this PC. Install Node.js once - the LTS version, from nodejs.org - then double-click this file again.
  pause
  exit /b 1
)
node tools\sync-accounts.js --wait
pause
