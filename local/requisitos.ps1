<#
.SYNOPSIS
  Instala o que o servidor local de Tales of Pirates precisa. Pula o que já existe.
  -Sim: não pede confirmação.
#>
param([switch]$Sim, [string]$SqlAdmin)

$ErrorActionPreference = 'Stop'
$SqlUrl = 'https://download.microsoft.com/download/3/8/d/38de7036-2433-4207-8eae-06e247e17b25/SQLEXPR_x64_ENU.exe'
$SqlHash = '2E61C8BBDE6021F9026C54AD9DB4BBB1227E68761D4C00A6A50A2C70FE7AFE05'

$DirectXUrl = 'https://download.microsoft.com/download/8/4/A/84A35BF1-DAFE-4AE8-82AF-AD2AE20B6B14/directx_Jun2010_redist.exe'
$DirectXHash = '053F76DCBB28802E23341B6A787E3B0791C0FA5C8D4D011B1044172DBF89C73B'

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
# Guardado antes de elevar: é este usuário que o jogo usa para entrar no banco.
if (-not $SqlAdmin) { $SqlAdmin = $identity.Name }

function Test-Sql { Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Services\MSSQLSERVER' }
function Test-Odbc { Test-Path 'HKLM:\SOFTWARE\ODBC\ODBCINST.INI\ODBC Driver 17 for SQL Server' }
function Test-DirectX { Test-Path "$env:SystemRoot\System32\d3dx9_43.dll" }
function Test-DotNet([string]$Framework) {
    $dotnet = Get-Command dotnet -ErrorAction SilentlyContinue
    $exe = if ($dotnet) { $dotnet.Source } else { "$env:ProgramFiles\dotnet\dotnet.exe" }
    (Test-Path $exe) -and [bool]((& $exe --list-runtimes) -match "^$([regex]::Escape($Framework)) 10\.")
}

function Install-WithWinget([string]$Id) {
    winget install --id $Id --exact --source winget --silent --accept-source-agreements --accept-package-agreements
}

function Get-VerifiedFile([string]$Url, [string]$Hash) {
    $file = Join-Path $env:TEMP (Split-Path $Url -Leaf)
    if (-not (Test-Path $file) -or (Get-FileHash $file -Algorithm SHA256).Hash -ne $Hash) {
        Write-Host '  Baixando da Microsoft...'
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest $Url -OutFile $file -UseBasicParsing
        if ((Get-FileHash $file -Algorithm SHA256).Hash -ne $Hash) {
            Remove-Item $file
            throw 'O arquivo baixado veio diferente do esperado e foi descartado.'
        }
    }
    $file
}

function Install-DirectX {
    # O pacote do winget é MSIX e não instala a d3dx9_43.dll no sistema.
    $file = Get-VerifiedFile $DirectXUrl $DirectXHash
    $folder = Join-Path $env:TEMP 'top-directx'
    Start-Process $file -ArgumentList '/Q', '/C', "/T:`"$folder`"" -Wait
    $process = Start-Process (Join-Path $folder 'DXSETUP.exe') -ArgumentList '/silent' -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "O DirectX falhou (código $($process.ExitCode))." }
    Remove-Item $folder -Recurse -ErrorAction SilentlyContinue
    Remove-Item $file -ErrorAction SilentlyContinue
}

function Assert-SectorSize {
    # O SQL Server não inicia em discos que informam setor maior que 4 KB (comum em alguns NVMe no Windows 11).
    $line = fsutil fsinfo sectorinfo $env:SystemDrive | Select-String 'PhysicalBytesPerSectorForAtomicity\s*:\s*(\d+)'
    if ($line -and [int]$line.Matches[0].Groups[1].Value -gt 4096) {
        throw "O disco $env:SystemDrive informa setor de $($line.Matches[0].Groups[1].Value) bytes, e o SQL Server não inicia assim. " +
            'Nada do SQL Server foi instalado. Veja: https://learn.microsoft.com/troubleshoot/sql/database-engine/database-file-operations/troubleshoot-os-4kb-disk-sector-size'
    }
}

function Install-Sql {
    Assert-SectorSize
    $file = Get-VerifiedFile $SqlUrl $SqlHash
    Write-Host '  Instalando (leva alguns minutos)...'
    $arguments = '/IACCEPTSQLSERVERLICENSETERMS', '/Q', '/ACTION=Install', '/FEATURES=SQLEngine', '/INSTANCEID=MSSQLSERVER',
        '/INSTANCENAME=MSSQLSERVER', '/UPDATEENABLED=FALSE', "/SQLSYSADMINACCOUNTS=`"$SqlAdmin`""
    $process = Start-Process $file -ArgumentList $arguments -Wait -PassThru
    if ($process.ExitCode -notin 0, 3010) {
        throw "O SQL Server falhou (código $($process.ExitCode)). Log: $env:ProgramFiles\Microsoft SQL Server\160\Setup Bootstrap\Log\Summary.txt"
    }
    Remove-Item $file -ErrorAction SilentlyContinue
    if ($process.ExitCode -eq 3010) { Write-Warning 'O Windows pediu para reiniciar antes de usar o SQL Server.' }
}

$items = @(
    @{ Name = 'SQL Server 2022 Express (instância padrão)'; Test = { Test-Sql };     Install = { Install-Sql } }
    @{ Name = 'ODBC Driver 17 for SQL Server';              Test = { Test-Odbc };    Install = { Install-WithWinget 'Microsoft.msodbcsql.17' } }
    @{ Name = '.NET Runtime 10';                            Test = { Test-DotNet 'Microsoft.NETCore.App' };    Install = { Install-WithWinget 'Microsoft.DotNet.Runtime.10' } }
    @{ Name = 'ASP.NET Core Runtime 10';                    Test = { Test-DotNet 'Microsoft.AspNetCore.App' }; Install = { Install-WithWinget 'Microsoft.DotNet.AspNetCore.10' } }
    @{ Name = 'DirectX End-User Runtime';                   Test = { Test-DirectX }; Install = { Install-DirectX } }
)

$failed = $false
try {
    $missing = @($items | Where-Object { -not (& $_.Test) })
    if (-not $missing) { Write-Host 'Já está tudo instalado.' -ForegroundColor Green; exit 0 }

    $isAdmin = ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) {
        Write-Host 'Será instalado:'
        $missing | ForEach-Object { Write-Host "  - $($_.Name)" }
        Write-Host "`nContinuar significa aceitar as licenças da Microsoft para esses programas."
        if (-not $Sim -and (Read-Host 'Continuar? (S/N)') -notmatch '^[sS]') { Write-Host 'Cancelado.'; exit 0 }
        Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Sim -SqlAdmin `"$SqlAdmin`""
        Write-Host 'A instalação continua na janela de administrador.'
        exit 0
    }

    if (-not $Sim) {
        Write-Host 'Será instalado:'
        $missing | ForEach-Object { Write-Host "  - $($_.Name)" }
        Write-Host "`nContinuar significa aceitar as licenças da Microsoft para esses programas."
        if ((Read-Host 'Continuar? (S/N)') -notmatch '^[sS]') { Write-Host 'Cancelado.'; exit 0 }
    }

    foreach ($item in $items) {
        if (& $item.Test) { Write-Host "$($item.Name): OK"; continue }
        Write-Host "$($item.Name): instalando..." -ForegroundColor Cyan
        try {
            & $item.Install | Out-Host
            if (& $item.Test) { Write-Host "$($item.Name): OK" -ForegroundColor Green }
            else { $failed = $true; Write-Host "$($item.Name): não consegui confirmar a instalação." -ForegroundColor Red }
        }
        catch { $failed = $true; Write-Host "$($item.Name): $($_.Exception.Message)" -ForegroundColor Red }
    }
}
catch { $failed = $true; Write-Host "Erro: $($_.Exception.Message)" -ForegroundColor Red }

if ($failed) { Write-Host "`nAlgo falhou. Corrija e rode de novo: o que já foi instalado é pulado." -ForegroundColor Yellow }
else { Write-Host "`nPronto. Agora rode: top.cmd setup" -ForegroundColor Green }
if ($PSBoundParameters.ContainsKey('SqlAdmin')) { Read-Host 'Enter para fechar' | Out-Null }
exit [int]$failed
