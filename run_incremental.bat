@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem ============================================================================
rem  Projet BI 04 - Groupe 4 - UMMTO 2026/2027
rem  Démonstration facultative : second chargement incrémental des relevés.
rem  Usage : run_incremental.bat [instance] [--tsql] [--no-pause]
rem    Par défaut, exécute deux fois le package SSIS Pkg_04_Incremental.
rem    --tsql    version T-SQL équivalente, sans Integration Services
rem  À lancer en dernier, après run_controls.bat : l'entrepôt passe de 92 à 102 relevés.
rem  Retour à l'état de référence : run_all_sql.bat puis run_etl_ssis.bat --twice.
rem ============================================================================
chcp 65001 >nul
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "SERVEUR=localhost"
set "PAUSE_FIN=1"
set "TSQL=0"
:args
if "%~1"=="" goto args_ok
if /i "%~1"=="--no-pause" (set "PAUSE_FIN=0") else if /i "%~1"=="--tsql" (set "TSQL=1") else set "SERVEUR=%~1"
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
if "%TSQL%"=="1" goto tsql

set "ISPAC=%ROOT%\ssis\deploy\BI04_Urbain_SSIS_Incremental.ispac"
set "CSV=%ROOT%\data\incremental\releves_ponctualite_externes_lot2.csv"
if not exist "%ISPAC%" (echo [ERREUR] Projet SSIS compilé introuvable : "%ISPAC%" & goto echec)
if not exist "%CSV%"   (echo [ERREUR] Fichier CSV introuvable : "%CSV%" & goto echec)
rem --- dtexec : version 170 du PATH, puis dossiers standard, registre, et enfin tout dtexec du PATH
set "DTEXEC="
for /f "delims=" %%P in ('where dtexec 2^>nul ^| findstr /i "\\170\\" ^| findstr /v /i "(x86)"') do if not defined DTEXEC set "DTEXEC=%%P"
for %%V in (170 160 150) do if not defined DTEXEC if exist "%ProgramFiles%\Microsoft SQL Server\%%V\DTS\Binn\dtexec.exe" set "DTEXEC=%ProgramFiles%\Microsoft SQL Server\%%V\DTS\Binn\dtexec.exe"
if not defined DTEXEC for /f "tokens=2,*" %%A in ('reg query "HKLM\SOFTWARE\Microsoft\Microsoft SQL Server\170\SSIS\Setup\DTSPath" /ve 2^>nul ^| findstr REG_SZ') do if exist "%%BBinn\dtexec.exe" set "DTEXEC=%%BBinn\dtexec.exe"
for /f "delims=" %%P in ('where dtexec 2^>nul') do if not defined DTEXEC set "DTEXEC=%%P"
if not defined DTEXEC (
    echo [ERREUR] dtexec est introuvable : installer Integration Services, ou lancer %~nx0 --tsql
    goto echec
)

echo Installation des procédures incrémentales...
"%SQLCMD%" -S "%SERVEUR%" -E %OPT_C% -f 65001 -b -W -s "|" -i "%ROOT%\sql\03_stg\04_incremental.sql"
if errorlevel 1 goto echec_lot

set "LOT=0"
:lot
set /a LOT+=1
echo.
echo --- Pkg_04_Incremental : exécution %LOT% sur 2 ---
"%DTEXEC%" /Project "%ISPAC%" /Package "Pkg_04_Incremental.dtsx" /Set "\Package.Variables[$Project::ServeurSQL]";"\"%SERVEUR%\"" /Set "\Package.Variables[$Package::CheminIncrement]";"\"%CSV%\"" /Reporting E
if errorlevel 1 goto echec_lot
if %LOT% lss 2 goto lot

"%SQLCMD%" -S "%SERVEUR%" -E %OPT_C% -f 65001 -b -W -s "|" -i "%ROOT%\sql\06_controles\02_controles_incremental.sql"
if errorlevel 1 goto echec_lot
goto reussi

:tsql
"%SQLCMD%" -S "%SERVEUR%" -E %OPT_C% -f 65001 -b -W -s "|" -v RootDir="%ROOT%" -i "%ROOT%\sql\09_run_incremental_sqlcmd.sql"
if errorlevel 1 goto echec_lot

:reussi
echo.
echo [OK] Chargement incrémental exécuté, rejoué et contrôlé : voir les tableaux ci-dessus.
goto fin

:echec_lot
echo.
echo [ERREUR] Le chargement incrémental ou un de ses contrôles a échoué : voir le message ci-dessus
echo          et la table BI04_Urbain_STG.etl.ErreurLog.
:echec
if "%PAUSE_FIN%"=="1" pause
exit /b 1

:fin
if "%PAUSE_FIN%"=="1" pause
exit /b 0
