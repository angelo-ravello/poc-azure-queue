@echo off
rem Clean install of Azurite for local development, every run: stops the Azurite started from
rem AZURITE_HOME, keeps its logs in AZURITE_HOME\bk, deletes everything else (installation and
rem data), installs it again, starts the queue service, creates the queues and prints the
rem connection settings for Quarkus. Needs no admin rights. See docs/local-azurite.md.
rem
rem Usage:   scripts\setup-azurite.cmd [queue ...]
rem Example: scripts\setup-azurite.cmd queue01 queue02
setlocal EnableExtensions EnableDelayedExpansion

rem ---------------------------------------------------------------------------------------------
rem Settings. Leave NODE_DIR / AZ_CLI_DIR empty to search the user PATH, or set them (here or in the
rem environment before calling the script) to the folder that holds node.exe / az.cmd.
rem AZURITE_HOME and QUEUE_PORT can also be set in the environment.
rem ---------------------------------------------------------------------------------------------
if not defined NODE_DIR set "NODE_DIR="
if not defined AZ_CLI_DIR set "AZ_CLI_DIR="
rem Queues to create (space-separated list). Arguments replace it.
set "QUEUES=queue01 queue02"
if not "%~1"=="" set "QUEUES=%*"
set "AZURITE_VERSION=3.38.0"
if not defined AZURITE_HOME set "AZURITE_HOME=%USERPROFILE%\.azurite"
if not defined QUEUE_PORT set "QUEUE_PORT=10001"
rem Public development account of Azurite: it only works against the emulator.
set "ACCOUNT_KEY=Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw=="
set "CONNECTION_STRING=DefaultEndpointsProtocol=http;AccountName=devstoreaccount1;AccountKey=%ACCOUNT_KEY%;QueueEndpoint=http://127.0.0.1:!QUEUE_PORT!/devstoreaccount1;"

rem The folder is deleted on every run: refuse anything that is not a dedicated folder.
set "AZURITE_HOME=!AZURITE_HOME:"=!"
if "!AZURITE_HOME:~-1!"=="\" set "AZURITE_HOME=!AZURITE_HOME:~0,-1!"
if "!AZURITE_HOME:~3!"=="" goto :unsafe_home
if /i "!AZURITE_HOME!"=="!USERPROFILE!" goto :unsafe_home

rem --- 1. Locate Node.js and the Azure CLI ----------------------------------------------------
call :locate NODE_DIR node.exe "Node.js"
if errorlevel 1 exit /b 1
call :locate AZ_CLI_DIR az.cmd "Azure CLI"
if errorlevel 1 exit /b 1
rem npm.cmd runs node.exe from the PATH: put both tools first for this script only.
set "PATH=!NODE_DIR!;!AZ_CLI_DIR!;%PATH%"
echo Node.js:   !NODE_DIR!
echo Azure CLI: !AZ_CLI_DIR!
echo Azurite:   !AZURITE_HOME!

rem --- 2. Stop the Azurite started from AZURITE_HOME, then check that the port is free --------
rem Only node.exe processes whose command line contains AZURITE_HOME are stopped.
powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name='node.exe'\" | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($env:AZURITE_HOME) } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force; Write-Output ('Stopped Azurite (PID ' + $_.ProcessId + ')') }"
for /l %%I in (1,1,10) do (
    call :listening
    if errorlevel 1 goto :port_free
    ping -n 2 127.0.0.1 >nul
)
echo ERROR: another process listens on port !QUEUE_PORT!. Stop it or set QUEUE_PORT to another port. 1>&2
exit /b 1
:port_free

rem --- 3. Keep the previous logs, delete everything else -------------------------------------
if exist "!AZURITE_HOME!\logs\*" (
    for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "STAMP=%%T"
    if not exist "!AZURITE_HOME!\bk" mkdir "!AZURITE_HOME!\bk"
    move "!AZURITE_HOME!\logs" "!AZURITE_HOME!\bk\!STAMP!" >nul
    echo Previous logs moved to !AZURITE_HOME!\bk\!STAMP!
)
if exist "!AZURITE_HOME!\" (
    for /d %%D in ("!AZURITE_HOME!\*") do if /i not "%%~nxD"=="bk" rmdir /s /q "%%~D"
    del /q /a "!AZURITE_HOME!\*" 2>nul
)

rem --- 4. Install Azurite ---------------------------------------------------------------------
echo Installing Azurite !AZURITE_VERSION! in !AZURITE_HOME! ...
call "!NODE_DIR!\npm.cmd" install --prefix "!AZURITE_HOME!" azurite@!AZURITE_VERSION! --no-fund --no-audit
if errorlevel 1 (
    echo ERROR: npm install failed. 1>&2
    exit /b 1
)

