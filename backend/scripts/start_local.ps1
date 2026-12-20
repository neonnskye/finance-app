<#
.SYNOPSIS
    Starts the Dhare standalone SMS interpretation backend locally in loopback mode.
.DESCRIPTION
    Loads optional key/value pairs from backend/.env (when present and not already
    set in the current process environment), enforces safe local defaults, and
    launches `dart run bin/server.dart`. Never stores or prints secrets.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$backendRoot = Split-Path -Parent $PSScriptRoot
$envFile = Join-Path $backendRoot '.env'

if (Test-Path $envFile) {
    Get-Content $envFile | ForEach-Object {
        $line = $_.Trim()
        if ($line.Length -eq 0 -or $line.StartsWith('#')) {
            return
        }
        $eqIndex = $line.IndexOf('=')
        if ($eqIndex -le 0) {
            return
        }
        $key = $line.Substring(0, $eqIndex).Trim()
        $val = $line.Substring($eqIndex + 1).Trim()
        if (($val.StartsWith('"') -and $val.EndsWith('"')) -or
            ($val.StartsWith("'") -and $val.EndsWith("'"))) {
            if ($val.Length -ge 2) {
                $val = $val.Substring(1, $val.Length - 2)
            }
        }
        $existing = [Environment]::GetEnvironmentVariable($key, 'Process')
        if ([string]::IsNullOrEmpty($existing) -and -not [string]::IsNullOrEmpty($val)) {
            [Environment]::SetEnvironmentVariable($key, $val, 'Process')
        }
    }
}

if ([string]::IsNullOrWhiteSpace($env:DHARE_BACKEND_ENV)) {
    $env:DHARE_BACKEND_ENV = 'development'
}
if ([string]::IsNullOrWhiteSpace($env:DHARE_BACKEND_HOST)) {
    $env:DHARE_BACKEND_HOST = '127.0.0.1'
}
if ([string]::IsNullOrWhiteSpace($env:DHARE_BACKEND_PORT)) {
    $env:DHARE_BACKEND_PORT = '8080'
}
if ([string]::IsNullOrWhiteSpace($env:DHARE_BACKEND_DB_PATH)) {
    $env:DHARE_BACKEND_DB_PATH = 'data/dhare_backend.sqlite'
}

$hasApiKey = -not [string]::IsNullOrWhiteSpace($env:NARAROUTER_API_KEY)
$hasClientToken = -not [string]::IsNullOrWhiteSpace($env:DHARE_BACKEND_CLIENT_TOKEN)

Write-Host "Starting Dhare Backend (env=$($env:DHARE_BACKEND_ENV), host=$($env:DHARE_BACKEND_HOST), port=$($env:DHARE_BACKEND_PORT), db=$($env:DHARE_BACKEND_DB_PATH))"
Write-Host "Credentials configured: NARAROUTER_API_KEY=$hasApiKey, DHARE_BACKEND_CLIENT_TOKEN=$hasClientToken"

if (-not $hasApiKey) {
    Write-Warning 'NARAROUTER_API_KEY is unset. Health check will run, but live interpretation requests will return 503 missingCredentials.'
}
if (-not $hasClientToken) {
    Write-Warning 'DHARE_BACKEND_CLIENT_TOKEN is unset. Recommended for local testing and mandatory in production or LAN mode.'
}

Push-Location $backendRoot
try {
    dart run bin/server.dart
} finally {
    Pop-Location
}
