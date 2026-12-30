<#
.SYNOPSIS
  Configura o banco e controla os servidores locais de Tales of Pirates.

.DESCRIPTION
  top.cmd setup   verifica pré-requisitos, cria os bancos e a conta admin/admin
  top.cmd start   liga o SQL Server e os servidores e abre o jogo (-NoClient não abre o jogo)
  top.cmd stop    fecha o jogo, encerra os servidores salvando os personagens e desliga o SQL Server
  top.cmd status  mostra o que está rodando

  O SQL Server fica com início manual: só roda entre o start e o stop. Ligar e
  desligar o serviço pede confirmação de administrador.

  Pastas esperadas, lado a lado: Client, server, databases, mssql e local
  (é o resultado de extrair os dois pacotes da release na mesma pasta).
#>
param(
    [Parameter(Position = 0)]
    [ValidateSet('setup', 'start', 'stop', 'status')]
    [string]$Action = 'status',
    [switch]$NoClient
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot

# Ordem importa: cada servidor conecta nos anteriores.
$Servers = @(
    @{ Name = 'AccountServer'; Exe = 'server\AccountServer\Corsairs.AccountServer.exe'; Ports = @(1978) }
    @{ Name = 'GroupServer';   Exe = 'server\GroupServer\Corsairs.GroupServer.exe';     Ports = @(1975) }
    @{ Name = 'GateServer';    Exe = 'server\GateServer\Corsairs.GateServer.exe';       Ports = @(1971, 1973) }
    @{ Name = 'GameServer';    Exe = 'server\GameServer\GameServer.exe';                Ports = @(); Arguments = 'GameServer00.cfg' }
)
$ClientExe = 'Client\system\Game.exe'

function Get-ManagedProcess([string]$RelativeExe) {
    $full = Join-Path $Root $RelativeExe
    $name = [IO.Path]::GetFileNameWithoutExtension($full)
    Get-Process -Name $name -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $full }
}

function Open-Sql {
    # O GameServer tem "localhost" e autenticação do Windows fixos no código.
    $connection = New-Object System.Data.SqlClient.SqlConnection 'Server=localhost;Database=master;Integrated Security=True;Connect Timeout=10'
    $connection.Open()
    $connection
}

function Invoke-Elevated([string]$Code) {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $isAdmin = ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes("`$ErrorActionPreference = 'Stop'; try { $Code } catch { exit 1 }"))
    $options = @{ FilePath = 'powershell.exe'; ArgumentList = '-NoProfile', '-EncodedCommand', $encoded; WindowStyle = 'Hidden'; Wait = $true; PassThru = $true }
    if (-not $isAdmin) { $options.Verb = 'RunAs' }
    try { $process = Start-Process @options }
    catch { throw 'A permissão de administrador foi recusada.' }
    if ($process.ExitCode -ne 0) { throw 'O Windows não conseguiu alterar o serviço do SQL Server.' }
}

function Start-SqlService {
    $service = Get-Service MSSQLSERVER -ErrorAction SilentlyContinue
    if (-not $service) { return }   # Test-Prerequisites explica o que falta
    if ($service.Status -eq 'Running' -and $service.StartType -eq 'Manual') { return }

    Write-Host 'Ligando o SQL Server (o Windows vai pedir permissão)...'
    Invoke-Elevated ("Set-Service MSSQLSERVER -StartupType Manual; " +
        "if (Get-Service SQLTELEMETRY -ErrorAction SilentlyContinue) { Set-Service SQLTELEMETRY -StartupType Manual }; " +
        "Start-Service MSSQLSERVER")

    # O serviço aparece como ligado antes de aceitar conexões.
    $deadline = (Get-Date).AddSeconds(60)
    while ($true) {
        try { (Open-Sql).Dispose(); return }
        catch { if ((Get-Date) -gt $deadline) { return } }
        Start-Sleep -Seconds 1
    }
}