rem --- 5. Start the queue service in a new window ---------------------------------------------
mkdir "!AZURITE_HOME!\logs"
set "AZURITE_QUEUE=!AZURITE_HOME!\node_modules\.bin\azurite-queue.cmd"
echo Starting Azurite in a new window; close that window or press Ctrl+C there to stop it.
rem The extra outer quotes are cmd /c syntax: it strips them and runs the rest as one command line.
start "Azurite queue :!QUEUE_PORT!" cmd /c ""!AZURITE_QUEUE!" --location "!AZURITE_HOME!\data" --debug "!AZURITE_HOME!\logs\azurite-debug.log" --queuePort !QUEUE_PORT! --skipApiVersionCheck"
for /l %%I in (1,1,30) do (
    call :listening
    if not errorlevel 1 goto :started
    ping -n 2 127.0.0.1 >nul
)
echo ERROR: Azurite did not start listening on port !QUEUE_PORT! within 30 seconds. 1>&2
echo        See !AZURITE_HOME!\logs\azurite-debug.log 1>&2
exit /b 1
:started

rem --- 6. Create the queues -------------------------------------------------------------------
for %%Q in (!QUEUES!) do (
    echo Creating queue %%Q ...
    call "!AZ_CLI_DIR!\az.cmd" storage queue create -n %%Q --connection-string "!CONNECTION_STRING!" --only-show-errors -o none
    if errorlevel 1 (
        echo ERROR: could not create queue %%Q. 1>&2
        exit /b 1
    )
)

rem --- 7. Print the settings for Quarkus ------------------------------------------------------
echo.
echo Azurite is ready. Set these variables before starting the application (cmd syntax):
echo.
for %%Q in (!QUEUES!) do (
    set "VAR=%%Q"
    call :upper VAR
    rem Queue names may contain dashes; environment variable names use underscores.
    set "VAR=!VAR:-=_!"
    echo set !VAR!_NAME=%%Q
    echo set "!VAR!_CONNECTION_STRING=!CONNECTION_STRING!"
)
echo.
echo For the Azure CLI and Storage Explorer:
echo set "AZURE_STORAGE_CONNECTION_STRING=!CONNECTION_STRING!"
exit /b 0

:unsafe_home
echo ERROR: AZURITE_HOME=!AZURITE_HOME! must be a dedicated folder: it is deleted on every run. 1>&2
exit /b 1

rem ---------------------------------------------------------------------------------------------
rem :locate VAR file "label"
rem Keeps VAR if it already points to a folder with the file; otherwise searches each entry of the
rem user PATH (HKCU\Environment, not the system PATH). Fails when the file is not found.
:locate
set "LOC_VAR=%~1"
set "LOC_FILE=%~2"
set "LOC_DIR=!%LOC_VAR%!"
if defined LOC_DIR set "LOC_DIR=!LOC_DIR:"=!"
if defined LOC_DIR (
    if exist "!LOC_DIR!\%LOC_FILE%" goto :locate_found
    echo ERROR: %LOC_VAR%=!LOC_DIR! does not contain %LOC_FILE%. 1>&2
    exit /b 1
)
set "USER_PATH="
for /f "tokens=2,*" %%A in ('reg query "HKCU\Environment" /v Path 2^>nul ^| findstr /i /r "^ *Path "') do set "USER_PATH=%%B"
if not defined USER_PATH goto :locate_missing
for %%D in ("!USER_PATH:;=" "!") do (
    rem User PATH entries may hold %VARIABLES%: expand them.
    call set "ENTRY=%%~D"
    if defined ENTRY if exist "!ENTRY!\%LOC_FILE%" (
        set "LOC_DIR=!ENTRY!"
        goto :locate_found
    )
)
:locate_missing
echo ERROR: %~3 not found: %LOC_FILE% is not in any folder of the user PATH. 1>&2
echo        Add its folder to the user PATH or set %LOC_VAR% to that folder. 1>&2
exit /b 1
:locate_found
if "!LOC_DIR:~-1!"=="\" set "LOC_DIR=!LOC_DIR:~0,-1!"
set "%LOC_VAR%=!LOC_DIR!"
exit /b 0

rem :listening -> errorlevel 0 when something listens on QUEUE_PORT. It matches the foreign address
rem of a listening socket (0.0.0.0:0), not the state: netstat translates LISTENING (ESCUCHANDO, ...).
:listening
netstat -ano -p tcp | findstr /r /c:":!QUEUE_PORT!  *0\.0\.0\.0:0 " >nul
exit /b %errorlevel%

rem :upper VAR -> upper-cases the value of VAR (replacement in cmd ignores case)
:upper
for %%L in (A B C D E F G H I J K L M N O P Q R S T U V W X Y Z) do set "%~1=!%~1:%%L=%%L!"
exit /b 0
