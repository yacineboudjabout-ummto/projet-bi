@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem ============================================================================
rem  Projet BI 04 - Groupe 4 - UMMTO 2026/2027
rem  Étape 3 : requêtes Q1 à Q5, KPI et contrôles automatiques des 4 bases.
rem  Usage : run_controls.bat [instance] [--no-pause]
rem  À lancer après run_etl_ssis.bat --twice (la reproductibilité compare deux lots).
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

"%SQLCMD%" -S "%SERVEUR%" -E %OPT_C% -f 65001 -b -W -s "|" -v RootDir="%ROOT%" -i "%ROOT%\sql\06_run_after_ssis_sqlcmd.sql"
if errorlevel 1 (
    echo.
    echo [ERREUR] Au moins un contrôle a échoué, ou l'ETL n'a pas encore été exécuté deux fois.
    goto echec
)
echo.
echo [OK] Tous les contrôles sont conformes : voir le tableau récapitulatif ci-dessus.
goto fin

:echec
if "%PAUSE_FIN%"=="1" pause
exit /b 1

:fin
if "%PAUSE_FIN%"=="1" pause
exit /b 0
