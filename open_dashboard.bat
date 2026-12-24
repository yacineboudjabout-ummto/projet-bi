@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem ============================================================================
rem  Projet BI 04 - Groupe 4 - UMMTO 2026/2027
rem  Ouvre le tableau de bord dans le navigateur par défaut :
rem  1. l'application web Next.js (nextjs-dashboard), si Node.js est installé ;
rem  2. sinon, ou si elle ne démarre pas, la version HTML de secours (aucun serveur, hors ligne).
rem  Usage : open_dashboard.bat [--html]     --html : ouvrir directement la version de secours
rem ============================================================================
chcp 65001 >nul
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "ECHEC="
if /i "%~1"=="--html" goto secours

set "LANCEUR=%ROOT%\nextjs-dashboard\scripts\ouvrir.mjs"
if not exist "%LANCEUR%" goto secours
where node >nul 2>&1
if errorlevel 1 (
    echo Node.js n'est pas installé : ouverture de la version HTML de secours.
    goto secours
)
node "%LANCEUR%"
if not errorlevel 1 exit /b 0
set "ECHEC=1"
echo.
echo L'application web n'a pas démarré : ouverture de la version HTML de secours.

:secours
if not exist "%ROOT%\dashboard\index.html" (
    echo [ERREUR] Tableau de bord introuvable : "%ROOT%\dashboard\index.html"
    pause
    exit /b 1
)
start "" "%ROOT%\dashboard\index.html"
if defined ECHEC pause
exit /b 0
