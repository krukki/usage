# Teste de ponta a ponta num Windows com área de trabalho. Usa uma página local, nunca o claude.ai.
$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot
$pasta = Join-Path $env:TEMP ('UsoClaudeTeste' + (Get-Random))
$saida = Join-Path $raiz 'saida-teste'
New-Item -ItemType Directory -Force $saida | Out-Null

Add-Type -ReferencedAssemblies System.Drawing, System.Windows.Forms -TypeDefinition @'
using System; using System.Drawing; using System.Runtime.InteropServices; using System.Text;
public static class T {
    public struct R { public int E, C, D, B; }
    delegate bool P(IntPtr j, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumWindows(P f, IntPtr p);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr j);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr j, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr j, int i);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr j, out R r);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr j, IntPtr d, int x, int y, int l, int a, uint o);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr j, uint t);
    [DllImport("user32.dll")] static extern void keybd_event(byte t, byte s, uint o, UIntPtr e);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr j);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    public static IntPtr Achar(string titulo) {
        IntPtr achada = IntPtr.Zero;
        EnumWindows(delegate(IntPtr j, IntPtr p) {
            var s = new StringBuilder(256); GetWindowText(j, s, 256);
            if (IsWindowVisible(j) && s.ToString().StartsWith(titulo)) { achada = j; return false; }
            return true;
        }, IntPtr.Zero);
        return achada;
    }
    public static IntPtr NoPonto(int x, int y) { return GetAncestor(WindowFromPoint(new Point(x, y)), 2); }
    public static void Atalho(params byte[] t) {
        foreach (byte k in t) keybd_event(k, 0, 0, UIntPtr.Zero);
        Array.Reverse(t);
        foreach (byte k in t) keybd_event(k, 0, 2, UIntPtr.Zero);
    }
    public static void Foto(string arquivo) {
        var b = System.Windows.Forms.SystemInformation.VirtualScreen;
        using (var bmp = new Bitmap(b.Width, b.Height)) {
            using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(b.Location, Point.Empty, b.Size);
            bmp.Save(arquivo);
        }
    }
}
'@
[T]::SetProcessDPIAware() | Out-Null

function Esperar([string]$oQue, [scriptblock]$condicao, [int]$segundos = 40) {
    $fim = (Get-Date).AddSeconds($segundos)
    while ((Get-Date) -lt $fim) { if (& $condicao) { Passou $oQue; return }; Start-Sleep -Milliseconds 200 }
    throw "Falhou: $oQue"
}
$script:total = 0
function Passou([string]$oQue) { $script:total++; Write-Host "OK: $oQue" }
function AltQ { [T]::Atalho([byte[]](0x12, 0x51)) }
function Programa { Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like "*$pasta*" } }
function Conferir([string]$oQue, [bool]$ok) { if ($ok) { Passou $oQue } else { throw "Falhou: $oQue" } }
function Janela { [T]::Achar('Teste de uso') }
function Aberta { (Janela) -ne [IntPtr]::Zero }
function Iniciar {
    $pagina = ([Uri](Join-Path $PSScriptRoot 'pagina-de-teste.html')).AbsoluteUri + '#settings/usage'
    & (Join-Path $raiz 'uso-claude.cmd') -Url $pagina -Pasta $pasta
}