function Stop-SqlService {
    $running = @(Get-Service MSSQLSERVER, SQLTELEMETRY -ErrorAction SilentlyContinue | Where-Object { $_.Status -ne 'Stopped' })
    if (-not $running) { return }
    Write-Host 'Desligando o SQL Server (o Windows vai pedir permissão)...'
    try { Invoke-Elevated "Get-Service MSSQLSERVER, SQLTELEMETRY -ErrorAction SilentlyContinue | Stop-Service -Force" }
    catch { throw "Os servidores do jogo foram encerrados, mas o SQL Server continua ligado. $($_.Exception.Message)" }
}

function Invoke-Sql($Connection, [string]$Sql) {
    $command = $Connection.CreateCommand()
    $command.CommandText = $Sql
    $command.CommandTimeout = 120
    $command.ExecuteScalar()
}

function Invoke-SqlFile($Connection, [string]$RelativePath) {
    Write-Host "  $RelativePath"
    $text = [IO.File]::ReadAllText((Join-Path $Root $RelativePath))
    foreach ($batch in [regex]::Split($text, '(?im)^[ \t]*GO[ \t]*\r?$')) {
        if ($batch.Trim()) { [void](Invoke-Sql $Connection $batch) }
    }
}

function Test-Prerequisites {
    $missing = @()

    foreach ($path in @($Servers | ForEach-Object { $_.Exe }) + $ClientExe + 'databases\gamedata.sqlite' + 'mssql') {
        if (-not (Test-Path -LiteralPath (Join-Path $Root $path))) {
            $missing += "Não encontrei $path. Extraia os dois pacotes da release (server e client) na mesma pasta."
        }
    }

    $runtimes = @()
    if (Get-Command dotnet -ErrorAction SilentlyContinue) { $runtimes = @(dotnet --list-runtimes) }
    # São dois pacotes: o do ASP.NET Core não traz o .NET Runtime.
    if (-not ($runtimes -match '^Microsoft\.NETCore\.App 10\.')) {
        $missing += '.NET Runtime 10. Instale com: winget install Microsoft.DotNet.Runtime.10'
    }
    if (-not ($runtimes -match '^Microsoft\.AspNetCore\.App 10\.')) {
        $missing += 'ASP.NET Core Runtime 10. Instale com: winget install Microsoft.DotNet.AspNetCore.10'
    }

    # A versão 18 não serve: o nome do driver 17 está fixo no GameServer.
    if (-not (Test-Path 'HKLM:\SOFTWARE\ODBC\ODBCINST.INI\ODBC Driver 17 for SQL Server')) {
        $missing += 'ODBC Driver 17 for SQL Server (x64). Instale com: winget install Microsoft.msodbcsql.17'
    }

    try { (Open-Sql).Dispose() }
    catch {
        $missing += "SQL Server em 'localhost' com autenticação do Windows. O Express serve, mas precisa ser instalado " +
            "como instância padrão (MSSQLSERVER), não SQLEXPRESS. Detalhe: $($_.Exception.InnerException.Message)"
    }

    if ($missing) {
        Write-Host 'Faltam pré-requisitos:' -ForegroundColor Yellow
        $missing | ForEach-Object { Write-Host "  - $_" }
        throw 'Instale o que falta e rode de novo.'
    }
    Write-Host 'Pré-requisitos OK.'
}

function Write-LocalConfig {
    # Sobrepõe o appsettings.json: aceita conexões de jogo só deste computador.
    $settings = @{
        AccountServer = @{ AccountServer = @{ ListenAddress = '127.0.0.1' } }
        GroupServer   = @{ GroupServer = @{ ListenAddress = '127.0.0.1' } }
        GateServer    = @{ Client = @{ Address = '127.0.0.1' } }
    }
    foreach ($name in $settings.Keys) {
        $path = Join-Path $Root "server\$name\appsettings.local.json"
        if (-not (Test-Path -LiteralPath $path)) {
            $settings[$name] | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $path -Encoding Ascii
        }
    }
}

