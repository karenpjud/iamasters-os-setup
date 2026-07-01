# ============================================================
#  iAmasters OS — Instalador para Windows
#  Uso (una sola línea en PowerShell):
#    irm https://raw.githubusercontent.com/karenpjud/iamasters-os-setup/main/instalar.ps1 | iex
#
#  Qué hace, solo:
#    1. Instala Git, GitHub CLI y Claude Code (vía winget)
#    2. Te pide autorizar GitHub en el navegador (una vez)
#    3. Clona el OS y lo instala
#    4. Baja TODOS tus datos del Mac (causas, marca, memoria)
#    5. Deja el sync automático activado
#
#  Es idempotente: si algo falla y lo vuelves a correr, retoma
#  sin romper lo ya hecho.
# ============================================================

$ErrorActionPreference = 'Stop'

$OK   = "  [OK] "
$STEP = "`n=== "
function Say($m){ Write-Host $m -ForegroundColor Cyan }
function Good($m){ Write-Host ($OK + $m) -ForegroundColor Green }
function Warn($m){ Write-Host ("  [!] " + $m) -ForegroundColor Yellow }
function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' +
                [Environment]::GetEnvironmentVariable('Path','User')
}

$DATA_URL = 'https://github.com/karenpjud/iamasters-os-data.git'
$OS_URL   = 'https://github.com/iamasters-academy/iamasters-os.git'
$HOMEDIR  = $env:USERPROFILE
$OS_DIR   = Join-Path $HOMEDIR 'iamasters-os'
$DATA_DIR = Join-Path $HOMEDIR 'iamasters-os-data'

Write-Host ""
Write-Host "============================================================" -ForegroundColor Magenta
Write-Host "   iAmasters OS — Instalador para Windows" -ForegroundColor Magenta
Write-Host "   Siéntate y relájate. Yo hago el trabajo." -ForegroundColor Magenta
Write-Host "============================================================" -ForegroundColor Magenta

# ── 0. winget disponible? ──
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Warn "No tienes 'winget' (el instalador de apps de Windows)."
    Say  "Abro la tienda para que instales 'Instalador de aplicaciones' (App Installer),"
    Say  "y cuando termine, vuelve a pegar la misma línea. Es un momento."
    Start-Process "https://apps.microsoft.com/detail/9NBLGGH4NNS1"
    return
}

# Busca el bash de "Git for Windows" (evita el bash de WSL en System32,
# que no sirve si WSL no está configurado).
function Find-Bash {
    # 1. En el PATH, pero NO el de System32 (ese es WSL)
    foreach ($c in (Get-Command bash.exe -All -ErrorAction SilentlyContinue)) {
        if ($c.Source -and $c.Source -notmatch '\\System32\\') { return $c.Source }
    }
    # 2. Junto al git.exe que haya instalado
    $g = Get-Command git.exe -ErrorAction SilentlyContinue
    if ($g -and $g.Source) {
        $root = Split-Path (Split-Path $g.Source -Parent) -Parent
        foreach ($rel in @('bin\bash.exe','usr\bin\bash.exe')) {
            $p = Join-Path $root $rel
            if (Test-Path $p) { return $p }
        }
    }
    # 3. Rutas típicas de instalación de Git for Windows
    foreach ($r in @("$env:ProgramFiles\Git","${env:ProgramFiles(x86)}\Git","$env:LOCALAPPDATA\Programs\Git")) {
        foreach ($rel in @('bin\bash.exe','usr\bin\bash.exe')) {
            $p = Join-Path $r $rel
            if (Test-Path $p) { return $p }
        }
    }
    return $null
}

