# Preset otimizado do SuperNova para NVIDIA RTX 3070 Ti (8 GB VRAM, Ampere / wave32)
#
# COMO RODAR (SEMPRE em um PowerShell normal, SEM modo Administrador):
#   Rodar como Administrador faz o driver NVIDIA/D3D12 salvar o cache de shaders em outro
#   perfil/pasta, causando recompilacao e engasgos (stutters) toda vez.
#   Exemplos:
#     powershell -ExecutionPolicy Bypass -File .\scripts\play-3070ti.ps1
#     powershell -ExecutionPolicy Bypass -File .\scripts\play-3070ti.ps1 -Safe
#     powershell -ExecutionPolicy Bypass -File .\scripts\play-3070ti.ps1 -Build diag
#     powershell -ExecutionPolicy Bypass -File .\scripts\play-3070ti.ps1 -Console series-x -More @{VICTORY_TEXTURE_LOW='2'}
#     powershell -ExecutionPolicy Bypass -File .\scripts\play-3070ti.ps1 -More @{VICTORY_PANEL='1'}
#
# WARM-UP DE SHADERS E PIPELINES (rode em PowerShell normal antes da primeira sessao ou
# apos atualizar o driver NVIDIA / recompilar o SuperNova):
#   $env:VICTORY_GAME_DIR  = 'E:\GTA6.Xbox.v1.0.2.1-CYBERLEEK'
#   $env:VICTORY_CACHE_DIR = 'E:\supernova-data\cache'
#   $env:VICTORY_DATA_DIR  = 'E:\supernova-data\data'
#   $env:VICTORY_HOST_WAVE = '32'
#   .\target\release\victory.exe shaders E:\GTA6.Xbox.v1.0.2.1-CYBERLEEK
#   .\target\release\victory.exe warm --used

param(
    [ValidateSet('series-s', 'series-x')][string]$Console = 'series-s',
    [ValidateSet('release', 'diag')][string]$Build = 'release',
    [switch]$Safe,
    [switch]$Log,
    [hashtable]$More = @{},
    [string]$Exe = ''
)

$GameDir  = 'E:\GTA6.Xbox.v1.0.2.1-CYBERLEEK'
$CacheDir = 'E:\supernova-data\cache'
$DataDir  = 'E:\supernova-data\data'

# Garante que os diretorios externos ao repositorio existam.
New-Item -ItemType Directory -Force -Path $CacheDir, $DataDir | Out-Null

