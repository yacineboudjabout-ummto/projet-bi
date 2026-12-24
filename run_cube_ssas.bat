@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem ============================================================================
rem  Projet BI 04 - Groupe 4 - UMMTO 2026/2027
rem  Étape 4 : déploie et traite le cube Analysis Services BI04_Urbain_Cube.
rem  Usage : run_cube_ssas.bat [instance] [--no-pause]
rem  Prérequis : SSAS multidimensionnel et SSMS 20 ou plus récent (assistant de déploiement).
rem  À lancer après run_etl_ssis.bat. Le service SSAS reçoit la lecture seule sur l'entrepôt.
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


rem --- Assistant de déploiement Analysis Services, fourni avec SSMS
set "DEPLOY="
for %%V in (22 21) do for %%E in (Release Preview) do if not defined DEPLOY if exist "%ProgramFiles%\Microsoft SQL Server Management Studio %%V\%%E\Common7\IDE\Microsoft.AnalysisServices.Deployment.exe" set "DEPLOY=%ProgramFiles%\Microsoft SQL Server Management Studio %%V\%%E\Common7\IDE\Microsoft.AnalysisServices.Deployment.exe"
if not defined DEPLOY if exist "%ProgramFiles(x86)%\Microsoft SQL Server Management Studio 20\Common7\IDE\Microsoft.AnalysisServices.Deployment.exe" set "DEPLOY=%ProgramFiles(x86)%\Microsoft SQL Server Management Studio 20\Common7\IDE\Microsoft.AnalysisServices.Deployment.exe"
if not defined DEPLOY (
    echo [ERREUR] Assistant de déploiement introuvable : installer SSMS, ou exécuter ssas\deploy\BI04_Urbain_Cube.xmla dans SSMS.
    goto echec
)

echo Lecture de l'entrepôt par le service Analysis Services...
"%SQLCMD%" -S "%SERVEUR%" -E %OPT_C% -f 65001 -b -i "%ROOT%\sql\08_ssas_acces_lecture.sql" >nul
if errorlevel 1 (
    echo [ERREUR] Droit de lecture non accordé. Vérifier que SSAS est installé et que run_all_sql.bat a été lancé :
    "%SQLCMD%" -S "%SERVEUR%" -E %OPT_C% -f 65001 -b -i "%ROOT%\sql\08_ssas_acces_lecture.sql"
    goto echec
)

rem --- Copie de travail : le nom de l'instance remplace localhost, les fichiers du projet ne changent pas
set "TRAVAIL=%TEMP%\BI04_cube_%RANDOM%"
mkdir "%TRAVAIL%"
copy /y "%ROOT%\ssas\deploy\BI04_Urbain_Cube.*" "%TRAVAIL%" >nul
if /i not "%SERVEUR%"=="localhost" powershell -NoProfile -Command "Get-ChildItem -LiteralPath $env:TRAVAIL | ForEach-Object { $t=[IO.File]::ReadAllText($_.FullName); [IO.File]::WriteAllText($_.FullName, $t.Replace('Data Source=localhost','Data Source='+$env:SERVEUR).Replace('<Server>localhost</Server>','<Server>'+$env:SERVEUR+'</Server>')) }"

echo Déploiement et traitement du cube (environ 10 secondes)...
start "" /wait "%DEPLOY%" "%TRAVAIL%\BI04_Urbain_Cube.asdatabase" "/s:%TRAVAIL%\journal.txt"
set "CODE=%errorlevel%"
if not "%CODE%"=="0" (
    type "%TRAVAIL%\journal.txt"
    rmdir /s /q "%TRAVAIL%"
    echo.
    echo [ERREUR] Le cube n'a pas été déployé : voir le journal ci-dessus.
    goto echec
)
rmdir /s /q "%TRAVAIL%"
echo.
echo [OK] Cube BI04_Transport_Urbain déployé et traité sur %SERVEUR% (base BI04_Urbain_Cube).
echo Power BI Desktop : Obtenir les données, SQL Server Analysis Services, serveur %SERVEUR%, Connexion en direct.
goto fin

:echec
if "%PAUSE_FIN%"=="1" pause
exit /b 1

:fin
if "%PAUSE_FIN%"=="1" pause
exit /b 0
