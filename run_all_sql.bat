@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem ============================================================================
rem  Projet BI 04 - Groupe 4 - UMMTO 2026/2027
rem  Étape 1 : construit les 4 bases BI04_Urbain_OLTP, _ODS, _STG et _DWH.
rem  Usage : run_all_sql.bat [instance] [--no-pause]
rem    run_all_sql.bat                  instance localhost
rem    run_all_sql.bat .\SQLEXPRESS     instance nommée
rem ============================================================================
chcp 65001 >nul
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "SERVEUR=localhost"
set "PAUSE_FIN=1"
:args
if "%~1"=="" goto args_ok
if /i "%~1"=="--no-pause" (set "PAUSE_FIN=0") else set "SERVEUR=%~1"
shift /1
goto args
:args_ok

rem --- sqlcmd : PATH, puis dossiers d'installation standard
set "SQLCMD="
for /f "delims=" %%P in ('where sqlcmd 2^>nul') do if not defined SQLCMD set "SQLCMD=%%P"
if not defined SQLCMD for %%V in (180 170 130) do if not defined SQLCMD if exist "%ProgramFiles%\Microsoft SQL Server\Client SDK\ODBC\%%V\Tools\Binn\SQLCMD.EXE" set "SQLCMD=%ProgramFiles%\Microsoft SQL Server\Client SDK\ODBC\%%V\Tools\Binn\SQLCMD.EXE"
if not defined SQLCMD (
    echo [ERREUR] sqlcmd est introuvable. Installer "Microsoft Command Line Utilities for SQL Server", ou SQL Server.
    goto echec
)

rem --- Connexion : -C accepte le certificat local ; repli sans -C pour les anciennes versions
echo Connexion à l'instance %SERVEUR%...
set "OPT_C=-C"
"%SQLCMD%" -S "%SERVEUR%" -E -C -b -l 15 -Q "SET NOCOUNT ON;" >nul 2>&1 && goto connecte
set "OPT_C="
"%SQLCMD%" -S "%SERVEUR%" -E -b -l 15 -Q "SET NOCOUNT ON;" >nul 2>&1 && goto connecte
echo [ERREUR] Connexion impossible à l'instance "%SERVEUR%" avec l'authentification Windows :
"%SQLCMD%" -S "%SERVEUR%" -E -C -b -l 15 -Q "SET NOCOUNT ON;"
echo Vérifier que le service SQL Server est démarré, ou indiquer l'instance : %~nx0 .\SQLEXPRESS
goto echec
:connecte

echo Construction des bases (environ 5 secondes)...
"%SQLCMD%" -S "%SERVEUR%" -E %OPT_C% -f 65001 -b -v RootDir="%ROOT%" -i "%ROOT%\sql\00_run_all_sqlcmd.sql"
if errorlevel 1 (
    echo.
    echo [ERREUR] La construction a échoué : voir le message ci-dessus.
    goto echec
)
echo.
echo [OK] Les 4 bases sont construites sur %SERVEUR%.
echo Étape suivante : run_etl_ssis.bat --twice
goto fin

:echec
if "%PAUSE_FIN%"=="1" pause
exit /b 1

:fin
if "%PAUSE_FIN%"=="1" pause
exit /b 0
