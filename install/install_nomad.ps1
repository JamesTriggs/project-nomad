# Project N.O.M.A.D. - Windows Installation Script
# PowerShell equivalent of install_nomad.sh (simplified for Windows/Docker Desktop)

#Requires -Version 5.1

$ErrorActionPreference = "Stop"

# -- Configuration --
$NomadDir = "C:\project-nomad"
$ComposeUrl = "https://raw.githubusercontent.com/Crosstalk-Solutions/project-nomad/refs/heads/main/install/management_compose.yaml"

# -- Helper functions --

function Write-Step { param([string]$Message) Write-Host "`n>> $Message" -ForegroundColor Cyan }
function Write-OK   { param([string]$Message) Write-Host "   [OK] $Message" -ForegroundColor Green }
function Write-Warn { param([string]$Message) Write-Host "   [WARN] $Message" -ForegroundColor Yellow }
function Write-Fail { param([string]$Message) Write-Host "   [FAIL] $Message" -ForegroundColor Red }

function New-RandomPassword {
    param([int]$Length = 32)
    $chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
    -join (1..$Length | ForEach-Object { $chars[(Get-Random -Maximum $chars.Length)] })
}

# -- Pre-flight checks --

Write-Host ""
Write-Host "=======================================" -ForegroundColor Green
Write-Host "  Project N.O.M.A.D. Windows Installer" -ForegroundColor Green
Write-Host "=======================================" -ForegroundColor Green
Write-Host ""

# Check Docker is available
Write-Step "Checking for Docker..."
$dockerVersion = $null
try { $dockerVersion = docker version --format "{{.Server.Version}}" 2>$null } catch {}
if (-not $dockerVersion) {
    Write-Fail "Docker is not installed or not running."
    Write-Host "   Please install Docker Desktop for Windows from https://www.docker.com/products/docker-desktop/"
    Write-Host "   Make sure Docker Desktop is running before re-running this script."
    exit 1
}
Write-OK "Docker $dockerVersion detected."

# Check Docker Compose v2
Write-Step "Checking for Docker Compose..."
try { docker compose version 2>$null | Out-Null } catch {}
if ($LASTEXITCODE -ne 0) {
    Write-Fail "Docker Compose v2 not available. Please update Docker Desktop."
    exit 1
}
Write-OK "Docker Compose v2 available."

# -- Confirmation --

Write-Host ""
Write-Host "This script will install Project N.O.M.A.D. to: $NomadDir" -ForegroundColor Yellow
Write-Host "If you already have an installation there, existing config may be overwritten." -ForegroundColor Yellow
Write-Host ""
$confirm = Read-Host "Continue with installation? (y/N)"
if ($confirm -notin @("y", "Y")) {
    Write-Host "Installation cancelled."
    exit 0
}

# -- License acceptance --

Write-Host ""
Write-Host "License Agreement & Terms of Use" -ForegroundColor Cyan
Write-Host "________________________________"
Write-Host ""
Write-Host "Project N.O.M.A.D. is licensed under the Apache License 2.0."
Write-Host "Full license: https://www.apache.org/licenses/LICENSE-2.0"
Write-Host ""
$license = Read-Host "I have read and accept the License Agreement & Terms of Use (y/N)"
if ($license -notin @("y", "Y")) {
    Write-Host "License not accepted. Installation cannot continue."
    exit 1
}

# -- Create directories --