# Localiza automaticamente game_scarlett_master.exe (ou o maior .exe em $GameDir).
if ([string]::IsNullOrWhiteSpace($Exe)) {
    $defaultExe = Join-Path $GameDir 'game_scarlett_master.exe'
    if (Test-Path $defaultExe) {
        $Exe = $defaultExe
    } else {
        $found = Get-ChildItem -Path $GameDir -Filter '*.exe' -File -ErrorAction SilentlyContinue |
            Sort-Object Length -Descending | Select-Object -First 1
        if ($found) { $Exe = $found.FullName }
    }
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$victory  = Join-Path $repoRoot "target\$Build\victory.exe"
if (-not (Test-Path $victory)) {
    Write-Host "Executavel nao encontrado: $victory"
    if ($Build -eq 'diag') {
        Write-Host "Compile com: cargo build --profile diag -p victory --features diagnostics"
    } else {
        Write-Host "Compile com: cargo build --release -p victory"
    }
    return
}
if (-not $Exe -or -not (Test-Path $Exe)) {
    Write-Host "Executavel do jogo nao encontrado em $GameDir. Passe com -Exe '<caminho>'."
    return
}

# Configuracoes verificadas no SuperNova para NVIDIA RTX 3070 Ti (8 GB VRAM, wave32):
# - Mantem relay assincrono (VICTORY_RELAY=2 + VICTORY_RELAY_COPY=1) para evitar stalls
#   sincronos CPU<->GPU por submissao.
# - Desliga VICTORY_CARD_AWAKE (loop de compute especifico de clock AMD RX 7900 XTX).
# - Nao define VICTORY_TEXTURE_BUDGET_MB (que burla o limite real de VRAM do DXGI).
# - Usa Series S (1080p), texturas sob demanda e VICTORY_TEXTURE_LOW=1 para impedir
#   spillover de VRAM pelo barramento PCIe.
$settings = @{
    # Pipeline assincrono / throughput
    VICTORY_RELAY                = '2'
    VICTORY_RELAY_COPY           = '1'
    VICTORY_WIDE_BACK            = '1'
    VICTORY_CARD_REHASH_RUNS     = '1'
    VICTORY_JOIN_COPIES          = '1'
    VICTORY_INDIRECT_WINDOW      = '1'
    VICTORY_INDIRECT_BATCH       = '2'
    VICTORY_CARD_STEPS           = '2'
    VICTORY_PLACED_ORDER         = '1'
    VICTORY_COPY_BESIDE          = '1'
    VICTORY_BAKE_TEXTURES_MS     = '2500'
    VICTORY_TEXTURE_NO_WAIT      = '1'
    VICTORY_MAP_THREADS          = '1'
    VICTORY_TITLE_PRIORITIES     = '0'
    VICTORY_SHOW_AFTER           = '1'
    VICTORY_SKIP_PIPELINES       = 'none'
    # Descarta o passe de heat-haze (borroes na agua) e o defrag do decal heap (~5-11 ms de GPU)
    VICTORY_LEAVE_OUT            = '02384a60fda6f2d0,731a39171b568298'

    # Iluminacao ambiente e reflexos sem Ray Tracing:
    # - VICTORY_AMBIENT_SPECULAR=1 aplica reflexo estimado em opacos e teto de ceu no alpha,
    #   deixando a agua (MISS_WATER) refletir o ceu normalmente (como no VIctory-NVIDIA).
    # - VICTORY_WATER_LIGHT (padrao 1) + VICTORY_LDS_INIT_HOIST (padrao 1) habilitam os
    #   volumetricos turquesa da agua sem blocos escuros ao redor de barcos, margens e pontes.
    VICTORY_AMBIENT              = '0.8'
    VICTORY_AMBIENT_AIR          = '1.2'
    VICTORY_AMBIENT_SPECULAR     = '1'
    VICTORY_AMBIENT_SETTLE       = '250,3,2.5'

    # Ajustes NVIDIA Ampere / 8 GB VRAM + 16 GB RAM:
    # - Mantem host::vram_keep ativo (VICTORY_TEXTURE_KEEP nao definido) para nao despejar
    #   dezenas de milhares de texturas durante transicoes/cutscenes enquanto ha >1 GB de VRAM livre.
    VICTORY_CARD_AWAKE           = '0'
    VICTORY_KEEP_FREED           = '0'
    VICTORY_WAIT_RESIDENT        = '0'
    VICTORY_LEVELS_ON_DEMAND     = '1'
    VICTORY_TEXTURE_LOW          = '1'
    VICTORY_RIPE_BLOCKS          = '2'
    VICTORY_TEXTURE_ROOM_PERCENT = '88'
    VICTORY_CARD_BUFFERS_MIN_MB  = '1'
    VICTORY_CARD_BUFFERS_MB      = '896'
    VICTORY_CARD_WINDOWS_MB      = '0'
    VICTORY_WINDOWS_BAR_MB       = '1024'
    VICTORY_TEXTURE_STAGE_MB     = '64'
}

# PCs com 16 GB de RAM ou menos (VIctory-NVIDIA PR #321): recorta as janelas de copias de host
# em grade de 1 MiB (reduz ~800 MB de commit RAM e alivia o throttle de prefetch de texturas).
$ramGb = try { (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).TotalPhysicalMemory / 1GB } catch { 0 }
if ($ramGb -gt 0 -and $ramGb -le 16.5) {
    $settings.VICTORY_WINDOW_KB    = '1024'
    $settings.VICTORY_WINDOW_TAILS = '1'
}

if ($Console -eq 'series-s') {
    $settings.VICTORY_DISPLAY_MODE             = '1920x1080'
    $settings.VICTORY_CARD_ROOM_FOR_TARGETS_MB = '1536'
} else {
    $settings.VICTORY_DISPLAY_MODE             = '2560x1440'
    $settings.VICTORY_CARD_ROOM_FOR_TARGETS_MB = '2560'
}

if ($Build -eq 'diag') {
    $settings.VICTORY_D3D12_DRED = 'light'
} else {
    $settings.VICTORY_LOG = 'warn'
}

if ($Log) {
    $settings.VICTORY_CARD_ACCOUNTING = '1'
    if ($Build -eq 'diag') {
        $settings.VICTORY_GPU_TIMING = '1'
        $settings.VICTORY_COPY_STATS = '1'
        $settings.VICTORY_LOG = 'warn,victory_gpu::host=info,victory_gpu::resource=info,victory_gpu::residency=info,victory_gpu::copystat=info,victory_gpu::shadow=info,victory_gpu::watch=info,victory_gpu::port_journal=info,victory_gpu::port_cbv=info,victory_gpu::ambient=info'
    } else {
        $settings.VICTORY_LOG = 'warn,victory_gpu::host=info,victory_gpu::resource=info,victory_gpu::residency=info,victory_gpu::shadow=info,victory_gpu::watch=info,victory_gpu::port_journal=info,victory_gpu::port_cbv=info,victory_gpu::ambient=info'
    }
}

if ($Safe) {
    $settings.VICTORY_UNDER_WIDE      = '0'
    $settings.VICTORY_LAND_ECHO       = '0'
    $settings.VICTORY_PLACED_ORDER    = '0'
    $settings.VICTORY_COPY_BESIDE     = '0'
    $settings.VICTORY_WAIT_RESIDENT   = '1'
    $settings.VICTORY_CARD_BUFFERS_MB = '512'
    $settings.VICTORY_CARD_WINDOWS_MB = '0'
    $settings.VICTORY_WINDOWS_BAR_MB  = '0'
    $settings.VICTORY_TEXTURE_LOW     = '2'
    $settings.VICTORY_PORT_GUARD      = '0'
    $settings.VICTORY_PORT_JOURNAL    = '0'
} else {
    $settings.VICTORY_THIN            = '1'
    $settings.VICTORY_JOIN_PARTS      = '8'
    $settings.VICTORY_UPLOAD_AHEAD    = '1'
    $settings.VICTORY_PORT_GUARD      = '1'
    $settings.VICTORY_PORT_JOURNAL    = '1'
}

foreach ($k in $More.Keys) { $settings[$k] = [string]$More[$k] }

# Limpa variaveis VICTORY_* antigas desta janela e fixa os diretorios externos.
$paths = 'VICTORY_CONFIG', 'VICTORY_GAME_DIR', 'VICTORY_CACHE_DIR', 'VICTORY_DATA_DIR'
Get-ChildItem Env:VICTORY_* -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -notin $paths } |
    ForEach-Object { [Environment]::SetEnvironmentVariable($_.Name, $null, 'Process') }

[Environment]::SetEnvironmentVariable('VICTORY_GAME_DIR',  $GameDir,  'Process')
[Environment]::SetEnvironmentVariable('VICTORY_CACHE_DIR', $CacheDir, 'Process')
[Environment]::SetEnvironmentVariable('VICTORY_DATA_DIR',  $DataDir,  'Process')
foreach ($k in $settings.Keys) {
    [Environment]::SetEnvironmentVariable($k, [string]$settings[$k], 'Process')
}

$Exe = (Resolve-Path $Exe).Path
Push-Location $repoRoot
try {
    if ($Log) {
        $logFile = Join-Path $DataDir '..\frame-log.txt'
        Write-Host "Gravando telemetria em $logFile"
        $summary = ($settings.Keys | Sort-Object | ForEach-Object { "$_=$($settings[$_])" }) -join ' '
        & {
            "play-3070ti.ps1: build=$Build console=$Console safe=$Safe $summary"
            & $victory run $Exe --execute --console $Console *>&1
        } | Tee-Object -FilePath $logFile
    } else {
        & $victory run $Exe --execute --console $Console
    }
} finally {
    Pop-Location
}
