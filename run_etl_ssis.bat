@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem ============================================================================
rem  Projet BI 04 - Groupe 4 - UMMTO 2026/2027
rem  Étape 2 : exécute Pkg_00_Master (OLTP + CSV vers ODS, STG puis DWH) avec DTExec.
rem  Usage : run_etl_ssis.bat [instance] [--twice] [--no-pause]
rem    --twice   exécute deux lots de suite pour vérifier la reproductibilité
rem  DTExec doit être de version 17.0 (SQL Server 2025, composant Integration Services).
rem ============================================================================
chcp 65001 >nul
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "SERVEUR=localhost"
set "PAUSE_FIN=1"
set "NB=1"
:args
if "%~1"=="" goto args_ok
if /i "%~1"=="--no-pause" (set "PAUSE_FIN=0") else if /i "%~1"=="--twice" (set "NB=2") else set "SERVEUR=%~1"
shift /1
goto args
:args_ok

set "ISPAC=%ROOT%\ssis\deploy\BI04_Urbain_SSIS.ispac"
set "CSV=%ROOT%\data\raw\releves_ponctualite_externes.csv"
if not exist "%ISPAC%" (echo [ERREUR] Projet SSIS compilé introuvable : "%ISPAC%" & goto echec)
if not exist "%CSV%"   (echo [ERREUR] Fichier CSV introuvable : "%CSV%" & goto echec)

rem --- dtexec : version 170 du PATH, puis dossiers standard, registre, et enfin tout dtexec du PATH
set "DTEXEC="
for /f "delims=" %%P in ('where dtexec 2^>nul ^| findstr /i "\\170\\" ^| findstr /v /i "(x86)"') do if not defined DTEXEC set "DTEXEC=%%P"
for %%V in (170 160 150) do if not defined DTEXEC if exist "%ProgramFiles%\Microsoft SQL Server\%%V\DTS\Binn\dtexec.exe" set "DTEXEC=%ProgramFiles%\Microsoft SQL Server\%%V\DTS\Binn\dtexec.exe"
if not defined DTEXEC for /f "tokens=2,*" %%A in ('reg query "HKLM\SOFTWARE\Microsoft\Microsoft SQL Server\170\SSIS\Setup\DTSPath" /ve 2^>nul ^| findstr REG_SZ') do if exist "%%BBinn\dtexec.exe" set "DTEXEC=%%BBinn\dtexec.exe"
for /f "delims=" %%P in ('where dtexec 2^>nul') do if not defined DTEXEC set "DTEXEC=%%P"
if not defined DTEXEC (
    echo [ERREUR] dtexec est introuvable : installer le composant Integration Services de SQL Server 2025,
    echo          ou exécuter Pkg_00_Master.dtsx dans Visual Studio 2022.
    goto echec
)
rem --- Vérification rapide du serveur et des bases (si sqlcmd est disponible)
where sqlcmd >nul 2>&1 && (
    sqlcmd -S "%SERVEUR%" -E -C -b -l 15 -Q "SET NOCOUNT ON; IF DB_ID('BI04_Urbain_STG') IS NULL THROW 50000, 'Base BI04_Urbain_STG absente : lancer run_all_sql.bat', 1;" || (
        echo [ERREUR] Instance "%SERVEUR%" inaccessible, ou bases non construites : voir le message ci-dessus.
        goto echec
    )
)
echo Moteur SSIS : "%DTEXEC%"
echo Instance    : %SERVEUR%
echo Fichier CSV : "%CSV%"

set "LOT=0"
:lot
set /a LOT+=1
echo.
echo --- Exécution %LOT% sur %NB% ---
"%DTEXEC%" /Project "%ISPAC%" /Package "Pkg_00_Master.dtsx" /Set "\Package.Variables[$Project::ServeurSQL]";"\"%SERVEUR%\"" /Set "\Package.Variables[$Project::CheminCSV]";"\"%CSV%\"" /Reporting E
if errorlevel 1 (
    echo.
    echo [ERREUR] Le package a échoué : voir le message ci-dessus et la table BI04_Urbain_STG.etl.ErreurLog.
    goto echec
)
if %LOT% lss %NB% goto lot
echo.
echo [OK] Chargement terminé : %NB% lot(s) exécuté(s).
echo Étape suivante : run_controls.bat
goto fin

:echec
if "%PAUSE_FIN%"=="1" pause
exit /b 1

:fin
if "%PAUSE_FIN%"=="1" pause
exit /b 0