Write-Step "Creating installation directories..."
$dirs = @(
    $NomadDir,
    "$NomadDir\storage\logs",
    "$NomadDir\mysql",
    "$NomadDir\redis"
)
foreach ($dir in $dirs) {
    if (-not (Test-Path $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        Write-OK "Created $dir"
    } else {
        Write-OK "$dir already exists"
    }
}

# Create empty log file
$logFile = "$NomadDir\storage\logs\admin.log"
if (-not (Test-Path $logFile)) {
    New-Item -ItemType File -Path $logFile -Force | Out-Null
}

# -- Download compose file --

Write-Step "Downloading docker compose file..."
$composeFilePath = "$NomadDir\compose.yml"
try {
    Invoke-WebRequest -Uri $ComposeUrl -OutFile $composeFilePath -UseBasicParsing
    Write-OK "Compose file downloaded to $composeFilePath"
} catch {
    Write-Fail "Failed to download compose file: $_"
    exit 1
}

# -- Generate secrets --

Write-Step "Generating secure credentials..."
$appKey = New-RandomPassword
$dbRootPassword = New-RandomPassword
$dbUserPassword = New-RandomPassword
Write-OK "Credentials generated."

# -- Detect local IP --

Write-Step "Detecting local IP address..."
$localIp = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object {
    $_.IPAddress -ne "127.0.0.1" -and $_.PrefixOrigin -ne "WellKnown"
} | Select-Object -First 1).IPAddress

if (-not $localIp) { $localIp = "localhost" }
Write-OK "Using $localIp"

# -- If previous MySQL data exists, remove it (credentials must match) --

if (Test-Path "$NomadDir\mysql\*") {
    Write-Warn "Removing existing MySQL data directory to ensure credentials match..."
    Remove-Item -Recurse -Force "$NomadDir\mysql\*"
}

# -- Configure compose file --

Write-Step "Configuring compose file..."
$composeContent = Get-Content $composeFilePath -Raw

$composeContent = $composeContent -replace "URL=replaceme", "URL=http://${localIp}:8080"
$composeContent = $composeContent -replace "APP_KEY=replaceme", "APP_KEY=$appKey"
$composeContent = $composeContent -replace "DB_PASSWORD=replaceme", "DB_PASSWORD=$dbUserPassword"
$composeContent = $composeContent -replace "MYSQL_ROOT_PASSWORD=replaceme", "MYSQL_ROOT_PASSWORD=$dbRootPassword"
$composeContent = $composeContent -replace "MYSQL_PASSWORD=replaceme", "MYSQL_PASSWORD=$dbUserPassword"

$composeContent | Set-Content $composeFilePath -NoNewline
Write-OK "Compose file configured."

# -- Write .env file for Windows-specific overrides --

Write-Step "Writing .env file with Windows defaults..."
$envLines = @(
    "# Windows-specific overrides for Project N.O.M.A.D.",
    "# These values are used by docker compose to substitute variables in compose.yml",
    "NOMAD_DATA_PATH=C:/project-nomad",
    "DOCKER_SOCKET=//./pipe/docker_engine"
)
$envLines -join "`n" | Set-Content "$NomadDir\.env" -NoNewline
Write-OK ".env file written to $NomadDir\.env"

# -- Start containers --

Write-Step "Starting Project N.O.M.A.D. containers..."
try {
    docker compose -p project-nomad -f $composeFilePath --env-file "$NomadDir\.env" up -d
    if ($LASTEXITCODE -ne 0) { throw "docker compose up failed" }
    Write-OK "Containers started successfully."
} catch {
    Write-Fail "Failed to start containers: $_"
    Write-Host "   You can try manually: docker compose -p project-nomad -f $composeFilePath --env-file `"$NomadDir\.env`" up -d"
    exit 1
}

# -- Success --

Write-Host ""
Write-Host "=======================================" -ForegroundColor Green
Write-Host "  Installation Complete!" -ForegroundColor Green
Write-Host "=======================================" -ForegroundColor Green
Write-Host ""
Write-Host "Installation directory: $NomadDir" -ForegroundColor Cyan
Write-Host ""
Write-Host "Access the admin interface at:" -ForegroundColor Cyan
Write-Host "  http://localhost:8080" -ForegroundColor White
Write-Host "  http://${localIp}:8080" -ForegroundColor White
Write-Host ""
Write-Host "To start/stop containers later, use the PowerShell scripts in the install/ directory:" -ForegroundColor Cyan
Write-Host "  .\start_nomad.ps1" -ForegroundColor White
Write-Host "  .\stop_nomad.ps1" -ForegroundColor White
Write-Host ""
Write-Host "Thank you for supporting Project N.O.M.A.D.!" -ForegroundColor Green
