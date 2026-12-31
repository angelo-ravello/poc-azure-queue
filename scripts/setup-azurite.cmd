@echo off
rem Clean install of Azurite for local development in an "azurite" folder created in the current
rem folder (where you run the script). Every run keeps the previous logs in azurite\bk, deletes
rem everything else in azurite\ (installation and data), installs Azurite again, starts the queue
rem service, creates the queues and prints the connection settings for Quarkus. If Azurite is
rem already running it stops with an error and changes nothing. Needs no admin rights.
rem See docs/local-azurite.md.
rem
rem Usage:   cd \path\for\azurite && \path\to\setup-azurite.cmd [queue ...]
rem Example: cd %USERPROFILE%\tools && D:\repo\scripts\setup-azurite.cmd queue01 queue02
rem The current folder and the arguments are read before delayed expansion is on, which would
rem drop a ! from them.
setlocal EnableExtensions DisableDelayedExpansion
set "START_DIR=%CD%"
set "ARGS=%*"
rem npm.cmd and the Azurite launcher are batch files that drop a ! from their arguments, so npm
rem would install somewhere else. Refuse such a folder before anything is touched.
set "NO_BANG=%START_DIR:!=%"
if not "%NO_BANG%"=="%START_DIR%" (
    echo ERROR: the current folder contains "!", which npm cannot handle. Run the script from another folder. 1>&2
    exit /b 1
)
setlocal EnableDelayedExpansion

rem ---------------------------------------------------------------------------------------------
rem Settings. Leave NODE_DIR / AZ_CLI_DIR empty to search the user PATH, or set them (here or in the
rem environment before calling the script) to the folder that holds node.exe / az.cmd.
rem ---------------------------------------------------------------------------------------------
if not defined NODE_DIR set "NODE_DIR="
if not defined AZ_CLI_DIR set "AZ_CLI_DIR="
rem Queues to create (space-separated list). Arguments replace it.
set "QUEUES=queue01 queue02"
if defined ARGS set "QUEUES=!ARGS!"
set "AZURITE_VERSION=3.38.0"
set "QUEUE_PORT=10001"
rem Public development account of Azurite: it only works against the emulator.
set "ACCOUNT_KEY=Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw=="
set "CONNECTION_STRING=DefaultEndpointsProtocol=http;AccountName=devstoreaccount1;AccountKey=%ACCOUNT_KEY%;QueueEndpoint=http://127.0.0.1:!QUEUE_PORT!/devstoreaccount1;"

rem Installation folder: azurite\ in the current folder, the only place the script deletes
rem anything (everything in it but bk). A marker file tells a folder made by this script from an
rem unrelated "azurite" folder (a clone of the Azurite sources, say), which is never touched.
set "AZURITE_HOME=!START_DIR!"
if "!AZURITE_HOME:~-1!"=="\" set "AZURITE_HOME=!AZURITE_HOME:~0,-1!"
set "AZURITE_HOME=!AZURITE_HOME!\azurite"
set "MARKER=!AZURITE_HOME!\.setup-azurite"
if exist "!AZURITE_HOME!\" if not exist "!MARKER!" (
    dir /b /a "!AZURITE_HOME!" 2>nul | findstr "^" >nul && (
        echo ERROR: !AZURITE_HOME! exists and was not created by this script; it is left untouched. 1>&2
        echo        Run the script from another folder, or delete or rename that folder. 1>&2
        exit /b 1
    )
)

rem --- 1. Locate Node.js and the Azure CLI ----------------------------------------------------
call :locate NODE_DIR node.exe "Node.js"
if errorlevel 1 exit /b 1
call :locate AZ_CLI_DIR az.cmd "Azure CLI"
if errorlevel 1 exit /b 1
rem Checked now, before anything is deleted: the install in step 4 needs it.
if not exist "!NODE_DIR!\npm.cmd" (
    echo ERROR: npm.cmd not found in !NODE_DIR!. 1>&2
    exit /b 1
)
rem npm.cmd runs node.exe from the PATH: put both tools first for this script only.
set "PATH=!NODE_DIR!;!AZ_CLI_DIR!;%PATH%"
echo Node.js:   !NODE_DIR!
echo Azure CLI: !AZ_CLI_DIR!
echo Azurite:   !AZURITE_HOME!

rem --- 2. Stop if Azurite is already running: its files are in use and its data would be lost --
rem Read-only check: node.exe processes that run code from AZURITE_HOME\node_modules\. Inside
rem for /f, cmd splits on = and , outside quotes, so the PowerShell command has no nested quotes.
for /f %%P in ('powershell -NoProfile -Command "$m = ($env:AZURITE_HOME + '\node_modules\').ToLower(); Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'node.exe' -and $_.CommandLine -and $_.CommandLine.ToLower().Contains($m) } | ForEach-Object { $_.ProcessId }"') do (
    echo ERROR: another Azurite instance is running from !AZURITE_HOME! ^(PID %%P^). 1>&2
    echo        Close its window or press Ctrl+C in it, then run this script again. 1>&2
    exit /b 1
)
call :listening
if not errorlevel 1 (
    echo ERROR: port !QUEUE_PORT! is already in use, probably by another Azurite instance. 1>&2
    echo        Stop it, then run this script again. 1>&2
    exit /b 1
)

rem --- 3. Keep the previous logs, delete everything else -------------------------------------
if exist "!AZURITE_HOME!\logs\*" (
    set "STAMP="
    for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "STAMP=%%T"
    if not defined STAMP set "STAMP=run-!RANDOM!"
    if not exist "!AZURITE_HOME!\bk" mkdir "!AZURITE_HOME!\bk"
    move "!AZURITE_HOME!\logs" "!AZURITE_HOME!\bk\!STAMP!" >nul
    if errorlevel 1 (
        echo ERROR: could not move the previous logs to !AZURITE_HOME!\bk; nothing was deleted. 1>&2
        exit /b 1
    )
    echo Previous logs moved to !AZURITE_HOME!\bk\!STAMP!
)
if not exist "!AZURITE_HOME!\" mkdir "!AZURITE_HOME!" 2>nul
if not exist "!AZURITE_HOME!\" (
    echo ERROR: cannot create the folder !AZURITE_HOME!. 1>&2
    exit /b 1
)
rem The marker is written first and never deleted, so a run that stops halfway (a file in use)
rem still leaves a folder the next run accepts.
type nul > "!MARKER!" 2>nul
if not exist "!MARKER!" (
    echo ERROR: cannot write !MARKER!. 1>&2
    exit /b 1
)
for /d %%D in ("!AZURITE_HOME!\*") do if /i not "%%~nxD"=="bk" rmdir /s /q "%%~D"
for /f "delims=" %%F in ('dir /b /a-d "!AZURITE_HOME!" 2^>nul') do if /i not "%%F"==".setup-azurite" del /q /f /a "!AZURITE_HOME!\%%F"
for /f "delims=" %%E in ('dir /b /a "!AZURITE_HOME!" 2^>nul') do if /i not "%%E"=="bk" if /i not "%%E"==".setup-azurite" (
    echo ERROR: could not delete !AZURITE_HOME!\%%E; is a file in use? 1>&2
    exit /b 1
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
