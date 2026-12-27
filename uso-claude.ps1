# Uso do Claude: mostra a página oficial de uso numa janelinha por cima de tudo.
# Alt+Q abre e fecha (dá para trocar no ícone perto do relógio). Este script só abre e posiciona a janela do navegador:
# não lê a página, a senha, os cookies nem os números.
param(
    [string]$Url = 'https://claude.ai/new#settings/usage',
    [string]$Pasta = (Join-Path $env:LOCALAPPDATA 'UsoClaude'),
    [switch]$Silencioso   # não abre a janela ao iniciar (usado ao ligar o PC)
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $Pasta | Out-Null
# Sem isto, o Windows não deixa apagar nem mover a pasta do programa enquanto ele roda.
[Environment]::CurrentDirectory = $env:USERPROFILE

$codigo = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Management;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

// A barrinha fina que substitui a barra do navegador: arrasta e fecha.
class Barra : Form
{
    public Action AoFechar;
    public Action<Point> AoArrastar; // quanto o mouse andou desde o clique
    public Action AoPegar, AoSoltar;
    Point pego;
    bool arrastando, sobreFechar;
    Color fundo, traco;

    public Barra()
    {
        FormBorderStyle = FormBorderStyle.None;
        AutoScaleMode = AutoScaleMode.None;
        ShowInTaskbar = false;
        StartPosition = FormStartPosition.Manual;
        TopMost = true;
        DoubleBuffered = true;
        Text = "Barra do uso do Claude";
    }

    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams
    {
        get { var p = base.CreateParams; p.ExStyle |= 0x08000000 | 0x80; return p; } // não rouba o foco, fora do Alt+Tab
    }

    public void SeguirTema()
    {
        object claro;
        using (var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
            claro = k == null ? null : k.GetValue("AppsUseLightTheme");
        bool escuro = claro is int && (int)claro == 0;
        fundo = escuro ? Color.FromArgb(38, 38, 36) : Color.FromArgb(250, 249, 245);
        traco = escuro ? Color.FromArgb(150, 149, 143) : Color.FromArgb(120, 118, 110);
        Invalidate();
    }

    public void Colocar(Rectangle r, int diametro)
    {
        if (Bounds != r)
        {
            bool mudouTamanho = Size != r.Size;
            Bounds = r;
            if (mudouTamanho)
            {
                using (var forma = new GraphicsPath())
                {
                    forma.AddArc(0, 0, diametro, diametro, 180, 90);
                    forma.AddArc(r.Width - diametro, 0, diametro, diametro, 270, 90);
                    forma.AddLine(r.Width, r.Height, 0, r.Height);
                    forma.CloseFigure();
                    var antiga = Region;
                    Region = new Region(forma);
                    if (antiga != null) antiga.Dispose();
                }
                Invalidate();
            }
        }
        if (!Visible) Visible = true;
    }

    Rectangle AreaFechar { get { return new Rectangle(Width - Height * 3 / 2, 0, Height * 3 / 2, Height); } }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        g.Clear(fundo);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        float u = Height / 28f;
        using (var caneta = new Pen(traco, 3 * u))
        {
            caneta.StartCap = caneta.EndCap = LineCap.Round;
            g.DrawLine(caneta, Width / 2f - 14 * u, Height / 2f, Width / 2f + 14 * u, Height / 2f);
        }
        var x = AreaFechar;
        using (var caneta = new Pen(sobreFechar ? Color.FromArgb(216, 72, 50) : traco, 1.6f * u))
        {
            float cx = x.X + x.Width / 2f, cy = Height / 2f, t = 4.5f * u;
            g.DrawLine(caneta, cx - t, cy - t, cx + t, cy + t);
            g.DrawLine(caneta, cx - t, cy + t, cx + t, cy - t);
        }
    }

    protected override void OnMouseDown(MouseEventArgs e)
    {
        if (e.Button != MouseButtons.Left || AreaFechar.Contains(e.Location)) return;
        arrastando = true;
        pego = Cursor.Position;
        AoPegar();
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        if (arrastando) { AoArrastar(new Point(Cursor.Position.X - pego.X, Cursor.Position.Y - pego.Y)); return; }
        bool sobre = AreaFechar.Contains(e.Location);
        if (sobre != sobreFechar) { sobreFechar = sobre; Invalidate(); }
    }

    protected override void OnMouseUp(MouseEventArgs e)
    {
        if (arrastando) { arrastando = false; AoSoltar(); }
        else if (e.Button == MouseButtons.Left && AreaFechar.Contains(e.Location)) AoFechar();
    }

    protected override void OnMouseLeave(EventArgs e) { sobreFechar = false; Invalidate(); }
}

public class UsoClaude : Form
{
    const int LarguraPadrao = 460, AlturaPadrao = 640, Margem = 16;
    const string ChaveInicio = @"Software\Microsoft\Windows\CurrentVersion\Run";
    const string NomeInicio = "UsoClaude";

    class Atalho
    {
        public readonly string Nome; public readonly int Mod; public readonly Keys Tecla;
        public Atalho(string nome, int mod, Keys tecla) { Nome = nome; Mod = mod; Tecla = tecla; }
    }
    const int ALT = 0x1, CTRL = 0x2, SEM_REPETIR = 0x4000;
    static readonly Atalho[] Atalhos = {
        new Atalho("Alt+Q", ALT, Keys.Q), // o primeiro é o padrão
        new Atalho("F9", 0, Keys.F9),
        new Atalho("Pause", 0, Keys.Pause),
        new Atalho("Ctrl+Alt+U", CTRL | ALT, Keys.U)
    };

    readonly string script, url, perfil, arquivoPosicao, arquivoAtalho;
    readonly ToolStripMenuItem itemAbrir = new ToolStripMenuItem(), itemAtalho = new ToolStripMenuItem("Atalho");
    Atalho atalho;
    readonly HashSet<int> processos = new HashSet<int>();
    readonly System.Windows.Forms.Timer relogio = new System.Windows.Forms.Timer();
    readonly NotifyIcon bandeja = new NotifyIcon();
    readonly Barra barra = new Barra();
    IntPtr janela = IntPtr.Zero, recortada = IntPtr.Zero;
    RECT recorte, inicioArraste;
    bool abrindo, lancado;
    DateTime inicioAbertura, ultimaBusca, ultimoLancamento;
    string navegador;

    public static void Iniciar(string script, string url, string pasta, bool silencioso)
    {
        try { SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch (EntryPointNotFoundException) { }
        FreeConsole(); // fecha o terminal que o Windows abre junto

        bool primeiro;
        using (var trava = new Mutex(true, "UsoClaude.Trava", out primeiro))
        using (var chamado = new EventWaitHandle(false, EventResetMode.AutoReset, "UsoClaude.Abrir"))
        {
            // Já está rodando: só pede para a outra cópia abrir a janela.
            if (!primeiro) { chamado.Set(); return; }

            Application.EnableVisualStyles();
            var app = new UsoClaude(script, url, pasta);
            var espera = ThreadPool.RegisterWaitForSingleObject(chamado,
                delegate { app.BeginInvoke(new Action(app.Abrir)); }, null, -1, false);
            if (!silencioso) app.BeginInvoke(new Action(app.Abrir));
            Application.Run();
            espera.Unregister(null);
            GC.KeepAlive(trava);
        }
    }

    UsoClaude(string script, string url, string pasta)
    {
        this.script = script;
        this.url = url;
        perfil = Path.Combine(pasta, "navegador");
        arquivoPosicao = Path.Combine(pasta, "posicao.txt");
        arquivoAtalho = Path.Combine(pasta, "atalho.txt");
        CreateHandle(); // este Form nunca aparece; só recebe o atalho

        var inicio = new ToolStripMenuItem("Iniciar com o Windows");
        inicio.Checked = IniciaComWindows();
        if (inicio.Checked) DefinirInicio(true); // corrige o caminho se a pasta mudou de lugar
        inicio.Click += delegate { DefinirInicio(!inicio.Checked); inicio.Checked = IniciaComWindows(); };

        var menu = new ContextMenuStrip();
        itemAbrir.Click += delegate { Alternar(); };
        menu.Items.Add(itemAbrir);
        foreach (var opcao in Atalhos)
        {
            var a = opcao;
            itemAtalho.DropDownItems.Add(a.Nome, null, delegate { TrocarAtalho(a); });
        }
        menu.Items.Add(itemAtalho);
        var tamanho = new ToolStripMenuItem("Tamanho");
        tamanho.DropDownItems.Add("Pequeno", null, delegate { MudarTamanho(380, 520); });
        tamanho.DropDownItems.Add("Médio", null, delegate { MudarTamanho(LarguraPadrao, AlturaPadrao); });
        tamanho.DropDownItems.Add("Grande", null, delegate { MudarTamanho(600, 780); });
        menu.Items.Add(tamanho);
        menu.Items.Add(inicio);
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Sair", null, delegate { Sair(); });

        bandeja.Icon = DesenharIcone();
        bandeja.ContextMenuStrip = menu;
        bandeja.MouseClick += delegate(object s, MouseEventArgs e) { if (e.Button == MouseButtons.Left) Alternar(); };
        bandeja.Visible = true;

        barra.AoFechar = delegate { Fechar(Janelas()); };
        barra.AoPegar = delegate { GetWindowRect(janela, out inicioArraste); };
        barra.AoArrastar = delegate(Point d)
        {
            SetWindowPos(janela, IntPtr.Zero, inicioArraste.E + d.X, inicioArraste.C + d.Y, 0, 0, 0x1 | 0x4 | 0x10);
            Emoldurar();
        };
        barra.AoSoltar = GuardarPosicao;

        relogio.Interval = 200;
        relogio.Tick += delegate { Acompanhar(); };

        var salvo = LerAtalho();
        if (!Registrar(salvo))
            Avisar("Outro programa já usa " + salvo.Nome + ". Clique neste ícone com o botão direito para escolher outro atalho.");
        MostrarAtalho();
    }

    Atalho LerAtalho()
    {
        try
        {
            var nome = File.ReadAllText(arquivoAtalho).Trim();
            foreach (var a in Atalhos) if (a.Nome == nome) return a;
        }
        catch (IOException) { } // ainda não escolheu nenhum
        return Atalhos[0];
    }

    bool Registrar(Atalho a)
    {
        if (!RegisterHotKey(Handle, 1, a.Mod | SEM_REPETIR, (int)a.Tecla)) return false;
        atalho = a;
        return true;
    }

    void TrocarAtalho(Atalho novo)
    {
        var anterior = atalho;
        UnregisterHotKey(Handle, 1);
        atalho = null;
        if (Registrar(novo))
        {
            try { File.WriteAllText(arquivoAtalho, novo.Nome); } catch (IOException) { }
        }
        else
        {
            if (anterior != null) Registrar(anterior);
            Avisar("Outro programa já usa " + novo.Nome + ". Escolha outro atalho.");
        }
        MostrarAtalho();
    }

    void MostrarAtalho()
    {
        string sufixo = atalho == null ? "" : " (" + atalho.Nome + ")";
        itemAbrir.Text = "Abrir ou fechar" + sufixo;
        bandeja.Text = "Uso do Claude" + sufixo;
        for (int i = 0; i < Atalhos.Length; i++)
            ((ToolStripMenuItem)itemAtalho.DropDownItems[i]).Checked = Atalhos[i] == atalho;
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == 0x0312) Alternar(); // WM_HOTKEY
        base.WndProc(ref m);
    }

    void Alternar()
    {
        if (abrindo) Acompanhar(); // a janela pode ter aparecido agora há pouco
        if (abrindo) return;
        var abertas = Janelas();
        if (abertas.Count == 0) { Abrir(); return; }
        if (IsIconic(abertas[0])) { Mostrar(abertas[0]); return; }
        Fechar(abertas);
    }

    void Abrir()
    {
        if (abrindo) return;
        var abertas = Janelas();
        if (abertas.Count > 0) { Mostrar(abertas[0]); return; }

        navegador = AcharNavegador();
        if (navegador == null) { Avisar("Não achei o Edge nem o Chrome neste PC."); return; }

        abrindo = true;
        lancado = false;
        inicioAbertura = DateTime.UtcNow;
        ultimaBusca = DateTime.MinValue;
        relogio.Start();
        Acompanhar();
    }

    void Lancar()
    {
        lancado = true;
        ultimoLancamento = DateTime.UtcNow;
        var info = new ProcessStartInfo(navegador, string.Format(
            "--app=\"{0}\" --user-data-dir=\"{1}\" --no-first-run --no-default-browser-check --window-size={2},{3}",
            url, perfil, LarguraPadrao, AlturaPadrao));
        info.UseShellExecute = false;
        try { using (var p = Process.Start(info)) processos.Add(p.Id); }
        catch (Exception e)
        {
            abrindo = false;
            relogio.Stop();
            Avisar("Não consegui abrir o navegador: " + e.Message);
        }
    }

    // Um navegador que ainda está fechando engole o pedido de abrir. Por isso: espera ele
    // sair antes de pedir, e pede de novo se o pedido sumiu junto com ele.
    void TentarLancar(DateTime agora)
    {
        if ((agora - ultimaBusca).TotalSeconds < 0.5) return;
        ultimaBusca = agora;
        BuscarProcessos();
        bool livre = processos.Count == 0;
        if (!lancado) { if (livre || (agora - inicioAbertura).TotalSeconds > 4) Lancar(); }
        else if (livre && (agora - ultimoLancamento).TotalSeconds > 2) Lancar();
    }

    void Fechar(List<IntPtr> abertas)
    {
        GuardarPosicao();
        barra.Hide();
        foreach (var j in abertas) PostMessage(j, 0x0010, IntPtr.Zero, IntPtr.Zero); // WM_CLOSE
    }

    void Mostrar(IntPtr j)
    {
        if (IsIconic(j)) ShowWindow(j, 9); // SW_RESTORE
        SetForegroundWindow(j);
    }

    // Roda só enquanto a janela está abrindo ou aberta.
    void Acompanhar()
    {
        var abertas = Janelas();

        if (abrindo)
        {
            if (abertas.Count == 0)
            {
                var agora = DateTime.UtcNow;
                if ((agora - inicioAbertura).TotalSeconds > 30)
                {
                    abrindo = false;
                    relogio.Stop();
                    Avisar("O navegador demorou demais para abrir. Tente de novo.");
                }
                else TentarLancar(agora);
                return;
            }
            abrindo = false;
            janela = abertas[0];
            barra.SeguirTema();
            Posicionar(janela, LerPosicao());
            SetForegroundWindow(janela);
        }

        if (abertas.Count == 0) { janela = IntPtr.Zero; barra.Hide(); relogio.Stop(); return; }
        if (!abertas.Contains(janela)) janela = abertas[abertas.Count - 1];

        // Vale também para a janela de login do Google, que senão abriria por baixo.
        foreach (var j in abertas)
            if ((GetWindowLong(j, -20) & 0x8) == 0)
                SetWindowPos(j, new IntPtr(-1), 0, 0, 0, 0, 0x1 | 0x2 | 0x10); // TOPMOST, sem mover nem focar
        Emoldurar();
    }

    // Esconde a barra do navegador recortando a janela para mostrar só a página.
    void Emoldurar()
    {
        RECT w, p;
        IntPtr pagina = AcharPagina(janela);
        if (IsIconic(janela) || pagina == IntPtr.Zero || !GetWindowRect(janela, out w) || !GetWindowRect(pagina, out p)
            || p.C <= w.C || p.D - p.E < 100 || p.B - p.C < 100)
        {
            barra.Hide();
            return;
        }

        double escala = GetDpiForWindow(janela) / 96.0;
        int diametro = (int)(24 * escala);
        RECT novo, atual;
        novo.E = p.E - w.E; novo.C = p.C - w.C; novo.D = p.D - w.E; novo.B = p.B - w.C;

        // O navegador pode desfazer o recorte sozinho; nesse caso GetWindowRgnBox devolve 0.
        if (recortada != janela || !novo.Equals(recorte) || GetWindowRgnBox(janela, out atual) == 0)
        {
            IntPtr forma = CreateRoundRectRgn(novo.E, novo.C - diametro, novo.D + 1, novo.B + 1, diametro, diametro);
            IntPtr reto = CreateRectRgn(novo.E, novo.C, novo.D, novo.B);
            CombineRgn(forma, forma, reto, 1); // só a parte de baixo fica arredondada
            DeleteObject(reto);
            if (SetWindowRgn(janela, forma, true) == 0) DeleteObject(forma);
            recortada = janela;
            recorte = novo;
        }

        int altura = Math.Min(novo.C, (int)(28 * escala));
        barra.Colocar(new Rectangle(p.E, p.C - altura, p.D - p.E, altura), diametro);
    }

    static IntPtr AcharPagina(IntPtr j)
    {
        IntPtr maior = IntPtr.Zero;
        long area = 0;
        EnumChildWindows(j, delegate(IntPtr f, IntPtr nada)
        {
            var classe = new StringBuilder(64);
            RECT r;
            GetClassName(f, classe, classe.Capacity);
            if (classe.ToString() == "Chrome_RenderWidgetHostHWND" && IsWindowVisible(f) && GetWindowRect(f, out r))
            {
                long a = (long)(r.D - r.E) * (r.B - r.C);
                if (a > area) { area = a; maior = f; }
            }
            return true;
        }, IntPtr.Zero);
        return maior;
    }

    // Mantém o canto de baixo, à direita, no mesmo lugar.
    void MudarTamanho(int largura, int altura)
    {
        GuardarPosicao();
        var r = LerPosicao();
        double escala;
        using (var g = Graphics.FromHwnd(IntPtr.Zero)) escala = g.DpiX / 96.0;
        var area = Screen.FromRectangle(r).WorkingArea;
        int l = Math.Min((int)(largura * escala), area.Width), a = Math.Min((int)(altura * escala), area.Height);
        r = new Rectangle(Math.Max(area.X, r.Right - l), Math.Max(area.Y, r.Bottom - a), l, a);
        GravarPosicao(r);
        if (janela != IntPtr.Zero) Posicionar(janela, r);
    }

    List<IntPtr> Janelas()
    {
        var achadas = new List<IntPtr>();
        if (processos.Count == 0) return achadas;
        EnumWindows(delegate(IntPtr j, IntPtr nada)
        {
            uint pid;
            GetWindowThreadProcessId(j, out pid);
            if (!processos.Contains((int)pid) || !IsWindowVisible(j) || GetWindow(j, 4) != IntPtr.Zero) return true;
            var classe = new StringBuilder(64);
            GetClassName(j, classe, classe.Capacity);
            if (classe.ToString().StartsWith("Chrome_WidgetWin_") && GetWindowTextLength(j) > 0) achadas.Add(j);
            return true;
        }, IntPtr.Zero);
        return achadas;
    }

    // Só conta navegador aberto com o nosso perfil, nunca o Edge normal do usuário.
    void BuscarProcessos()
    {
        processos.Clear();
        try
        {
            using (var busca = new ManagementObjectSearcher(
                "SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name='msedge.exe' OR Name='chrome.exe'"))
            using (var lista = busca.Get())
                foreach (ManagementBaseObject p in lista)
                {
                    var linha = p["CommandLine"] as string;
                    // "--type=" são os auxiliares; as janelas são do processo principal.
                    if (linha != null && !linha.Contains("--type=") && linha.IndexOf(perfil, StringComparison.OrdinalIgnoreCase) >= 0)
                        processos.Add(Convert.ToInt32(p["ProcessId"]));
                }
        }
        catch (ManagementException) { }
    }

    void Posicionar(IntPtr j, Rectangle r)
    {
        // Duas vezes: ao mudar para um monitor com outra escala, o Windows redimensiona na primeira.
        for (int i = 0; i < 2; i++) SetWindowPos(j, new IntPtr(-1), r.X, r.Y, r.Width, r.Height, 0x40);
    }

    Rectangle LerPosicao()
    {
        try
        {
            var n = Array.ConvertAll(File.ReadAllText(arquivoPosicao).Split(','), int.Parse);
            var salvo = new Rectangle(n[0], n[1], n[2], n[3]);
            foreach (var tela in Screen.AllScreens)
            {
                var visivel = Rectangle.Intersect(tela.WorkingArea, salvo);
                if (visivel.Width >= 120 && visivel.Height >= 80) return salvo;
            }
        }
        catch (Exception) { } // primeira vez, ou arquivo estragado: usa o canto da tela

        double escala;
        using (var g = Graphics.FromHwnd(IntPtr.Zero)) escala = g.DpiX / 96.0;
        var area = Screen.PrimaryScreen.WorkingArea;
        int m = (int)(Margem * escala);
        int l = Math.Min((int)(LarguraPadrao * escala), area.Width - 2 * m);
        int a = Math.Min((int)(AlturaPadrao * escala), area.Height - 2 * m);
        return new Rectangle(area.Right - l - m, area.Bottom - a - m, l, a);
    }

    void GuardarPosicao()
    {
        RECT r;
        if (janela == IntPtr.Zero || IsIconic(janela) || IsZoomed(janela) || !GetWindowRect(janela, out r)) return;
        GravarPosicao(Rectangle.FromLTRB(r.E, r.C, r.D, r.B));
    }

    void GravarPosicao(Rectangle r)
    {
        try { File.WriteAllText(arquivoPosicao, string.Join(",", new[] { r.X, r.Y, r.Width, r.Height })); }
        catch (IOException) { }
    }

    static string AcharNavegador()
    {
        foreach (var exe in new[] { "msedge.exe", "chrome.exe" })
            foreach (var raiz in new[] { Registry.CurrentUser, Registry.LocalMachine })
                using (var k = raiz.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\" + exe))
                {
                    var caminho = k == null ? null : k.GetValue(null) as string;
                    if (caminho != null && File.Exists(caminho.Trim('"'))) return caminho.Trim('"');
                }
        return null;
    }

    static bool IniciaComWindows()
    {
        using (var k = Registry.CurrentUser.OpenSubKey(ChaveInicio)) return k != null && k.GetValue(NomeInicio) != null;
    }

    void DefinirInicio(bool ligar)
    {
        using (var k = Registry.CurrentUser.CreateSubKey(ChaveInicio))
        {
            if (ligar)
                k.SetValue(NomeInicio, "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\" -Silencioso");
            else
                k.DeleteValue(NomeInicio, false);
        }
    }

    void Sair()
    {
        Fechar(Janelas());
        relogio.Stop();
        UnregisterHotKey(Handle, 1);
        bandeja.Visible = false;
        Application.Exit();
    }

    void Avisar(string texto) { bandeja.ShowBalloonTip(8000, "Uso do Claude", texto, ToolTipIcon.Info); }

    static Icon DesenharIcone()
    {
        var bmp = new Bitmap(32, 32);
        using (var g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (var fundo = new SolidBrush(Color.FromArgb(28, 35, 41))) g.FillRectangle(fundo, 0, 3, 32, 26);
            using (var trilho = new SolidBrush(Color.FromArgb(84, 99, 108)))
            {
                g.FillRectangle(trilho, 4, 9, 24, 6);
                g.FillRectangle(trilho, 4, 18, 24, 5);
            }
            using (var azul = new SolidBrush(Color.FromArgb(140, 199, 214))) g.FillRectangle(azul, 4, 9, 11, 6);
            using (var laranja = new SolidBrush(Color.FromArgb(242, 165, 65))) g.FillRectangle(laranja, 4, 18, 18, 5);
        }
        return Icon.FromHandle(bmp.GetHicon());
    }

    [StructLayout(LayoutKind.Sequential)] struct RECT { public int E, C, D, B; } // esquerda, cima, direita, baixo
    delegate bool EnumProc(IntPtr j, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr j, EnumProc f, IntPtr p);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr j);
    [DllImport("user32.dll")] static extern int SetWindowRgn(IntPtr j, IntPtr forma, bool redesenhar);
    [DllImport("user32.dll")] static extern int GetWindowRgnBox(IntPtr j, out RECT r);
    [DllImport("gdi32.dll")] static extern IntPtr CreateRoundRectRgn(int e, int c, int d, int b, int l, int a);
    [DllImport("gdi32.dll")] static extern IntPtr CreateRectRgn(int e, int c, int d, int b);
    [DllImport("gdi32.dll")] static extern int CombineRgn(IntPtr destino, IntPtr a, IntPtr b, int modo);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr j, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr j);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr j);
    [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr j);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr j, uint tipo);
    [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr j);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr j, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr j, int i);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr j, out RECT r);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr j, IntPtr depois, int x, int y, int l, int a, uint opcoes);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr j, int modo);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr j);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr j, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr j, int id, int mod, int tecla);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr j, int id);
    [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr c);
    [DllImport("kernel32.dll")] static extern bool FreeConsole();
}
'@

try {
    Add-Type -TypeDefinition $codigo -ReferencedAssemblies System.Windows.Forms, System.Drawing, System.Management
    [UsoClaude]::Iniciar($PSCommandPath, $Url, $Pasta, $Silencioso.IsPresent)
} catch {
    $_ | Out-String | Set-Content -Path (Join-Path $Pasta 'erro.txt') -Encoding UTF8
    exit 1
}