# ── 1. Git for Windows (con bash) ──
Write-Host "$STEP 1/6  Git ===" -ForegroundColor White
$bash = Find-Bash
if ($bash) {
    Good "Git con bash ya está."
} else {
    Say "Instalando Git for Windows (incluye bash)..."
    winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements | Out-Null
    Refresh-Path
    $bash = Find-Bash
}
if (-not $bash) {
    Warn "Git se instaló pero aún no encuentro 'bash'."
    Say  "Cierra ESTA ventana de PowerShell, abre una NUEVA y repite la misma línea."
    Say  "(Windows a veces necesita reabrir la terminal para ver lo recién instalado.)"
    return
}
Good ("bash: " + $bash)

# ── 2. GitHub CLI ──
Write-Host "$STEP 2/6  GitHub CLI ===" -ForegroundColor White
if (Get-Command gh -ErrorAction SilentlyContinue) {
    Good "GitHub CLI ya está."
} else {
    Say "Instalando GitHub CLI..."
    winget install --id GitHub.cli -e --source winget --accept-package-agreements --accept-source-agreements | Out-Null
    Refresh-Path
    Good "GitHub CLI instalado."
}

# ── 3. Claude Code ──
Write-Host "$STEP 3/6  Claude Code ===" -ForegroundColor White
if (Get-Command claude -ErrorAction SilentlyContinue) {
    Good "Claude Code ya está."
} else {
    Say "Instalando Claude Code (instalador oficial)..."
    try {
        Invoke-RestMethod https://claude.ai/install.ps1 | Invoke-Expression
        Refresh-Path
        Good "Claude Code instalado."
    } catch {
        Warn "Instalador oficial falló; pruebo con winget..."
        try {
            winget install --id Anthropic.ClaudeCode -e --source winget --accept-package-agreements --accept-source-agreements | Out-Null
            Refresh-Path
            Good "Claude Code instalado (winget)."
        } catch {
            Warn "No pude instalar Claude Code solo. Sigo con tus datos; luego lo instalas con: irm https://claude.ai/install.ps1 | iex"
        }
    }
}

# ── 4. Autorizar GitHub ──
Write-Host "$STEP 4/6  Conectar tu GitHub ===" -ForegroundColor White
$authed = $false
try { gh auth status *> $null; if ($LASTEXITCODE -eq 0) { $authed = $true } } catch {}
if ($authed) {
    Good "GitHub ya estaba conectado."
} else {
    Say "Se abrirá el navegador para que autorices (una sola vez)."
    Say "Responde: GitHub.com / HTTPS / Yes / Login with a web browser, copia el código y autoriza."
    gh auth login --hostname github.com --git-protocol https --web
    Good "GitHub conectado."
}

# ── 5. Clonar OS + instalar, clonar datos, sincronizar ──
Write-Host "$STEP 5/6  Traer el OS y tus datos ===" -ForegroundColor White

if (-not (Test-Path $OS_DIR)) {
    Say "Clonando el OS..."
    git clone $OS_URL $OS_DIR
    Good "OS clonado."
} else { Good "El OS ya estaba clonado." }

Say "Instalando el OS (sigue las preguntas si aparecen)..."
& $bash -lc "cd ~/iamasters-os && bash scripts/install.sh"

if (-not (Test-Path $DATA_DIR)) {
    Say "Clonando tu repo privado de datos..."
    git clone $DATA_URL $DATA_DIR
    Good "Datos clonados."
} else { Good "El repo de datos ya estaba." }

Say "Bajando TODOS tus datos del Mac..."
& $bash -lc "bash ~/iamasters-os-data/sync.sh pull"
Good "Datos aplicados."

# ── 6. Sync automático ──
Write-Host "$STEP 6/6  Activar sync automático ===" -ForegroundColor White
& $bash -lc "bash ~/iamasters-os-data/setup-sync-hooks.sh"
Good "Sync automático activado."

Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host "   LISTO. Tu Windows es idéntico al Mac." -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
Write-Host ""
Say "Abre Claude Code en la carpeta:  $OS_DIR"
Say "Al cerrar sube solo; al abrir te avisa si hay algo que bajar."
Say "Regla: no trabajes lo mismo en Mac y Windows a la vez."
Write-Host ""
