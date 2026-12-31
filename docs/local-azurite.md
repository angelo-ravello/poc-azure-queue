# Running Azure Storage Queue locally with Azurite

> Spanish version: [local-azurite.es.md](local-azurite.es.md)

[Azurite](https://github.com/Azure/Azurite) is Microsoft's official emulator for Azure Storage. This project only needs its **queue** service, which listens on port **10001**.

There is no in-process Java emulator for Azure Storage Queue. Azurite runs as a separate process, installed by a setup script that only needs Node.js (option 1), installed step by step with Node.js in your user folder (option 2) or from Docker (option 3). All of them expose the same endpoint, so the application configuration is identical.

All commands in this guide were validated in **cmd** and **Git Bash** on Windows. Where the syntax differs, both versions are shown.

## Minimum requirements

| Tool | Minimum | Version used in this guide | Where the minimum comes from |
|---|---|---|---|
| Node.js | 22 | 26.15.1, the latest LTS ("Lithium") | Azurite 3.38.0 declares `"node": ">=22.0.0"` in `engines` and supports the Node.js LTS versions still in support |
| Azure CLI (optional) | None published; 2.57.0 for the ZIP package | 2.94.1, the latest stable release (the Azure CLI has no LTS channel). The commands were verified with 2.76.0 | The Azurite README only mentions Azure CLI 2.x |

Install the latest LTS release of Node.js; any release from 22 on works. Option 1 needs nothing else. The Azure CLI is only for creating queues by hand (option 2) and for sending and reading messages from the terminal.

## Tools without admin rights

Every tool below has a portable or per-user option, so none of them needs administrator rights or a package manager that corporate policies may block.

| Tool | Needed for | Portable / per-user option |
|---|---|---|
| Node.js 22 or later (latest LTS recommended) | Running Azurite (options 1 and 2) | ZIP from nodejs.org, extracted to a user folder |
| Azure CLI (optional) | Creating queues by hand (option 2), sending and reading messages | Official ZIP package (preview), extracted to a user folder |
| Azure Storage Explorer (optional) | Browsing queues with a GUI | Official installer in **Install for me only** mode |
| Docker Desktop | Option 3 only | **Requires admin rights to install**. Skip it if you do not have them |

### Node.js (portable ZIP)

1. Download the Windows 64-bit ZIP of the latest Node.js LTS from <https://nodejs.org/dist/latest-v26.x/> (file `node-v26.x.y-win-x64.zip`). Azurite 3.38 requires Node.js 22 or later.
2. Extract it to a user folder, for example `%USERPROFILE%\tools\node-v26.15.1-win-x64`.
3. Add that folder to your PATH (see [Adding a folder to PATH](#adding-a-folder-to-path)).
4. Open a new terminal and check: `node --version` and `npm --version`.

### Azure CLI (portable ZIP)

1. Download the ZIP package (available since version 2.57.0, 64-bit only). The URL pattern is `https://azcliprod.blob.core.windows.net/zip/azure-cli-<version>-x64.zip`, for example <https://azcliprod.blob.core.windows.net/zip/azure-cli-2.94.1-x64.zip>.
2. Extract it to a user folder, for example `%USERPROFILE%\tools\azure-cli`.
3. Add `%USERPROFILE%\tools\azure-cli\bin` to your PATH.
4. Open a new terminal and check: `az version`.

Microsoft still labels the ZIP package as preview. It was validated for every command in this guide.

### Adding a folder to PATH

**Permanently, for your user** (no admin rights): Start menu → *Edit environment variables for your account* → under **User variables** select `Path` → **Edit** → **New** → paste the folder → **OK**. Open a new terminal afterwards.

Avoid `setx PATH "...;%PATH%"`: it copies the system PATH into your user PATH and truncates the value at 1024 characters.

**For the current terminal only:**

```bat
:: cmd
set PATH=%USERPROFILE%\tools\node-v26.15.1-win-x64;%USERPROFILE%\tools\azure-cli\bin;%PATH%
```

```shell
# Git Bash
export PATH="$HOME/tools/node-v26.15.1-win-x64:$HOME/tools/azure-cli/bin:$PATH"
```

## Azurite connection string

Every Azurite installation uses the same development account. Its name and key are public and only work against the emulator:

```
DefaultEndpointsProtocol=http;AccountName=devstoreaccount1;AccountKey=Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw==;QueueEndpoint=http://127.0.0.1:10001/devstoreaccount1;
```

- The Azure SDK for Java (this application) also accepts the shortcut `UseDevelopmentStorage=true`.
- The Azure CLI does **not** accept the shortcut. It fails with `Connection string missing required connection details`, so always give it the explicit string above.

The CLI reads the connection string from the `AZURE_STORAGE_CONNECTION_STRING` environment variable. Set it once per terminal and every `az storage` command below works without `--connection-string`:

```bat
:: cmd (no quotes around the value)
set AZURE_STORAGE_CONNECTION_STRING=DefaultEndpointsProtocol=http;AccountName=devstoreaccount1;AccountKey=Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw==;QueueEndpoint=http://127.0.0.1:10001/devstoreaccount1;
```

```shell
# Git Bash
export AZURE_STORAGE_CONNECTION_STRING='DefaultEndpointsProtocol=http;AccountName=devstoreaccount1;AccountKey=Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw==;QueueEndpoint=http://127.0.0.1:10001/devstoreaccount1;'
```

```powershell
# PowerShell
$env:AZURE_STORAGE_CONNECTION_STRING = 'DefaultEndpointsProtocol=http;AccountName=devstoreaccount1;AccountKey=Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw==;QueueEndpoint=http://127.0.0.1:10001/devstoreaccount1;'
```

## Option 1: Simple installation (setup script, cmd)

`scripts\setup-azurite.cmd` installs Azurite in an `azurite` folder **next to the script itself**, creates the queues and prints the variables for Quarkus. It only needs Node.js (see [Minimum requirements](#minimum-requirements)): a small Node.js program at the end of the script creates the queues, so the Azure CLI is not needed. To use it:

1. Create the folder where Azurite will be installed, outside the repository, and copy `setup-azurite.cmd` into it (or create the file there with the same content).
2. Run it from a cmd console, so its output stays on screen (a double-click closes the window at the end, together with the variables it prints):

   ```bat
   cd /d "%USERPROFILE%\tools\azurite-setup"
   setup-azurite.cmd
   ```

3. The script creates `azurite\start-azurite.cmd` in that folder. Double-click it to start Azurite; closing its window, or pressing `Ctrl+C` in it, stops Azurite.

**Every run is a clean install: it deletes the queues and messages of the previous run.** What it does:

1. Checks the `azurite` folder next to the script. If it exists, holds files and was not created by this script (it has no `.setup-azurite` marker), it stops with an error and leaves it untouched. A script folder whose path contains `!` is refused too: npm cannot install there.
2. Finds Node.js. It uses `NODE_DIR` when it is set (the folder that holds `node.exe`); otherwise it searches only the **user** PATH, not the system one. When the folder found holds a version manager shim (mise, scoop, volta), it uses the folder of the real `node.exe`. It stops with an error if Node.js is not found or is older than 22, or if a queue name is invalid (3 to 63 lowercase letters, digits and single dashes, starting and ending with a letter or a digit).
3. Checks that no Azurite is running from that folder and that port 10001 is free. Otherwise it stops with an error and changes nothing: close the Azurite window (or press `Ctrl+C` in it) and run the script again. It never stops a process it did not start.
4. Moves the previous logs to `azurite\bk\<date-time>\` and deletes everything else in `azurite\`, and only there.
5. Installs Azurite 3.38.0 again (about 30 seconds) and writes `azurite\start-azurite.cmd`.
6. Starts Azurite in a minimized window, creates the queues (`queue01` and `queue02` by default), waits about 10 seconds so Azurite saves them to disk, and stops that instance.
7. Prints the `set` commands for `QUEUE01_NAME`, `QUEUE01_CONNECTION_STRING` and the rest, ready to paste into the terminal that starts the application, plus `AZURE_STORAGE_CONNECTION_STRING` for the optional clients (Azure CLI, Storage Explorer).

`start-azurite.cmd` runs the queue service of its own folder in the console where you open it, with its debug log in `azurite\logs\azurite-debug.log`. It stays open until you press `Ctrl+C` or close the window, and Azurite stops with it. It refuses to start if port 10001 is already in use. The folder can be moved: the start script finds its files from its own location. It uses the Node.js that the setup found and, if that folder no longer exists (a version manager removed that version), the `node` in the PATH.

```
<script folder>\azurite\
├── .setup-azurite                          Marker: the folder was created by the script
├── start-azurite.cmd                       Starts Azurite in the current console
├── bk\20261231-154538\azurite-debug.log   Logs of earlier runs (kept; delete them by hand)
├── logs\azurite-debug.log                  Log of the current run
├── data\                                   Queues and messages
├── node_modules\                           Azurite
└── npm-cache\                              npm cache of this install
```

The script writes nothing outside `azurite\`: it points the npm cache (`npm_config_cache`) into it, instead of `%LOCALAPPDATA%\npm-cache`, and turns off the Azurite telemetry. It only reads from the user profile: the user PATH from the registry (`HKCU\Environment`), Node.js itself when it lives there (a ZIP in a user folder, or a version manager such as mise), and, through npm, `%USERPROFILE%\.npmrc` if it exists (where a corporate proxy or registry is usually set).

Pass other queue names as arguments, and the Node.js folder as a variable when it is not in the user PATH (no space before `&&`):

```bat
"%USERPROFILE%\tools\azurite-setup\setup-azurite.cmd" queue01 queue02 queue03
set "NODE_DIR=%USERPROFILE%\tools\node-v26.15.1-win-x64"&& "%USERPROFILE%\tools\azurite-setup\setup-azurite.cmd"
```

If you run the script from `scripts\` in the repository, `scripts\azurite\` is git-ignored.

## Option 2: Node.js step by step, installed in your user folder

Azurite is installed once per computer, outside the repository, in `.azurite` under your user folder (`%USERPROFILE%\.azurite` in cmd, `~/.azurite` in Git Bash, `$env:USERPROFILE\.azurite` in PowerShell: the same folder). Its data lives there too. Nothing is installed globally, nothing needs admin rights, and the repository stays free of `node_modules`; every project on the computer can reuse the same installation. **If anything goes wrong, stop Azurite, delete the folder and start again from step 1.**

```
%USERPROFILE%\.azurite\
├── node_modules/     Azurite and its dependencies
├── data/             Queues and messages
├── package.json      Created by npm
└── package-lock.json
```

### 1. Install Azurite into your user folder

From any folder:

```bat
:: cmd
npm install --prefix "%USERPROFILE%\.azurite" azurite@3.38.0
```

```shell
# Git Bash
npm install --prefix ~/.azurite azurite@3.38.0
```

```powershell
# PowerShell
npm install --prefix "$env:USERPROFILE\.azurite" azurite@3.38.0
```

It takes about a minute.

### 2. Start Azurite

From any folder:

```bat
:: cmd
"%USERPROFILE%\.azurite\node_modules\.bin\azurite-queue" --location "%USERPROFILE%\.azurite\data" --queuePort 10001 --skipApiVersionCheck
```

```shell
# Git Bash
~/.azurite/node_modules/.bin/azurite-queue --location ~/.azurite/data --queuePort 10001 --skipApiVersionCheck
```

```powershell
# PowerShell: call the .cmd launcher; the .ps1 one may be blocked by the execution policy
& "$env:USERPROFILE\.azurite\node_modules\.bin\azurite-queue.cmd" --location "$env:USERPROFILE\.azurite\data" --queuePort 10001 --skipApiVersionCheck
```

- `azurite-queue` starts only the queue service.
- `--location` keeps the data next to the installation. Without it, Azurite writes its files (`__queuestorage__`, `__azurite_db_*.json`) into the current folder.
- `--skipApiVersionCheck` prevents `The API version ... is not supported by Azurite` errors when the Azure SDK is newer than the emulator.

Leave the terminal open. Azurite is ready when it prints `Azurite Queue service successfully listens on http://127.0.0.1:10001`. Stop it with `Ctrl+C`.

### 3. Create the queues

Azurite starts empty, and the application does not create queues. In a second terminal, with `AZURE_STORAGE_CONNECTION_STRING` set (see above):

```shell
az storage queue create -n queue01 --only-show-errors
az storage queue create -n queue02 --only-show-errors
```

Both commands must print `"created": true`. The queues persist in the `data` folder across restarts.

### Start again from scratch

Stop Azurite (`Ctrl+C`) first; Windows does not let you delete files it is using. Then, from any folder:

| Shell | Delete everything (Azurite and data) | Delete only queues and messages |
|---|---|---|
| cmd | `rmdir /s /q "%USERPROFILE%\.azurite"` | `rmdir /s /q "%USERPROFILE%\.azurite\data"` |
| Git Bash | `rm -rf ~/.azurite` | `rm -rf ~/.azurite/data` |
| PowerShell | `Remove-Item -Recurse -Force "$env:USERPROFILE\.azurite"` | `Remove-Item -Recurse -Force "$env:USERPROFILE\.azurite\data"` |

After deleting everything, repeat steps 1 to 3. After deleting only the data, repeat steps 2 and 3.

An older version of this guide installed Azurite inside the repository, in `.azurite`. That folder is still git-ignored; once Azurite runs from your user folder, stop it and delete the old one from the repository root (`rmdir /s /q .azurite` in cmd, `rm -rf .azurite` in Git Bash).

## Option 3: Docker Compose

Only if Docker Desktop (or another Docker engine with Compose v2) is already installed and running. Installing Docker Desktop on Windows requires admin rights.

From the repository root:

```shell
docker compose up -d
```

This starts two services from `compose.yaml`:

| Service | What it does |
|---|---|
| `azurite` | Queue emulator on `localhost:10001`. Data lives in the `azurite-data` volume. |
| `azurite-init` | One-shot job that creates `queue01` and `queue02`, then exits. |

The first run downloads the Azure CLI image (about 1 GB), so `azurite-init` can take a while. Check that it finished:

```shell
docker compose logs azurite-init
```

It must show `Queue queue01 ready` and `Queue queue02 ready`.

```shell
docker compose down        # stop, keep messages
docker compose down -v     # stop and delete all data (start from scratch)
```

## Configure the application

All options expose the queue endpoint at `http://127.0.0.1:10001/devstoreaccount1`. The `local` profile (`src/main/resources/application-local.yml`) is already configured for it:

| Property | Value |
|---|---|
| `app.azure.storage.queues.queue01.name` | `queue01` |
| `app.azure.storage.queues.queue01.connection-string` | `UseDevelopmentStorage=true` |
| `app.azure.storage.queues.queue02.name` | `queue02` |
| `app.azure.storage.queues.queue02.connection-string` | `UseDevelopmentStorage=true` |

To run with the default profile instead, set the environment variables used by `application.yml`:

```
QUEUE01_NAME=queue01
QUEUE01_CONNECTION_STRING=UseDevelopmentStorage=true
QUEUE02_NAME=queue02
QUEUE02_CONNECTION_STRING=UseDevelopmentStorage=true
ENCRYPTION_KEY=<base64 of 32 bytes, e.g. from: openssl rand -base64 32>
```

## Run and try the flow

```shell
mvn quarkus:dev -Dquarkus.profile=local
```

With the Maven `local` profile, set the variable on the same line and keep `-Dquarkus.profile=local`; without it the Maven profile starts `local,mock-queue`, which does not use Azurite (see the README for cmd and PowerShell):

```shell
ENABLE_MAVEN_LOCAL_PROFILE=true mvn quarkus:dev -Dquarkus.profile=local
```

The `local` profile also starts WireMock stubs of API Procesor and the auth server on port 8089, so no other service is needed.

Send a valid row to `queue01`, peek `queue02`, then send an invalid row (two fields instead of three) and peek again (works in cmd and Git Bash; the fields are separated by `|`):

```shell
az storage message put -q queue01 --content "CUST-001|12345678|4111111111111111" --only-show-errors
az storage message peek -q queue02 --only-show-errors --query "[].content" -o tsv
az storage message put -q queue01 --content "CUST-001|12345678" --only-show-errors
az storage message peek -q queue02 --only-show-errors --query "[].content" -o tsv
```

For the valid row the application logs `Message processed with status PROCESSED and sent to Kafka` and the `[mock] Kafka record sent to topic ...` line, with the document and card numbers encrypted; `queue02` stays empty, so the first `peek` prints nothing. The invalid row is diverted: the application logs `Message diverted to the failed-message queue: invalid message: ...` and the last `peek` prints `CUST-001|12345678`, the original text unchanged. `queue02` only receives failed messages. See [api-procesor-client.md](api-procesor-client.md).

## Clients

Three ways to inspect and manage the local queues, from most visual to most scriptable.

### Client 1: Azure Storage Explorer (GUI)

Microsoft's free desktop app for Azure Storage. It supports Azurite natively and covers queues, blobs and tables.

#### Install without admin rights

1. Download the Windows installer from <https://azure.microsoft.com/products/storage/storage-explorer/>.
2. Run it. When the setup asks for the install mode, choose **Install for me only**. The app installs under your user profile, so no admin rights are needed.

Current versions require 64-bit Windows.

#### Connect to Azurite

1. Start Azurite first. Storage Explorer does not start it for you.
2. In the left tree, open **Local & Attached → Storage Accounts → Emulator (Default Ports) → Queues**.

If that node is missing, click **Connect** (plug icon), choose **Local storage emulator**, keep the default ports and finish the wizard.

#### What you can do

Select a queue to see its messages. From the toolbar you can add a message, view a message's content and dequeue count, dequeue the first message, and clear the queue. Right-click **Queues** to create or delete queues.

### Client 2: Azure CLI (`az storage`)

Best for scripts and quick checks from the terminal. Every command below was verified against Azurite 3.38 with Azure CLI 2.76, both in cmd and in Git Bash. They assume `AZURE_STORAGE_CONNECTION_STRING` is set (see [Azurite connection string](#azurite-connection-string)).

The commands use double quotes, which work in both cmd and Bash. In PowerShell, quoting rules for native commands differ, especially for JSON content; prefer cmd or Git Bash for these commands.

#### Queues

| Task | Command |
|---|---|
| Create a queue | `az storage queue create -n queue01 --only-show-errors` |
| List queues | `az storage queue list --only-show-errors --query "[].name" -o tsv` |
| Check that a queue exists | `az storage queue exists -n queue01 --only-show-errors -o tsv` |
| Delete a queue | `az storage queue delete -n queue01 --only-show-errors` |

#### Messages

| Task | Command |
|---|---|
| Send a message | `az storage message put -q queue01 --content "CUST-001\|12345678\|4111111111111111" --only-show-errors` |
| Send a message that stays hidden for 30 s and expires in 1 h | `az storage message put -q queue01 --content "CUST-002\|87654321\|4111111111111111" --visibility-timeout 30 --time-to-live 3600 --only-show-errors` |
| Look at up to 32 visible messages without consuming them | `az storage message peek -q queue01 --num-messages 32 --only-show-errors --query "[].{id:id,dequeueCount:dequeueCount,content:content}" -o table` |
| Count visible messages (maximum 32) | `az storage message peek -q queue01 --num-messages 32 --only-show-errors --query "length(@)" -o tsv` |
| Receive a message and hide it for 60 s (what the consumer does) | `az storage message get -q queue01 --visibility-timeout 60 --only-show-errors -o json` |
| Delete all messages | `az storage message clear -q queue01 --only-show-errors` |

`peek` never changes the queue: `dequeueCount` stays the same and no `popReceipt` is returned. `get` increments `dequeueCount` and returns the `popReceipt` that `update` and `delete` need.

There is no command for the exact number of messages: `az storage queue metadata show` returns only user metadata. Use the `peek` count above (it stops at 32 and ignores hidden messages) or Storage Explorer.

#### Delete, update or release a received message

`update` and `delete` need the `id` and `popReceipt` returned by `get`. Every `update` returns a **new** `popReceipt`; the previous one stops working.

In **cmd** (typed in the terminal; inside a `.cmd` or `.bat` file, write `%%a` and `%%b` instead of `%a` and `%b`):

```bat
:: Receive one message and keep its id and popReceipt
for /f "tokens=1,2" %a in ('az storage message get -q queue01 --visibility-timeout 60 --only-show-errors --query "[0].{id:id,pop:popReceipt}" -o tsv') do set "ID=%a" & set "POP=%b"

:: Make it visible again immediately (simulates a failed attempt)
az storage message update -q queue01 --id %ID% --pop-receipt %POP% --visibility-timeout 0 --only-show-errors

:: Or keep it hidden and capture the new popReceipt
for /f %a in ('az storage message update -q queue01 --id %ID% --pop-receipt %POP% --visibility-timeout 60 --only-show-errors --query popReceipt -o tsv') do set "POP=%a"

:: Delete it for good (what the consumer does after a successful process)
az storage message delete -q queue01 --id %ID% --pop-receipt %POP% --only-show-errors
```

In **Git Bash**:

```shell
# Receive one message and keep its id and popReceipt
read -r ID POP < <(az storage message get -q queue01 --visibility-timeout 60 --only-show-errors \
  --query "[0].{id:id,pop:popReceipt}" -o tsv | tr -d '\r')

# Make it visible again immediately (simulates a failed attempt)
az storage message update -q queue01 --id "$ID" --pop-receipt "$POP" --visibility-timeout 0 --only-show-errors

# Or keep it hidden and capture the new popReceipt
POP=$(az storage message update -q queue01 --id "$ID" --pop-receipt "$POP" \
  --visibility-timeout 60 --only-show-errors --query popReceipt -o tsv | tr -d '\r')

# Delete it for good (what the consumer does after a successful process)
az storage message delete -q queue01 --id "$ID" --pop-receipt "$POP" --only-show-errors
```

Two details matter in Git Bash on Windows:

- Query an object (`{id:id,pop:popReceipt}`), not a list. With `-o tsv` a list prints one value per line and `read` only gets the first one.
- `az` on Windows ends lines with `\r\n`. Without `tr -d '\r'` the `popReceipt` keeps a trailing `\r`, the request signature no longer matches, and Azurite answers `Authentication failure`. cmd's `for /f` drops the `\r` by itself.

### Client 3: VS Code Azure Storage extension

If you work in VS Code, Microsoft's [Azure Storage extension](https://marketplace.visualstudio.com/items?itemName=ms-azuretools.vscode-azurestorage) (`ms-azuretools.vscode-azurestorage`) can browse the emulator from the editor. Open the Azure view and go to **Workspace → Attached Storage Accounts → Local Emulator**, or use **Attach Storage Account → Attach to a local emulator** with the default ports.

This option was not verified for this project. Use Storage Explorer or the CLI if the extension does not show the queues.

IntelliJ is not listed because the storage browser in Azure Toolkit for IntelliJ is deprecated. From IntelliJ, use Storage Explorer or the CLI.