function Initialize-Database {
    $sql = Open-Sql
    try {
        $existing = @('AccountServer', 'GameDB' | Where-Object { (Invoke-Sql $sql "SELECT DB_ID('$_')") -isnot [DBNull] })
        if ($existing.Count -eq 2) {
            Write-Host 'Os bancos já existem; nada foi alterado neles.'
            return
        }
        if ($existing.Count -eq 1) {
            throw "Só o banco $existing existe. Não vou mexer nele: verifique e remova (ou restaure o outro) antes de continuar."
        }

        Write-Host 'Criando os bancos:'
        try {
            Invoke-SqlFile $sql 'mssql\[0]AccountServer.sql'
            Invoke-SqlFile $sql 'mssql\[1]GameDB.sql'
            Invoke-SqlFile $sql 'mssql\[2]Guild.sql'
            Invoke-SqlFile $sql 'mssql\vip.sql'
            # O GameServer usa player_map_masks, que os scripts acima não criam.
            Invoke-SqlFile $sql 'databases\migrate_player_map_masks.sql'
            Invoke-SqlFile $sql 'mssql\[4]Create Account.sql'
        }
        catch {
            # Os dois bancos nasceram nesta execução, então é seguro desfazer.
            foreach ($db in 'AccountServer', 'GameDB') {
                [void](Invoke-Sql $sql "USE master; IF DB_ID('$db') IS NOT NULL BEGIN ALTER DATABASE [$db] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [$db]; END")
            }
            throw
        }
        Write-Host 'Bancos criados. Conta do jogo: admin / admin (GM).'
    }
    finally { $sql.Dispose() }
}

function Wait-Port($Process, [int]$Port, [int]$Seconds = 60) {
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        if ($Process.HasExited) { throw "O processo encerrou sozinho (código $($Process.ExitCode))." }
        if (Get-NetTCPConnection -State Listen -LocalPort $Port -OwningProcess $Process.Id -ErrorAction SilentlyContinue) { return }
        Start-Sleep -Milliseconds 500
    }
    throw "A porta $Port não abriu em $Seconds segundos."
}

function Wait-GameServer($Process, [int]$Seconds = 180) {
    # O GameServer não abre porta: fica pronto quando conecta no GateServer (1971).
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        if ($Process.HasExited) { throw "O processo encerrou sozinho (código $($Process.ExitCode))." }
        if (Get-NetTCPConnection -State Established -RemotePort 1971 -OwningProcess $Process.Id -ErrorAction SilentlyContinue) { return }
        Start-Sleep -Seconds 1
    }
    throw "Não conectou no GateServer em $Seconds segundos."
}

