# Monta o UsoClaude.exe a partir do UsoClaude.cs, com o compilador que já vem no Windows, e abre.
# Só monta de novo quando o código muda. Se o Windows não deixar usar o .exe, roda o mesmo
# código aqui dentro do PowerShell (funciona igual, mas gasta mais memória).
param(
    [string]$Url = 'https://claude.ai/new#settings/usage',
    [string]$Pasta = (Join-Path $env:LOCALAPPDATA 'UsoClaude'),
    [switch]$Silencioso,  # não abre o widget ao iniciar (usado ao ligar o PC)
    [switch]$SemExe
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $Pasta | Out-Null
# Sem isto, o Windows não deixa apagar nem mover a pasta do programa enquanto ele roda.
[Environment]::CurrentDirectory = $env:USERPROFILE

$codigo = Join-Path $PSScriptRoot 'UsoClaude.cs'
$exe = Join-Path $Pasta 'UsoClaude.exe'
$erro = Join-Path $Pasta 'erro.txt'

function Montar {
    $partes = $codigo, (Join-Path $PSScriptRoot 'UsoClaude.manifest'), (Join-Path $PSScriptRoot 'UsoClaude.ico'), $PSCommandPath
    $versao = ($partes | ForEach-Object { (Get-FileHash $_).Hash }) -join ''
    $marca = Join-Path $Pasta 'versao.txt'
    if ((Test-Path $exe) -and (Test-Path $marca) -and (Get-Content $marca) -eq $versao) { return }

    $novo = Join-Path $Pasta 'UsoClaude.novo.exe'
    $csc = Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'csc.exe'
    $saida = & $csc /nologo /target:winexe /optimize+ /codepage:65001 "/out:$novo" "/win32manifest:$($partes[1])" "/win32icon:$($partes[2])" `
        /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Management.dll $codigo
    if ($LASTEXITCODE -ne 0) { throw "O compilador falhou: $saida" }

    # Fecha a versão que estiver aberta antes de trocar o arquivo
    $aberto = @(Get-Process UsoClaude -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe })
    if ($aberto) {
        $aviso = $null
        if ([Threading.EventWaitHandle]::TryOpenExisting('UsoClaude.Sair', [ref]$aviso)) { $aviso.Set() | Out-Null }
        $aberto | Wait-Process -Timeout 10
    }
    Move-Item $novo $exe -Force
    Set-Content "$exe.config" '<configuration><runtime><gcConcurrent enabled="false"/></runtime></configuration>'
    Set-Content $marca $versao
}

# As primeiras versões rodavam dentro do PowerShell e não sabem sair sozinhas.
function FecharVersaoPowerShell {
    $aviso = $null
    if (-not [Threading.EventWaitHandle]::TryOpenExisting('UsoClaude.Abrir', [ref]$aviso)) { return }
    $aviso.Dispose()
    $antigas = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
        Where-Object { $_.CommandLine -like '*uso-claude.ps1*' -and $_.ProcessId -ne $PID })
    if (-not $antigas -or (Get-Process UsoClaude -ErrorAction SilentlyContinue)) { return }
    $antigas | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    # O navegador escondido dela; fechar pela janela preserva o login
    $perfil = Join-Path $Pasta 'navegador'
    $paginas = @(Get-CimInstance Win32_Process -Filter "Name='msedge.exe' or Name='chrome.exe'" |
        Where-Object { $_.CommandLine -like "*$perfil*" -and $_.CommandLine -notlike '*--type=*' } |
        ForEach-Object { Get-Process -Id $_.ProcessId -ErrorAction SilentlyContinue })
    if ($paginas) {
        $paginas | ForEach-Object { $_.CloseMainWindow() | Out-Null }
        $paginas | Wait-Process -Timeout 5 -ErrorAction SilentlyContinue
        $paginas | Where-Object { -not $_.HasExited } | Stop-Process -Force
    }
}

function Rastro($t) { [IO.File]::AppendAllText((Join-Path $Pasta 'rastro.txt'), "$(Get-Date -Format 'ss.fff') PS $t;") }
if (-not $SemExe) {
    try {
        Rastro 'inicio'
        Montar
        Rastro 'montou'
        FecharVersaoPowerShell
        Rastro 'fechou antiga'
        $opcoes = "-Url `"$Url`" -Pasta `"$Pasta`""
        if ($Silencioso) { $opcoes += ' -Silencioso' }
        Start-Process $exe -ArgumentList $opcoes -WorkingDirectory $env:USERPROFILE
        Rastro 'pediu'
        exit 0
    } catch {
        $_ | Out-String | Set-Content $erro -Encoding UTF8
    }
}

try {
    Add-Type -Path $codigo -ReferencedAssemblies System.Windows.Forms, System.Drawing, System.Management
    [UsoClaude]::Iniciar($PSCommandPath, $Url, $Pasta, $Silencioso.IsPresent)
} catch {
    $_ | Out-String | Add-Content $erro -Encoding UTF8
    exit 1
}
