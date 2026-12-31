@echo off
rem Clean install of Azurite for local development, in an "azurite" folder next to this script.
rem Every run keeps the previous logs in azurite\bk, deletes everything else in azurite\, installs
rem Azurite again, starts it once to create the queues, stops that instance, and writes
rem azurite\start-azurite.cmd, which starts the server in its own console from then on.
rem If an Azurite is already running from azurite\ or port 10001 is busy, it stops with an error
rem and changes nothing. Everything it writes stays in azurite\: npm cache, data and logs.
rem Needs only Node.js 22 or later (the latest LTS is recommended) and no admin rights; the queues
rem are created by a small Node.js program at the end of this file. See docs/local-azurite.md.
rem
rem Usage:   setup-azurite.cmd [queue ...]
rem Example: setup-azurite.cmd queue01 queue02
rem
rem The script folder and the arguments are read before delayed expansion is on, which would
rem drop a ! from them.
setlocal EnableExtensions DisableDelayedExpansion
set "SCRIPT_DIR=%~dp0"
set "ARGS=%*"
set "SELF=%~f0"
rem npm.cmd and the Azurite launcher are batch files that drop a ! from their arguments, so npm
rem would install somewhere else. Refuse such a folder before anything is touched.
set "NO_BANG=%SCRIPT_DIR:!=%"
if not "%NO_BANG%"=="%SCRIPT_DIR%" (
    echo ERROR: the script folder contains "!", which npm cannot handle. Move the script to another folder. 1>&2
    exit /b 1
)
setlocal EnableDelayedExpansion

rem ---------------------------------------------------------------------------------------------
rem Settings. Leave NODE_DIR empty to search the user PATH, or set it (here or in the environment
rem before calling the script) to the folder that holds node.exe.
rem ---------------------------------------------------------------------------------------------
if not defined NODE_DIR set "NODE_DIR="
set "NODE_MIN_MAJOR=22"
rem Queues to create (space-separated list). Arguments replace it.
set "QUEUES=queue01 queue02"
if defined ARGS set "QUEUES=!ARGS!"
set "AZURITE_VERSION=3.38.0"
set "QUEUE_PORT=10001"
rem Public development account of Azurite: it only works against the emulator.
set "ACCOUNT_KEY=Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw=="
set "CONNECTION_STRING=DefaultEndpointsProtocol=http;AccountName=devstoreaccount1;AccountKey=%ACCOUNT_KEY%;QueueEndpoint=http://127.0.0.1:!QUEUE_PORT!/devstoreaccount1;"

rem Installation folder: azurite\ next to this script, the only place the script deletes anything
rem (everything in it but bk and the marker). The marker tells a folder made by this script from
rem an unrelated "azurite" folder (a clone of the Azurite sources, say), which is never touched.
set "AZURITE_HOME=!SCRIPT_DIR!azurite"
set "MARKER=!AZURITE_HOME!\.setup-azurite"
set "START_SCRIPT=!AZURITE_HOME!\start-azurite.cmd"
if exist "!AZURITE_HOME!\" if not exist "!MARKER!" (
    dir /b /a "!AZURITE_HOME!" 2>nul | findstr "^" >nul && (
        echo ERROR: !AZURITE_HOME! exists and was not created by this script; it is left untouched. 1>&2
        echo        Delete or rename that folder, or move the script to another folder. 1>&2
        exit /b 1
    )
)

rem --- 1. Locate Node.js and check its version and the queue names -----------------------------
call :locate NODE_DIR node.exe "Node.js"
if errorlevel 1 exit /b 1
rem The folder found may hold a version manager shim (mise, scoop, volta) instead of Node.js
rem itself, without npm.cmd next to it: use the folder of the node.exe that really runs.
set "REAL_NODE_DIR="
for /f "delims=" %%N in ('call "!NODE_DIR!\node.exe" -p "require('path').dirname(process.execPath)"') do set "REAL_NODE_DIR=%%N"
if not defined REAL_NODE_DIR (
    echo ERROR: could not run !NODE_DIR!\node.exe. 1>&2
    exit /b 1
)
set "NODE_DIR=!REAL_NODE_DIR!"
rem Checked now, before anything is deleted: the install in step 4 needs it.
if not exist "!NODE_DIR!\npm.cmd" (
    echo ERROR: npm.cmd not found in !NODE_DIR!. 1>&2
    exit /b 1
)
rem npm.cmd runs node.exe from the PATH: put it first for this script only.
set "PATH=!NODE_DIR!;%PATH%"
set "NODE_VERSION="
for /f %%V in ('node -p "process.versions.node"') do set "NODE_VERSION=%%V"
set "NODE_MAJOR="
for /f "delims=." %%M in ("!NODE_VERSION!") do set "NODE_MAJOR=%%M"
if not defined NODE_MAJOR (
    echo ERROR: could not run !NODE_DIR!\node.exe. 1>&2
    exit /b 1
)
if !NODE_MAJOR! LSS !NODE_MIN_MAJOR! (
    echo ERROR: Node.js !NODE_VERSION! is too old: Azurite !AZURITE_VERSION! needs Node.js !NODE_MIN_MAJOR! or later. 1>&2
    exit /b 1
)
rem Rejects invalid queue names now, before anything is deleted.
call :queues check
if errorlevel 1 exit /b 1
rem Keep npm from writing to the user profile: its cache goes into azurite\ (by default,
rem %LOCALAPPDATA%\npm-cache).
set "npm_config_cache=!AZURITE_HOME!\npm-cache"
set "npm_config_update_notifier=false"
echo Node.js:   !NODE_DIR! ^(v!NODE_VERSION!^)
echo Azurite:   !AZURITE_HOME!

