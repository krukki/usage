# Teste de ponta a ponta num Windows com área de trabalho. Usa uma página local, nunca o claude.ai.
# As partes não dependem umas das outras e rodam em máquinas separadas, ao mesmo tempo.
param([ValidateSet('uso', 'memoria', 'versoes', 'corrida')][string[]]$Partes = @('uso', 'memoria', 'versoes'))
$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot
$pasta = Join-Path $env:TEMP ('UsoClaudeTeste' + (Get-Random))
$saida = Join-Path $raiz 'saida-teste'
New-Item -ItemType Directory -Force $saida | Out-Null
$app = $pasta + '-programa'
New-Item -ItemType Directory -Force $app | Out-Null
Copy-Item (Join-Path $raiz 'uso-claude.*'), (Join-Path $raiz 'UsoClaude.*') $app -Force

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
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr j);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr j, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    public static IntPtr Achar(string titulo) {
        IntPtr achada = IntPtr.Zero;
        EnumWindows(delegate(IntPtr j, IntPtr p) {
            var s = new StringBuilder(256); GetWindowText(j, s, 256);
            if (IsWindowVisible(j) && s.ToString().StartsWith(titulo) && !s.ToString().Contains("powershell")) { achada = j; return false; }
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
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr j, out uint pid);
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] static extern void mouse_event(uint o, int x, int y, uint d, UIntPtr e);
    public static uint Dono(int x, int y) { uint pid; GetWindowThreadProcessId(NoPonto(x, y), out pid); return pid; }
    public static string Cor(int x, int y) {
        using (var bmp = new Bitmap(1, 1)) {
            using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(x, y, 0, 0, new Size(1, 1));
            var c = bmp.GetPixel(0, 0); return c.R + "," + c.G + "," + c.B;
        }
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr j, StringBuilder s, int n);
    public static string Quem(IntPtr j) {
        var t = new StringBuilder(128); var c = new StringBuilder(128); uint pid;
        GetWindowText(j, t, 128); GetClassName(j, c, 128); GetWindowThreadProcessId(j, out pid);
        return j + " '" + t + "' " + c + " pid " + pid;
    }
    static void Pausa() { System.Threading.Thread.Sleep(150); }
    public static void Arrastar(int x, int y, int dx, int dy) {
        SetCursorPos(x, y); Pausa(); mouse_event(2, 0, 0, 0, UIntPtr.Zero); Pausa();
        SetCursorPos(x + dx / 2, y + dy / 2); Pausa(); SetCursorPos(x + dx, y + dy); Pausa();
        mouse_event(4, 0, 0, 0, UIntPtr.Zero); Pausa();
    }
    public static void Clicar(int x, int y) { Arrastar(x, y, 0, 0); }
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
function Programa { Get-CimInstance Win32_Process -Filter "Name='UsoClaude.exe'" | Where-Object { $_.CommandLine -like "*$pasta*" } }
function ProgramaPS { Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like "*$pasta*" } }
$inicio = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
function Conferir([string]$oQue, [bool]$ok) { if ($ok) { Passou $oQue } else { throw "Falhou: $oQue" } }
function Painel { [T]::Achar('Uso do Claude') }
function Pagina { [T]::Achar('Teste de uso') }
function Aberta { (Painel) -ne [IntPtr]::Zero }
function Navegador { Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" | Where-Object { $_.CommandLine -like "*$pasta*" } }
function Lugar([IntPtr]$j) { $r = New-Object T+R; [T]::GetWindowRect($j, [ref]$r) | Out-Null; $r }
# Azul da página de teste no lugar certo do widget
function Espelhando { $r = Lugar (Painel); [T]::Cor($r.E + 20, $r.C + 110) -eq '42,125,225' }
function Encerrar {
    Programa | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    Navegador | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Esperar 'programa encerrado' { -not (Programa) -and -not (Navegador) }
}
function Cronometrar([scriptblock]$condicao) {
    $c = [Diagnostics.Stopwatch]::StartNew()
    while (-not (& $condicao)) { if ($c.Elapsed.TotalSeconds -gt 30) { throw 'Falhou: demorou mais de 30 s' }; Start-Sleep -Milliseconds 20 }
    '{0:N1} s' -f $c.Elapsed.TotalSeconds
}
function Iniciar {
    param([switch]$SemExe)
    $pagina = ([Uri](Join-Path $PSScriptRoot 'pagina-de-teste.html')).AbsoluteUri + '#settings/usage'
    $extra = @(if ($SemExe) { '-SemExe' })
    Push-Location $app # como nos dois cliques: começa dentro da pasta
    & (Join-Path $app 'uso-claude.cmd') -Url $pagina -Pasta $pasta @extra
    Pop-Location
}

try {
    New-Item -ItemType Directory -Force $pasta | Out-Null
    Set-Content (Join-Path $pasta 'pronto.txt') '' # como quem já entrou na conta
    Set-Content (Join-Path $pasta 'reserva.txt') '0' # primeiro sem deixar o navegador pronto

    if (-not (Test-Path $inicio)) { New-Item $inicio -Force | Out-Null }
    Set-ItemProperty $inicio UsoClaude 'powershell.exe versao antiga'

    $bloco = Start-Process notepad -WindowStyle Maximized -PassThru
    Esperar 'outro programa maximizado aberto' { $bloco.Refresh(); $bloco.MainWindowHandle -ne 0 }
    [T]::SetForegroundWindow($bloco.MainWindowHandle) | Out-Null
    $area = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $medidas = @()

    if ($Partes -contains 'uso') {
    Iniciar
    Esperar 'o widget aparece ao iniciar pelo .cmd' { Aberta } 60
    Esperar 'as barras aparecem no lugar certo' { Espelhando } 60
    Conferir 'roda pelo .exe' ([bool](Programa))
    Esperar 'sem PowerShell na memória' { -not (ProgramaPS) } 10
    $liga = (Get-ItemProperty $inicio).UsoClaude
    Conferir "o início com o Windows passa para o .exe ($liga)" ($liga -eq "`"$pasta\UsoClaude.exe`" -Silencioso")
    Start-Sleep 1
    $j = Painel; $r = Lugar $j
    [T]::Foto((Join-Path $saida 'widget.png'))
    Conferir 'fica marcado como sempre por cima' (([T]::GetWindowLong($j, -20) -band 8) -ne 0)
    Conferir "começa no canto de baixo, à direita ($($r.E),$($r.C),$($r.D),$($r.B))" `
        ($r.D -eq $area.Right - 16 -and $r.B -eq $area.Bottom - 16)
    Conferir 'fica por cima do outro programa' ([T]::NoPonto($r.E + 60, $r.C + 60) -eq $j)
    $cores = foreach ($x in 3..($r.D - $r.E - 4) | Where-Object { $_ % 12 -eq 3 }) {
        foreach ($y in 4..($r.B - $r.C - 6) | Where-Object { $_ % 12 -eq 4 }) { [T]::Cor($r.E + $x, $r.C + $y) }
    }
    Conferir "só aparece o pedaço das barras ($($cores.Count) pontos)" (-not ($cores -like '2??,0,0'))
    Conferir 'corte exato' ([T]::Cor($r.E + 10, $r.C + 110) -eq '48,48,48' -and [T]::Cor($r.E + 216, $r.C + 110) -eq '48,48,48' `
        -and [T]::Cor($r.E + 20, $r.C + 100) -eq '48,48,48' -and [T]::Cor($r.E + 20, $r.C + 146) -eq '48,48,48')

    $p = Lugar (Pagina)
    Conferir "o navegador fica fora da tela ($($p.E))" ($p.E -ge [Windows.Forms.SystemInformation]::VirtualScreen.Right)
    Conferir 'e fora do Alt+Tab' (([T]::GetWindowLong((Pagina), -20) -band 0x80) -ne 0)
    Conferir 'o foco continua no outro programa' ([T]::GetForegroundWindow() -eq $bloco.MainWindowHandle)

    [T]::Arrastar($r.E + 200, $r.C + 60, -120, -35)
    $n = Lugar $j
    Conferir "arrasta por qualquer parte ($($r.E),$($r.C) para $($n.E),$($n.C))" ($n.E -eq $r.E - 120 -and $n.C -eq $r.C - 35)
    AltQ
    Esperar 'Alt+Q fecha' { -not (Aberta) } 5
    Esperar 'o navegador sai da memória ao fechar' { -not (Navegador) } 20
    AltQ
    Esperar 'Alt+Q abre de dentro de outro programa' { Aberta } 5
    Conferir 'volta no lugar onde foi deixado' ((Lugar (Painel)).E -eq $n.E -and (Lugar (Painel)).C -eq $n.C)
    $medidas += "do zero: $(Cronometrar { Espelhando })"

    # Botões: atualizar, página inteira, fechar
    Conferir "o foco segue no outro programa antes de atualizar (está em: $([T]::Quem([T]::GetForegroundWindow())))" ([T]::GetForegroundWindow() -eq $bloco.MainWindowHandle)
    [T]::Clicar($n.D - 85, $n.C + 18)
    $antiga = Pagina
    $piscou = 0
    Esperar 'atualizar troca a página' { if (-not (Espelhando)) { $script:piscou++ }; (Pagina) -ne $antiga -and -not [T]::IsWindow($antiga) } 20
    Start-Sleep 1
    Conferir "sem piscar ($script:piscou)" ((Espelhando) -and -not $script:piscou)
    Conferir "e sem tirar o foco (está em: $([T]::Quem([T]::GetForegroundWindow())), bloco $($bloco.MainWindowHandle))" ([T]::GetForegroundWindow() -eq $bloco.MainWindowHandle)
    [T]::Clicar($n.D - 53, $n.C + 18)
    Esperar 'a página inteira aparece na tela' { (Lugar (Pagina)).D -le $area.Right -and -not (Aberta) } 10
    [T]::PostMessage((Pagina), 0x10, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    Esperar 'fecha a página' { -not (Navegador) } 20
    AltQ
    Esperar 'e volta a ser widget' { (Aberta) -and (Espelhando) } 30
    [T]::Clicar($n.D - 21, $n.C + 18)
    Esperar 'o X fecha' { -not (Aberta) } 5

    foreach ($vez in 1..5) {
        AltQ
        Esperar "reabre logo em seguida ($vez)" { Aberta } 5
        Start-Sleep -Milliseconds (300 * $vez)
        AltQ
        Esperar "fecha rápido ($vez)" { -not (Aberta) } 5
    }
    Esperar 'não sobra navegador aberto' { -not (Navegador) } 30
    Encerrar
    }

    if ($Partes -contains 'corrida') {
    # Alt+Q bem na hora em que as barras aparecem, com o navegador novo e com o já usado
    $falhas = @()
    foreach ($vez in 1..6) {
        Remove-Item (Join-Path $pasta 'rastro.txt') -ErrorAction SilentlyContinue
        if ($vez % 2) { Remove-Item (Join-Path $pasta 'navegador') -Recurse -Force -ErrorAction SilentlyContinue }
        Iniciar
        Esperar "aparece ($vez)" { (Aberta) -and (Espelhando) } 60
        $t = Get-Date -Format 'ss.fff'
        $f = [T]::Quem([T]::GetForegroundWindow())
        AltQ
        Start-Sleep 2
        if (Aberta) { $falhas += "vez $vez em ${t}, foco ${f}: $(Get-Content (Join-Path $pasta 'rastro.txt'))" }
        Encerrar
        Start-Sleep 1
    }
    if ($falhas) { throw ($falhas -join ' ### ') }
    }

    if ($Partes -contains 'memoria') {
    Iniciar
    Esperar 'abre para medir' { (Aberta) -and (Espelhando) } 60
    AltQ
    Esperar 'fecha antes de abrir o arquivo de novo' { -not (Aberta) -and -not (Navegador) } 20
    Iniciar
    Esperar 'abrir o arquivo de novo reaproveita o que já está rodando' { (Aberta) -and (Espelhando) } 60
    $copias = @(Programa)
    Conferir 'só uma cópia rodando' ($copias.Count -eq 1)
    $aberto = (Get-Process -Id (@($copias.ProcessId) + @((Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" |
        Where-Object { $_.ParentProcessId -in @(Navegador).ProcessId -or $_.CommandLine -like "*$pasta*" }).ProcessId) | Select-Object -Unique) |
        Measure-Object PrivateMemorySize64 -Sum).Sum / 1MB

    AltQ
    Esperar 'fecha para medir' { -not (Aberta) -and -not (Navegador) } 20
    Start-Sleep 3
    $p = Get-Process -Id $copias[0].ProcessId
    $cpu = $p.TotalProcessorTime.TotalMilliseconds
    Start-Sleep 10
    $p.Refresh()
    $medidas += 'fechado {0:N0} MB (privada {1:N0} MB), CPU {2:N0} ms em 10 s; aberto com página de teste {3:N0} MB' -f `
        ($p.WorkingSet64 / 1MB), ($p.PrivateMemorySize64 / 1MB), ($p.TotalProcessorTime.TotalMilliseconds - $cpu), $aberto

    # Navegador de reserva: reabre na hora e sai da memória depois do prazo
    Encerrar
    Set-Content (Join-Path $pasta 'reserva.txt') '12'
    Iniciar
    Esperar 'abre com reserva' { (Aberta) -and (Espelhando) } 60
    Start-Sleep 3
    AltQ
    Esperar 'fecha e deixa pronto' { -not (Aberta) } 5
    Start-Sleep 5
    Conferir 'o navegador fica de reserva, fora da tela' ((Lugar (Pagina)).E -ge [Windows.Forms.SystemInformation]::VirtualScreen.Right)
    AltQ
    $medidas += "com reserva: $(Cronometrar { Espelhando })"
    foreach ($vez in 1..4) { AltQ; Start-Sleep -Milliseconds 250 }
    Esperar 'aguenta apertar várias vezes' { (Aberta) -and (Espelhando) } 10
    AltQ
    Esperar 'fecha' { -not (Aberta) } 5
    Start-Sleep 6
    Conferir 'ainda pronto antes do prazo' ([bool](Navegador))
    Esperar 'e sai da memória depois do prazo' { -not (Navegador) } 25
    AltQ
    Esperar 'e abre de novo depois disso' { (Aberta) -and (Espelhando) } 30
    Encerrar
    }

    if ($Partes -contains 'versoes') {
    # Outro atalho e outro tamanho, escolhidos antes; e primeira vez, sem login
    Set-Content (Join-Path $pasta 'reserva.txt') '12'
    Set-Content (Join-Path $pasta 'atalho.txt') 'F9'
    Set-Content (Join-Path $pasta 'tamanho.txt') '2'
    Remove-Item (Join-Path $pasta 'pronto.txt'), (Join-Path $pasta 'lugar.txt') -ErrorAction SilentlyContinue
    Iniciar
    Esperar 'na primeira vez abre a página inteira, para entrar na conta' {
        (Pagina) -ne [IntPtr]::Zero -and (Lugar (Pagina)).D -le $area.Right -and -not (Aberta) } 60
    Start-Sleep 1
    [T]::Atalho([byte[]](0x78))
    Esperar 'F9 fecha' { (Pagina) -eq [IntPtr]::Zero } 10
    [T]::Atalho([byte[]](0x78))
    Esperar 'F9 abre o widget' { Aberta } 5
    $g = Lugar (Painel)
    Conferir "tamanho grande ($($g.D - $g.E) x $($g.B - $g.C))" (($g.D - $g.E) -eq 492 -and ($g.B - $g.C) -eq 323)
    Esperar 'corte certo no tamanho grande' {
        [T]::Cor($g.E + 22, $g.C + 138) -eq '42,125,225' -and [T]::Cor($g.E + 11, $g.C + 138) -eq '48,48,48' } 30

    # Versão nova por cima da que está rodando
    $antes = (Programa).ProcessId
    Add-Content (Join-Path $app 'UsoClaude.cs') '// versão nova'
    Iniciar
    Esperar 'uma versão nova substitui a que estava aberta' { $a = Programa; $a -and $a.ProcessId -ne $antes -and (Aberta) } 40

    # Sem o .exe, tudo funciona igual dentro do PowerShell
    Encerrar
    Iniciar -SemExe
    Esperar 'funciona também sem o .exe' { (Aberta) -and (ProgramaPS) -and -not (Programa) } 60
    Start-Sleep 5
    $medidas += 'aberto sem o .exe: {0:N0} MB' -f ((Get-Process -Id (ProgramaPS).ProcessId).WorkingSet64 / 1MB)
    Iniciar # por cima da versão antiga, que roda no PowerShell
    Esperar 'o .exe substitui a versão do PowerShell que estava aberta' { (Aberta) -and (Programa) -and -not (ProgramaPS) } 60
    Esperar 'e mostra as barras' { [T]::Cor((Lugar (Painel)).E + 22, (Lugar (Painel)).C + 138) -eq '42,125,225' } 30

    Remove-Item $app -Recurse -Force
    Conferir 'dá para apagar a pasta com ele rodando' ((Programa) -and -not (Test-Path $app))
    }

    Write-Host "::notice::$($Partes -join '+'): $script:total conferências OK. $($medidas -join '; ')"
} catch {
    $rastro = Get-Content (Join-Path $pasta 'rastro.txt') -ErrorAction SilentlyContinue
    $eventos = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Level = 1, 2; StartTime = (Get-Date).AddMinutes(-3) } -MaxEvents 5 -ErrorAction SilentlyContinue).Message -replace '\s+', ' ' -join ' || '
    Write-Host "::error::RASTRO $(Get-Date -Format 'ss.fff') $rastro EVENTOS $eventos"
    [T]::Foto((Join-Path $saida 'falha.png'))
    $r = Lugar (Painel); $pg = Lugar (Pagina)
    $vistas = (10, 20, 100, 216, 300 | ForEach-Object { $x = $_; 18, 50, 110, 150, 240 | ForEach-Object { "$x/$_=" + [T]::Cor($r.E + $x, $r.C + $_) } }) -join ' '
    $erro = Join-Path $pasta 'erro.txt'
    $detalhe = if (Test-Path $erro) { (Get-Content $erro -Raw) -replace '\r?\n', ' | ' } else { '' }
    $navegadores = @(Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*$pasta*" -and $_.CommandLine -notlike '*--type=*' }).Name -join ', '
    Write-Host "::error::$_ $detalhe [processos: $navegadores] [painel $($r.E),$($r.C),$($r.D),$($r.B)] [página $($pg.E),$($pg.C),$($pg.D),$($pg.B)] [$vistas]"
    exit 1
} finally {
    Remove-ItemProperty $inicio UsoClaude -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*$pasta*" -and $_.ProcessId -ne $PID } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    if ($bloco) { Stop-Process -Id $bloco.Id -Force -ErrorAction SilentlyContinue }
}