function Start-Servers {
    $running = @($Servers | Where-Object { Get-ManagedProcess $_.Exe })
    if ($running.Count -eq $Servers.Count) { Write-Host 'Os servidores já estão rodando.'; return }
    if ($running.Count -gt 0) { throw 'Só parte dos servidores está rodando. Rode "top.cmd stop" e tente de novo.' }

    foreach ($port in $Servers | ForEach-Object { $_.Ports }) {
        if (Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue) {
            throw "A porta $port já está em uso por outro programa."
        }
    }

    # Depois de uma queda, a conta fica marcada como online e o login é recusado.
    $sql = Open-Sql
    try { [void](Invoke-Sql $sql 'UPDATE AccountServer.dbo.account_login SET login_status = 0 WHERE login_status <> 0') }
    finally { $sql.Dispose() }

    foreach ($server in $Servers) {
        Write-Host "Subindo $($server.Name)..."
        $exe = Join-Path $Root $server.Exe
        $options = @{ FilePath = $exe; WorkingDirectory = (Split-Path -Parent $exe); WindowStyle = 'Minimized'; PassThru = $true }
        if ($server.Arguments) { $options.ArgumentList = $server.Arguments }
        $process = Start-Process @options
        [void]$process.Handle   # sem isto, ExitCode vem vazio
        try {
            foreach ($port in $server.Ports) { Wait-Port $process $port }
            if ($server.Name -eq 'GameServer') { Wait-GameServer $process }
        }
        catch {
            throw "$($server.Name) não subiu: $($_.Exception.Message) Veja os logs em $(Split-Path -Parent $exe) e rode `"top.cmd stop`"."
        }
    }
    Write-Host 'Servidores no ar.' -ForegroundColor Green
}

function Send-CtrlC([int]$ProcessId) {
    # Em outro processo, porque exige trocar o console de quem envia.
    $code = @"
Add-Type -Namespace Native -Name Console -MemberDefinition '
[DllImport("kernel32.dll")] public static extern bool FreeConsole();
[DllImport("kernel32.dll")] public static extern bool AttachConsole(uint pid);
[DllImport("kernel32.dll")] public static extern bool SetConsoleCtrlHandler(System.IntPtr handler, bool add);
[DllImport("kernel32.dll")] public static extern bool GenerateConsoleCtrlEvent(uint type, uint group);'
[void][Native.Console]::FreeConsole()
if ([Native.Console]::AttachConsole($ProcessId)) {
    [void][Native.Console]::SetConsoleCtrlHandler([IntPtr]::Zero, `$true)
    [void][Native.Console]::GenerateConsoleCtrlEvent(0, 0)
    Start-Sleep -Milliseconds 500
}
"@
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
    Start-Process powershell.exe -ArgumentList '-NoProfile', '-EncodedCommand', $encoded -WindowStyle Hidden -Wait
}

function Stop-All {
    foreach ($client in @(Get-ManagedProcess $ClientExe)) {
        Write-Host 'Fechando o jogo...'
        [void]$client.CloseMainWindow()
        if (-not $client.WaitForExit(10000)) { Write-Warning 'O jogo não fechou sozinho; encerrando.'; $client.Kill() }
    }

    # Ordem inversa: o GameServer salva os personagens antes de os outros saírem.
    for ($i = $Servers.Count - 1; $i -ge 0; $i--) {
        foreach ($process in @(Get-ManagedProcess $Servers[$i].Exe)) {
            Write-Host "Encerrando $($Servers[$i].Name)..."
            Send-CtrlC $process.Id
            if (-not $process.WaitForExit(30000)) {
                Write-Warning "$($Servers[$i].Name) não encerrou em 30 segundos; forçando."
                $process.Kill()
                [void]$process.WaitForExit(5000)
            }
        }
    }
    Stop-SqlService
    Write-Host 'Tudo encerrado.'
}

function Show-Status {
    $service = Get-Service MSSQLSERVER -ErrorAction SilentlyContinue
    $state = if (-not $service) { 'não instalado' } elseif ($service.Status -eq 'Running') { 'rodando' } else { 'parado' }
    Write-Host ('{0,-14} {1}' -f 'SQL Server', $state)
    foreach ($item in $Servers + @{ Name = 'Jogo'; Exe = $ClientExe }) {
        $process = Get-ManagedProcess $item.Exe | Select-Object -First 1
        $state = if ($process) { "rodando (PID $($process.Id))" } else { 'parado' }
        Write-Host ('{0,-14} {1}' -f $item.Name, $state)
    }
}

try {
    switch ($Action) {
        'setup' {
            Start-SqlService
            Test-Prerequisites
            Write-LocalConfig
            Initialize-Database
            Write-Host 'Pronto. Agora rode: top.cmd start' -ForegroundColor Green
        }
        'start' {
            Start-SqlService
            Test-Prerequisites
            Start-Servers
            if (-not $NoClient -and -not (Get-ManagedProcess $ClientExe)) {
                Start-Process -FilePath (Join-Path $Root $ClientExe) -ArgumentList 'pKcfT0PcaX' -WorkingDirectory (Join-Path $Root 'Client')
            }
        }
        'stop' { Stop-All }
        'status' { Show-Status }
    }
}
catch {
    Write-Host "Erro: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