rem --- 2. Stop if Azurite is already running: its files are in use and its data would be lost --
call :running_pid
if defined RUNNING_PID (
    echo ERROR: another Azurite instance is running from !AZURITE_HOME! ^(PID !RUNNING_PID!^). 1>&2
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

rem --- 4. Install Azurite and write the start script ------------------------------------------
echo Installing Azurite !AZURITE_VERSION! in !AZURITE_HOME! ...
call "!NODE_DIR!\npm.cmd" install --prefix "!AZURITE_HOME!" azurite@!AZURITE_VERSION! --no-fund --no-audit
if errorlevel 1 (
    echo ERROR: npm install failed. 1>&2
    exit /b 1
)
mkdir "!AZURITE_HOME!\logs"
call :write_start_script
if not exist "!START_SCRIPT!" (
    echo ERROR: cannot write !START_SCRIPT!. 1>&2
    exit /b 1
)

rem --- 5. Start Azurite once, create the queues, stop it --------------------------------------
echo Starting Azurite to create the queues ...
start "Azurite setup :!QUEUE_PORT!" /min cmd /c ""!START_SCRIPT!""
for /l %%I in (1,1,30) do (
    call :listening
    if not errorlevel 1 goto :started
    ping -n 2 127.0.0.1 >nul
)
echo ERROR: Azurite did not start listening on port !QUEUE_PORT! within 30 seconds. 1>&2
echo        See !AZURITE_HOME!\logs\azurite-debug.log 1>&2
call :stop_started
exit /b 1
:started
call :queues create
if errorlevel 1 (
    call :stop_started
    exit /b 1
)
rem Azurite saves its metadata to disk every few seconds; stopping it right away would lose the
rem queues just created.
echo Waiting for Azurite to save the queues ...
ping -n 11 127.0.0.1 >nul
call :stop_started

rem --- 6. Print how to start Azurite and the settings for Quarkus -----------------------------
echo.
echo Azurite is installed. Start it with (Ctrl+C or closing the window stops it):
echo   "!START_SCRIPT!"
echo.
echo Then set these variables before starting the application (cmd syntax):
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
echo For the Azure CLI and Storage Explorer (optional clients):
echo set "AZURE_STORAGE_CONNECTION_STRING=!CONNECTION_STRING!"
exit /b 0

rem ---------------------------------------------------------------------------------------------
rem :write_start_script -> writes azurite\start-azurite.cmd. It finds its own folder with %~dp0
rem and runs Azurite in its console: Ctrl+C or closing the window stops it.
:write_start_script
> "!START_SCRIPT!" echo @echo off
>>"!START_SCRIPT!" echo rem Starts the Azurite queue service installed in this folder by setup-azurite.cmd.
>>"!START_SCRIPT!" echo rem It runs in this console: press Ctrl+C or close the window to stop it.
>>"!START_SCRIPT!" echo setlocal
>>"!START_SCRIPT!" echo set "HOME_DIR=%%~dp0"
>>"!START_SCRIPT!" echo set "HOME_DIR=%%HOME_DIR:~0,-1%%"
>>"!START_SCRIPT!" echo set "PATH=!NODE_DIR!;%%PATH%%"
>>"!START_SCRIPT!" echo netstat -ano -p tcp ^| findstr /r /c:":!QUEUE_PORT!  *0\.0\.0\.0:0 " ^>nul ^&^& (
>>"!START_SCRIPT!" echo     echo ERROR: port !QUEUE_PORT! is already in use, probably by another Azurite instance. 1^>^&2
>>"!START_SCRIPT!" echo     pause
>>"!START_SCRIPT!" echo     exit /b 1
>>"!START_SCRIPT!" echo ^)
>>"!START_SCRIPT!" echo if not exist "%%HOME_DIR%%\logs" mkdir "%%HOME_DIR%%\logs"
>>"!START_SCRIPT!" echo title Azurite queue :!QUEUE_PORT!
>>"!START_SCRIPT!" echo echo Azurite queue service on http://127.0.0.1:!QUEUE_PORT! - press Ctrl+C or close this window to stop it.
>>"!START_SCRIPT!" echo "%%HOME_DIR%%\node_modules\.bin\azurite-queue.cmd" --location "%%HOME_DIR%%\data" --debug "%%HOME_DIR%%\logs\azurite-debug.log" --queuePort !QUEUE_PORT! --skipApiVersionCheck --disableTelemetry
exit /b 0

rem :queues check or create -> runs the Node.js program at the end of this file: "check" validates
rem the queue names, "create" creates each queue in Azurite (an existing queue is left as it is).
:queues
node -e "eval(require('fs').readFileSync(process.argv[1], 'utf8').split('@@' + 'NODE-PROGRAM@@')[1])" "!SELF!" %1 !QUEUE_PORT! !QUEUES!
exit /b %errorlevel%

rem :running_pid -> RUNNING_PID = the PID of a node.exe that runs code from AZURITE_HOME\node_modules\
rem (read-only). Inside for /f, cmd splits on = and , outside quotes, so the PowerShell command has
rem no nested quotes.
:running_pid
set "RUNNING_PID="
for /f %%P in ('powershell -NoProfile -Command "$m = ($env:AZURITE_HOME + '\node_modules\').ToLower(); Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'node.exe' -and $_.CommandLine -and $_.CommandLine.ToLower().Contains($m) } | ForEach-Object { $_.ProcessId }"') do set "RUNNING_PID=%%P"
exit /b 0

rem :stop_started -> stops the Azurite this script started in step 5, and only that one: a
rem node.exe that runs code from AZURITE_HOME\node_modules\ (step 2 made sure none ran before).
:stop_started
call :running_pid
if defined RUNNING_PID (
    taskkill /PID !RUNNING_PID! /F >nul 2>&1
    echo Stopped the setup instance of Azurite ^(PID !RUNNING_PID!^).
)
exit /b 0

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

rem ---------------------------------------------------------------------------------------------
rem Node.js program used by :queues. cmd never runs past this point: every path above ends in
rem exit /b. It signs each request with the public Azurite account key (Shared Key), so creating
rem the queues needs no Azure CLI.
rem @@NODE-PROGRAM@@
const http = require('http');
const crypto = require('crypto');

const [mode, port, ...queues] = process.argv.slice(2);
const account = 'devstoreaccount1';
const apiVersion = '2021-12-02';
// Queue names: 3 to 63 lowercase letters, digits and single dashes, starting and ending with a
// letter or a digit.
const validName = /^[a-z0-9](?:[a-z0-9]|-(?=[a-z0-9])){2,62}$/;

const invalid = queues.filter((name) => !validName.test(name));
if (queues.length === 0 || invalid.length > 0) {
  console.error('ERROR: invalid queue names: ' + (invalid.join(' ') || '(none given)'));
  console.error('       Use 3 to 63 lowercase letters, digits and single dashes, starting and ending with a letter or a digit.');
  process.exit(1);
}
if (mode === 'check') {
  process.exit(0);
}

function createQueue(name) {
  return new Promise((resolve, reject) => {
    const path = '/' + account + '/' + name;
    const date = new Date().toUTCString();
    // Shared Key string to sign: verb, eleven standard headers (all empty here), the x-ms-*
    // headers and the resource, which repeats the account because Azurite uses path-style URLs.
    const stringToSign = ['PUT', '', '', '', '', '', '', '', '', '', '', '',
      'x-ms-date:' + date + '\nx-ms-version:' + apiVersion, '/' + account + path].join('\n');
    const signature = crypto.createHmac('sha256', Buffer.from(process.env.ACCOUNT_KEY, 'base64'))
      .update(stringToSign, 'utf8').digest('base64');
    const request = http.request({
      host: '127.0.0.1',
      port: Number(port),
      method: 'PUT',
      path,
      headers: {
        'x-ms-date': date,
        'x-ms-version': apiVersion,
        'Content-Length': 0,
        Authorization: 'SharedKey ' + account + ':' + signature,
      },
    }, (response) => {
      response.resume();
      response.on('end', () => {
        // 201: created; 204: it already existed with the same metadata.
        if (response.statusCode === 201 || response.statusCode === 204) {
          resolve();
        } else {
          reject(new Error('HTTP ' + response.statusCode + ' ' + (response.headers['x-ms-error-code'] || response.statusMessage)));
        }
      });
    });
    request.setTimeout(10000, () => request.destroy(new Error('no answer within 10 seconds')));
    request.on('error', reject);
    request.end();
  });
}

(async () => {
  for (const name of queues) {
    console.log('Creating queue ' + name + ' ...');
    try {
      await createQueue(name);
    } catch (error) {
      console.error('ERROR: could not create queue ' + name + ': ' + error.message);
      process.exit(1);
    }
  }
})();