try {
    Iniciar
    Esperar 'abre ao iniciar pelo .cmd' { Aberta } 60
    $j = Janela
    Esperar 'fica marcada como sempre por cima' { ([T]::GetWindowLong($j, -20) -band 8) -ne 0 }
    Start-Sleep 1

    $r = New-Object T+R; [T]::GetWindowRect($j, [ref]$r) | Out-Null
    $area = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    Conferir "começa no canto de baixo, à direita ($($r.E),$($r.C),$($r.D),$($r.B) em $area)" `
        ($r.D -le $area.Right -and $r.D -ge $area.Right - 60 -and $r.B -le $area.Bottom -and $r.B -ge $area.Bottom - 60)

    $bloco = Start-Process notepad -WindowStyle Maximized -PassThru
    Esperar 'outro programa maximizado aberto' { $bloco.Refresh(); $bloco.MainWindowHandle -ne 0 }
    [T]::SetForegroundWindow($bloco.MainWindowHandle) | Out-Null
    Start-Sleep 1
    Conferir 'continua visível por cima do outro programa' `
        ([T]::NoPonto(($r.E + $r.D) / 2, ($r.C + $r.B) / 2) -eq $j)
    [T]::Foto((Join-Path $saida 'por-cima.png'))

    [T]::SetWindowPos($j, [IntPtr]::Zero, 80, 60, 520, 560, 4) | Out-Null
    Start-Sleep 1
    AltQ
    Esperar 'Alt+Q fecha' { -not (Aberta) }

    [T]::SetForegroundWindow($bloco.MainWindowHandle) | Out-Null
    AltQ
    Esperar 'Alt+Q abre de dentro de outro programa' { Aberta }
    Esperar 'volta no lugar e tamanho onde foi deixada' {
        $n = New-Object T+R; [T]::GetWindowRect((Janela), [ref]$n) | Out-Null
        $n.E -eq 80 -and $n.C -eq 60 -and ($n.D - $n.E) -eq 520 -and ($n.B - $n.C) -eq 560
    }

    AltQ
    Esperar 'fecha de novo' { -not (Aberta) }
    Iniciar
    Esperar 'abrir o arquivo de novo reaproveita o que já está rodando' { Aberta } 60

    foreach ($vez in 1..5) {
        AltQ
        Esperar "fecha rápido ($vez)" { -not (Aberta) }
        AltQ
        Esperar "reabre logo em seguida ($vez)" { Aberta } 15
    }

    $copias = @(Programa)
    Conferir 'só uma cópia rodando' ($copias.Count -eq 1)

    AltQ
    Esperar 'fecha para medir' { -not (Aberta) }
    Esperar 'o navegador sai da memória ao fechar' {
        -not (Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" | Where-Object { $_.CommandLine -like "*$pasta*" })
    }
    Start-Sleep 5
    $p = Get-Process -Id $copias[0].ProcessId
    $cpu = $p.TotalProcessorTime.TotalMilliseconds
    Start-Sleep 10
    $p.Refresh()
    $gasto = 'memória {0:N0} MB (privada {1:N0} MB), CPU {2:N0} ms em 10 s' -f `
        ($p.WorkingSet64 / 1MB), ($p.PrivateMemorySize64 / 1MB), ($p.TotalProcessorTime.TotalMilliseconds - $cpu)

    # Outro atalho, escolhido antes de abrir o programa
    Stop-Process -Id $p.Id -Force
    Esperar 'programa encerrado' { -not (Programa) }
    Set-Content (Join-Path $pasta 'atalho.txt') 'F9'
    Iniciar
    Esperar 'abre com outro atalho salvo' { Aberta } 60
    Start-Sleep 1
    AltQ
    Start-Sleep 2
    Conferir 'Alt+Q deixa de valer' (Aberta)
    [T]::Atalho([byte[]](0x78))
    Esperar 'F9 fecha' { -not (Aberta) }

    Write-Host "::notice::$script:total conferências OK. Fechado: $gasto"
} catch {
    [T]::Foto((Join-Path $saida 'falha.png'))
    $erro = Join-Path $pasta 'erro.txt'
    $detalhe = if (Test-Path $erro) { (Get-Content $erro -Raw) -replace '\r?\n', ' | ' } else { '' }
    $navegadores = @(Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*$pasta*" -and $_.CommandLine -notlike '*--type=*' }).Name -join ', '
    Write-Host "::error::$_ $detalhe [processos: $navegadores]"
    exit 1
} finally {
    Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*$pasta*" -and $_.ProcessId -ne $PID } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    if ($bloco) { Stop-Process -Id $bloco.Id -Force -ErrorAction SilentlyContinue }
}
