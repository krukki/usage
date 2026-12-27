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

[assembly: System.Reflection.AssemblyTitle("Uso do Claude")] // nome no Gerenciador de Tarefas
[assembly: System.Reflection.AssemblyProduct("Uso do Claude")]
[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8")]

[StructLayout(LayoutKind.Sequential)]
public struct RECT { public int E, C, D, B; } // esquerda, cima, direita, baixo

// O widget: um cabeçalho nosso e, embaixo, um espelho ao vivo do pedaço da página com as barras.
// Quem desenha o espelho é o Windows (o mesmo recurso das miniaturas da barra de tarefas);
// o programa não recebe o conteúdo.
class Painel : Form
{
    // Medidas em pixels a 100%. O corte é onde ficam as barras na página, a partir do canto dela.
    const int CorteX = 28, CorteY = 233, CorteL = 388, CorteA = 215;
    const int Topo = 36, Pe = 8, Lado = 6, Botao = 32;

    public Action AoFechar, AoAtualizar, AoAbrirPagina, AoMover;
    public Action<int> AoAjustar;
    double fator = 1;
    IntPtr espelho = IntPtr.Zero, origem = IntPtr.Zero;
    Rectangle ultimoCorte;
    int opacidade, sobre = -1;
    bool arrastando, atualizando;
    Point pego, inicio;
    Color fundo, texto, fraco;
    readonly System.Windows.Forms.Timer surgir = new System.Windows.Forms.Timer();
    readonly ToolTip dica = new ToolTip();

    public Painel()
    {
        FormBorderStyle = FormBorderStyle.None;
        AutoScaleMode = AutoScaleMode.None;
        ShowInTaskbar = false;
        StartPosition = FormStartPosition.Manual;
        TopMost = true;
        DoubleBuffered = true;
        Text = "Uso do Claude";
        surgir.Interval = 16;
        surgir.Tick += delegate { opacidade = Math.Min(255, opacidade + 28); AplicarOpacidade(); if (opacidade == 255) surgir.Stop(); };
    }

    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams
    {
        get { var p = base.CreateParams; p.ExStyle |= 0x08000000 | 0x80; return p; } // não rouba o foco, fora do Alt+Tab
    }

    public static Size Tamanho(double fator) { return new Size((int)((CorteL + Lado) * fator), (int)((Topo + CorteA + Pe) * fator)); }

    public void Preparar(double novoFator)
    {
        fator = novoFator;
        Size = Tamanho(fator);

        object claro;
        using (var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
            claro = k == null ? null : k.GetValue("AppsUseLightTheme");
        bool escuro = claro is int && (int)claro == 0;
        fundo = escuro ? Color.FromArgb(48, 48, 48) : Color.White;
        texto = escuro ? Color.FromArgb(238, 238, 238) : Color.FromArgb(28, 28, 28);
        fraco = escuro ? Color.FromArgb(165, 165, 165) : Color.FromArgb(105, 105, 105);
        BackColor = fundo;

        int redondo = 2, borda = escuro ? 0x505050 : 0xD6D6D6;
        DwmSetWindowAttribute(Handle, 34, ref borda, 4);
        if (DwmSetWindowAttribute(Handle, 33, ref redondo, 4) != 0) // Windows 10 não arredonda sozinho
            using (var forma = new GraphicsPath())
            {
                int d = (int)(20 * fator);
                forma.AddArc(0, 0, d, d, 180, 90);
                forma.AddArc(Width - d, 0, d, d, 270, 90);
                forma.AddArc(Width - d, Height - d, d, d, 0, 90);
                forma.AddArc(0, Height - d, d, d, 90, 90);
                forma.CloseFigure();
                Region = new Region(forma);
            }
        Invalidate();
    }

    // "pagina" é o retângulo da página dentro da área útil da janela do navegador.
    public void Espelhar(IntPtr janela, Rectangle pagina, int ajuste)
    {
        var corte = new Rectangle(pagina.X + (int)(CorteX * fator), pagina.Y + (int)((CorteY + ajuste) * fator),
            (int)(CorteL * fator), (int)(CorteA * fator));
        if (espelho != IntPtr.Zero && origem == janela && corte == ultimoCorte) return;
        IntPtr anterior = IntPtr.Zero;
        if (espelho == IntPtr.Zero || origem != janela)
        {
            IntPtr novo;
            if (DwmRegisterThumbnail(Handle, janela, out novo) != 0) return;
            anterior = espelho; // continua na tela até o novo estar por cima
            espelho = novo;
            origem = janela;
            surgir.Stop();
            opacidade = anterior == IntPtr.Zero ? 0 : 255;
            if (opacidade == 0) surgir.Start();
        }
        ultimoCorte = corte;
        var p = new Propriedades();
        p.Campos = 0x1 | 0x2 | 0x4 | 0x8 | 0x10;
        p.Destino.C = (int)(Topo * fator);
        p.Destino.D = corte.Width;
        p.Destino.B = p.Destino.C + corte.Height;
        p.Origem.E = corte.Left; p.Origem.C = corte.Top; p.Origem.D = corte.Right; p.Origem.B = corte.Bottom;
        p.Opacidade = (byte)opacidade;
        p.Visivel = 1;
        p.SoAreaUtil = 1;
        DwmUpdateThumbnailProperties(espelho, ref p);
        if (anterior != IntPtr.Zero) DwmUnregisterThumbnail(anterior);
    }

    void AplicarOpacidade()
    {
        if (espelho == IntPtr.Zero) return;
        var p = new Propriedades();
        p.Campos = 0x4;
        p.Opacidade = (byte)opacidade;
        DwmUpdateThumbnailProperties(espelho, ref p);
    }

    public bool Atualizando { set { if (atualizando != value) { atualizando = value; Invalidate(); } } }

    public void Limpar()
    {
        surgir.Stop();
        if (espelho != IntPtr.Zero) DwmUnregisterThumbnail(espelho);
        espelho = origem = IntPtr.Zero;
        ultimoCorte = Rectangle.Empty;
    }

    // Botões da direita para a esquerda: fechar, abrir a página, atualizar.
    Rectangle AreaBotao(int i)
    {
        int l = (int)(Botao * fator);
        return new Rectangle(Width - (int)(5 * fator) - l * (i + 1), 0, l, (int)(Topo * fator));
    }

    int BotaoEm(Point p)
    {
        for (int i = 0; i < 3; i++) if (AreaBotao(i).Contains(p)) return i;
        return -1;
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        float u = (float)fator;
        g.Clear(fundo);
        g.SmoothingMode = SmoothingMode.AntiAlias;

        using (var fonte = new Font("Segoe UI Semibold", 13.5f * u, FontStyle.Regular, GraphicsUnit.Pixel))
            TextRenderer.DrawText(g, atualizando ? "Atualizando…" : "Uso do Claude", fonte, new Rectangle((int)(13 * u), 0, Width / 2, (int)(Topo * u)),
                atualizando ? fraco : texto, TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);
        using (var fonte = new Font("Segoe UI", 13f * u, FontStyle.Regular, GraphicsUnit.Pixel))
            TextRenderer.DrawText(g, "Carregando…", fonte, new Rectangle(0, (int)(Topo * u), Width, (int)(CorteA * u)),
                fraco, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);

        for (int i = 0; i < 3; i++)
        {
            var r = AreaBotao(i);
            float x = r.X + r.Width / 2f, y = r.Y + r.Height / 2f, t = 4.5f * u;
            using (var c = new Pen(sobre == i ? texto : fraco, 1.5f * u))
            {
                c.StartCap = c.EndCap = LineCap.Round;
                c.LineJoin = LineJoin.Round;
                if (i == 0)
                {
                    g.DrawLine(c, x - t, y - t, x + t, y + t);
                    g.DrawLine(c, x - t, y + t, x + t, y - t);
                }
                else if (i == 1) // seta para fora
                {
                    g.DrawLine(c, x - t, y + t, x + t, y - t);
                    g.DrawLines(c, new[] { new PointF(x - t * 0.5f, y - t), new PointF(x + t, y - t), new PointF(x + t, y + t * 0.5f) });
                }
                else // seta em círculo
                {
                    float q = 5 * u;
                    g.DrawArc(c, x - q, y - q, 2 * q, 2 * q, 25, 305);
                    float px = x + q, py = y - q * 0.42f;
                    g.DrawLines(c, new[] { new PointF(px, py - 3.6f * u), new PointF(px, py), new PointF(px - 3.6f * u, py) });
                }
            }
        }
    }

    protected override void OnMouseDown(MouseEventArgs e)
    {
        if (e.Button != MouseButtons.Left || BotaoEm(e.Location) >= 0) return;
        arrastando = true;
        pego = Cursor.Position;
        inicio = Location;
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        if (arrastando)
        {
            Location = new Point(inicio.X + Cursor.Position.X - pego.X, inicio.Y + Cursor.Position.Y - pego.Y);
            return;
        }
        int b = BotaoEm(e.Location);
        if (b == sobre) return;
        sobre = b;
        dica.SetToolTip(this, b == 0 ? "Fechar" : b == 1 ? "Abrir a página inteira" : b == 2 ? "Atualizar" : "");
        Invalidate();
    }

    protected override void OnMouseUp(MouseEventArgs e)
    {
        if (e.Button != MouseButtons.Left) return;
        if (arrastando) { arrastando = false; AoMover(); return; }
        int b = BotaoEm(e.Location);
        if (b == 0) AoFechar(); else if (b == 1) AoAbrirPagina(); else if (b == 2) AoAtualizar();
    }

    // Ctrl + roda do mouse corrige o corte se o Claude mudar as barras de lugar.
    protected override void OnMouseWheel(MouseEventArgs e)
    {
        if ((ModifierKeys & Keys.Control) != 0) AoAjustar(e.Delta > 0 ? -6 : 6);
    }

    protected override void OnMouseLeave(EventArgs e) { sobre = -1; Invalidate(); }

    [StructLayout(LayoutKind.Sequential)]
    struct Propriedades { public int Campos; public RECT Destino, Origem; public byte Opacidade; public int Visivel, SoAreaUtil; }
    [DllImport("dwmapi.dll")] static extern int DwmRegisterThumbnail(IntPtr destino, IntPtr origem, out IntPtr id);
    [DllImport("dwmapi.dll")] static extern int DwmUnregisterThumbnail(IntPtr id);
    [DllImport("dwmapi.dll")] static extern int DwmUpdateThumbnailProperties(IntPtr id, ref Propriedades p);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr j, int qual, ref int valor, int tamanho);
}

// Um widget com as suas barras de uso, por cima de tudo. Abre a página oficial num navegador
// escondido; não lê a página, a senha, os cookies nem os números.
public class UsoClaude : Form
{
    // O corte do Painel depende da página ter sempre este tamanho.
    const int Largura = 460, Altura = 640, Margem = 16;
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
    static readonly string[] NomesTamanho = { "Pequeno", "Médio", "Grande" };
    static readonly double[] Tamanhos = { 0.85, 1, 1.25 };

    readonly string script, url, pasta, perfil, arquivoAtalho;
    readonly ToolStripMenuItem itemAbrir = new ToolStripMenuItem(), itemAtalho = new ToolStripMenuItem("Atalho"),
        itemTamanho = new ToolStripMenuItem("Tamanho");
    readonly HashSet<int> processos = new HashSet<int>();
    readonly Dictionary<IntPtr, DateTime> fechando = new Dictionary<IntPtr, DateTime>();
    readonly System.Windows.Forms.Timer relogio = new System.Windows.Forms.Timer();
    readonly NotifyIcon bandeja = new NotifyIcon();
    readonly Painel painel = new Painel();
    Atalho atalho;
    IntPtr janela = IntPtr.Zero, nova = IntPtr.Zero, focoAnterior = IntPtr.Zero;
    bool abrindo, lancado, fecharAoAbrir, paginaInteira;
    bool trocando, descartarNova; // atualizar abre outra página e troca quando ela está pronta
    DateTime inicioAbertura, ultimaBusca, ultimoLancamento, apareceu, inicioTroca, novaApareceu, soltarEm;
    string navegador;
    int tamanho, ajuste;
    int reserva; // segundos que o navegador fica pronto depois de fechar o widget; 0 desliga
    const int ReservaPadrao = 600;

    [STAThread]
    public static void Main(string[] args)
    {
        string url = "https://claude.ai/new#settings/usage";
        string pasta = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "UsoClaude");
        bool silencioso = false;
        for (int i = 0; i < args.Length; i++)
        {
            if (args[i] == "-Silencioso") silencioso = true;
            else if (args[i] == "-Url" && i + 1 < args.Length) url = args[++i];
            else if (args[i] == "-Pasta" && i + 1 < args.Length) pasta = args[++i];
        }
        Directory.CreateDirectory(pasta);
        Iniciar(null, url, pasta, silencioso);
    }

    // "script" só existe quando roda dentro do PowerShell, sem o .exe.
    public static void Iniciar(string script, string url, string pasta, bool silencioso)
    {
        try { SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch (EntryPointNotFoundException) { }
        FreeConsole(); // fecha o terminal que o Windows abre junto

        bool primeiro;
        using (var trava = new Mutex(true, "UsoClaude.Trava", out primeiro))
        using (var chamado = new EventWaitHandle(false, EventResetMode.AutoReset, "UsoClaude.Abrir"))
        using (var despedida = new EventWaitHandle(false, EventResetMode.AutoReset, "UsoClaude.Sair"))
        {
            // Já está rodando: só pede para a outra cópia abrir o widget.
            File.AppendAllText(Path.Combine(pasta, "rastro.txt"), DateTime.Now.ToString("ss.fff") + " main primeiro=" + primeiro + ";");
            if (!primeiro) { chamado.Set(); return; }

            Application.EnableVisualStyles();
            var app = new UsoClaude(script, url, pasta);
            var espera = ThreadPool.RegisterWaitForSingleObject(chamado,
                delegate { app.BeginInvoke(new Action(app.Abrir)); }, null, -1, false);
            // Usado ao instalar uma versão nova.
            var esperaSair = ThreadPool.RegisterWaitForSingleObject(despedida,
                delegate { app.BeginInvoke(new Action(app.Sair)); }, null, -1, true);
            if (!silencioso) app.BeginInvoke(new Action(app.Abrir));
            Application.Run();
            File.AppendAllText(Path.Combine(pasta, "rastro.txt"), DateTime.Now.ToString("ss.fff") + " fim;");
            espera.Unregister(null);
            esperaSair.Unregister(null);
            GC.KeepAlive(trava);
        }
    }

    UsoClaude(string script, string url, string pasta)
    {
        this.script = script;
        this.url = url;
        this.pasta = pasta;
        perfil = Path.Combine(pasta, "navegador");
        arquivoAtalho = Path.Combine(pasta, "atalho.txt");
        tamanho = Math.Max(0, Math.Min(Tamanhos.Length - 1, LerNumeros("tamanho.txt", 1)[0]));
        ajuste = LerNumeros("ajuste.txt", 0)[0];
        reserva = LerNumeros("reserva.txt", ReservaPadrao)[0];
        CreateHandle(); // este Form nunca aparece; só recebe o atalho

        var inicio = new ToolStripMenuItem("Iniciar com o Windows");
        inicio.Checked = IniciaComWindows();
        if (inicio.Checked) DefinirInicio(true); // corrige o caminho se a pasta mudou de lugar
        inicio.Click += delegate { DefinirInicio(!inicio.Checked); inicio.Checked = IniciaComWindows(); };

        var menu = new ContextMenuStrip();
        itemAbrir.Click += delegate { Alternar(); };
        menu.Items.Add(itemAbrir);
        menu.Items.Add("Atualizar", null, delegate { Atualizar(); });
        menu.Items.Add("Abrir a página inteira", null, delegate { AbrirPagina(); });
        menu.Items.Add(new ToolStripSeparator());
        foreach (var opcao in Atalhos)
        {
            var a = opcao;
            itemAtalho.DropDownItems.Add(a.Nome, null, delegate { TrocarAtalho(a); });
        }
        menu.Items.Add(itemAtalho);
        for (int i = 0; i < Tamanhos.Length; i++)
        {
            int n = i;
            itemTamanho.DropDownItems.Add(NomesTamanho[i], null, delegate { MudarTamanho(n); });
        }
        ((ToolStripMenuItem)itemTamanho.DropDownItems[tamanho]).Checked = true;
        menu.Items.Add(itemTamanho);
        menu.Items.Add("Restaurar o corte", null, delegate { Ajustar(-ajuste); });
        var rapido = new ToolStripMenuItem("Abrir mais rápido (usa mais memória)");
        rapido.Checked = reserva > 0;
        rapido.Click += delegate
        {
            reserva = reserva > 0 ? 0 : ReservaPadrao;
            rapido.Checked = reserva > 0;
            Gravar("reserva.txt", reserva.ToString());
            if (!painel.Visible && !paginaInteira) soltarEm = DateTime.UtcNow.AddSeconds(reserva);
        };
        menu.Items.Add(rapido);
        menu.Items.Add(inicio);
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Sair", null, delegate { Sair(); });

        bandeja.Icon = DesenharIcone();
        bandeja.ContextMenuStrip = menu;
        bandeja.MouseClick += delegate(object s, MouseEventArgs e) { if (e.Button == MouseButtons.Left) Alternar(); };
        bandeja.Visible = true;

        painel.ContextMenuStrip = menu;
        painel.AoFechar = Fechar;
        painel.AoAtualizar = Atualizar;
        painel.AoAbrirPagina = AbrirPagina;
        painel.AoAjustar = Ajustar;
        painel.AoMover = GuardarPosicao;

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
        if (m.Msg == 0x0312) { Rastro("atalho"); Alternar(); } // WM_HOTKEY
        base.WndProc(ref m);
    }

    // TEMPORÁRIO: investigação do atalho perdido
    void Rastro(string oQue)
    {
        File.AppendAllText(Path.Combine(pasta, "rastro.txt"), DateTime.Now.ToString("ss.fff") + " " + oQue + " vis=" + painel.Visible
            + " abrindo=" + abrindo + " janela=" + janela + " foco=" + GetForegroundWindow() + ";");
    }

    double Fator()
    {
        using (var g = Graphics.FromHwnd(IntPtr.Zero)) return g.DpiX / 96.0 * Tamanhos[tamanho];
    }

    void Alternar()
    {
        if (painel.Visible || (paginaInteira && Janelas().Count > 0)) Fechar(); else Abrir();
    }

    void Abrir()
    {
        Rastro("abrir");
        if (painel.Visible) return;
        if (paginaInteira && Janelas().Count > 0) { SetForegroundWindow(janela); return; }
        if (!paginaInteira && !abrindo && janela != IntPtr.Zero && IsWindow(janela))
        {
            // O navegador ainda está pronto: mostra na hora e atualiza por trás.
            focoAnterior = GetForegroundWindow();
            MostrarPainel();
            if ((DateTime.UtcNow - apareceu).TotalSeconds > EsperaPagina) Espelhar();
            if ((DateTime.UtcNow - apareceu).TotalSeconds > 20) Atualizar();
            relogio.Interval = 50;
            relogio.Start();
            return;
        }
        // Na primeira vez é preciso entrar na conta, então abre a página de verdade.
        bool primeiraVez = !File.Exists(Path.Combine(pasta, "pronto.txt")) && !File.Exists(Path.Combine(pasta, "posicao.txt"));
        if (primeiraVez) Avisar("Entre na sua conta do Claude. Depois feche a janela e aperte " + (atalho ?? Atalhos[0]).Nome + ".");
        ComecarAbertura(primeiraVez);
    }

    void ComecarAbertura(bool inteira)
    {
        navegador = AcharNavegador();
        if (navegador == null) { Avisar("Não achei o Edge nem o Chrome neste PC."); return; }

        paginaInteira = inteira;
        fecharAoAbrir = trocando = descartarNova = false;
        nova = IntPtr.Zero;
        painel.Atualizando = false;
        focoAnterior = GetForegroundWindow();
        painel.Limpar();
        if (inteira) painel.Hide(); else MostrarPainel();

        if (!abrindo)
        {
            abrindo = true;
            lancado = false;
            ultimaBusca = DateTime.MinValue;
        }
        inicioAbertura = DateTime.UtcNow;
        relogio.Interval = 50;
        relogio.Start();
        Acompanhar();
    }

    void Lancar()
    {
        lancado = true;
        ultimoLancamento = DateTime.UtcNow;
        var fator = Fator();
        var tela = SystemInformation.VirtualScreen;
        // As duas opções de "occluded" mantêm a página desenhada enquanto a janela fica fora da tela.
        var info = new ProcessStartInfo(navegador, string.Format(System.Globalization.CultureInfo.InvariantCulture,
            "--app=\"{0}\" --user-data-dir=\"{1}\" --no-first-run --no-default-browser-check --window-size={2},{3} --window-position={4},{5}" +
            " --force-device-scale-factor={6} --disable-features=CalculateNativeWinOcclusion --disable-backgrounding-occluded-windows --disable-extensions",
            url, perfil, Largura, Altura, paginaInteira ? tela.X + 40 : tela.Right + 200, tela.Y + 40, fator));
        info.UseShellExecute = false;
        try { using (var p = Process.Start(info)) processos.Add(p.Id); }
        catch (Exception e)
        {
            abrindo = trocando = false;
            relogio.Stop();
            painel.Hide();
            Avisar("Não consegui abrir o navegador: " + e.Message);
        }
    }

    // Um navegador que ainda está fechando engole o pedido de abrir. Por isso: espera ele
    // sair antes de pedir, e pede de novo se o pedido sumiu junto com ele.
    void TentarLancar(DateTime agora)
    {
        if (!lancado)
        {
            if (!AlgumVivo() || (agora - inicioAbertura).TotalSeconds > 4) Lancar();
            return;
        }
        // Só procura se demorar: a busca é lenta e quase nunca é preciso.
        if ((agora - ultimoLancamento).TotalSeconds < 1.5 || (agora - ultimaBusca).TotalSeconds < 0.5) return;
        ultimaBusca = agora;
        BuscarProcessos();
        if (processos.Count == 0 && (agora - ultimoLancamento).TotalSeconds > 2) Lancar();
    }

    bool AlgumVivo()
    {
        foreach (int id in processos)
            try { using (var p = Process.GetProcessById(id)) if (!p.HasExited) return true; }
            catch (Exception) { } // já saiu
        return false;
    }

    void Fechar()
    {
        Rastro("fechar");
        painel.Hide();
        painel.Limpar();
        if (paginaInteira) MarcarPronto();
        else if (reserva > 0) { soltarEm = DateTime.UtcNow.AddSeconds(reserva); return; } // Acompanhar solta depois
        Soltar();
    }

    void Soltar()
    {
        if (abrindo && Janelas().Count == 0) { fecharAoAbrir = true; return; } // o navegador ainda vai aparecer
        abrindo = false;
        CancelarTroca();
        FecharNavegador();
    }

    void CancelarTroca()
    {
        painel.Atualizando = false;
        if (!trocando) return;
        if (nova == IntPtr.Zero) { descartarNova = true; return; } // ainda vai aparecer
        FecharUma(nova);
        nova = IntPtr.Zero;
        trocando = false;
    }

    void FecharUma(IntPtr j)
    {
        fechando[j] = DateTime.UtcNow;
        PostMessage(j, 0x0010, IntPtr.Zero, IntPtr.Zero); // WM_CLOSE
    }

    void FecharNavegador()
    {
        foreach (var j in Janelas()) FecharUma(j);
        janela = IntPtr.Zero;
    }

    void Atualizar()
    {
        if (abrindo || trocando || paginaInteira || janela == IntPtr.Zero) return;
        trocando = true;
        descartarNova = false;
        nova = IntPtr.Zero;
        inicioTroca = DateTime.UtcNow;
        focoAnterior = GetForegroundWindow();
        painel.Atualizando = true;
        relogio.Interval = 50;
        relogio.Start();
        Lancar();
    }

    // A página antiga fica na tela até a nova estar pronta.
    void AcompanharTroca(List<IntPtr> abertas, DateTime agora)
    {
        if (nova == IntPtr.Zero)
        {
            foreach (var j in abertas) if (j != janela) nova = j;
            if (nova == IntPtr.Zero)
            {
                if ((agora - inicioTroca).TotalSeconds > 15) { trocando = false; painel.Atualizando = false; }
                return;
            }
            if (descartarNova) { FecharUma(nova); nova = IntPtr.Zero; trocando = false; return; }
            novaApareceu = agora;
            EsconderPagina(nova);
            return;
        }
        if (!IsWindow(nova)) { nova = IntPtr.Zero; trocando = false; painel.Atualizando = false; return; }
        if ((agora - novaApareceu).TotalSeconds < 2.5) return;
        IntPtr velha = janela;
        janela = nova;
        apareceu = novaApareceu;
        nova = IntPtr.Zero;
        trocando = false;
        painel.Atualizando = false;
        if (painel.Visible) Espelhar();
        FecharUma(velha);
    }

    void AbrirPagina()
    {
        if (abrindo || janela == IntPtr.Zero) { if (!abrindo || !painel.Visible) ComecarAbertura(true); return; }
        CancelarTroca();
        paginaInteira = true;
        painel.Hide();
        painel.Limpar();
        MostrarPagina();
    }

    void MarcarPronto()
    {
        try { File.WriteAllText(Path.Combine(pasta, "pronto.txt"), ""); } catch (IOException) { }
    }

    const double EsperaPagina = 1.2; // segundos para a página montar o painel de uso

    // Roda enquanto o widget está aberto ou o navegador está de reserva.
    void Acompanhar()
    {
        var abertas = Janelas();
        var agora = DateTime.UtcNow;

        if (abrindo)
        {
            if (abertas.Count == 0)
            {
                if ((agora - inicioAbertura).TotalSeconds > 30)
                {
                    abrindo = false;
                    relogio.Stop();
                    bool esperando = painel.Visible || paginaInteira;
                    painel.Hide();
                    if (esperando && !fecharAoAbrir) Avisar("O navegador demorou demais para abrir. Tente de novo.");
                }
                else if (fecharAoAbrir && !lancado) { abrindo = false; relogio.Stop(); } // desistiu antes de pedir
                else TentarLancar(agora);
                return;
            }
            abrindo = false;
            if (fecharAoAbrir) { FecharNavegador(); return; }
            janela = abertas[0];
            apareceu = agora;
            Rastro("apareceu");
            if (paginaInteira) MostrarPagina(); else EsconderPagina(janela);
        }
        if (trocando)
        {
            AcompanharTroca(abertas, agora);
            abertas = Janelas();
            if (trocando && abertas.Count == 0) return;
        }

        if (abertas.Count == 0)
        {
            if (paginaInteira && janela != IntPtr.Zero) MarcarPronto(); // fechou no X do navegador
            janela = IntPtr.Zero;
            painel.Hide();
            painel.Limpar();
            relogio.Stop();
            return;
        }
        if (!abertas.Contains(janela) && !trocando) janela = abertas[abertas.Count - 1];

        if (paginaInteira)
        {
            relogio.Interval = 200;
            // Vale também para a janela de login do Google, que senão abriria por baixo.
            foreach (var j in abertas)
                if ((GetWindowLong(j, -20) & 0x8) == 0)
                    SetWindowPos(j, new IntPtr(-1), 0, 0, 0, 0, 0x1 | 0x2 | 0x10); // TOPMOST, sem mover nem focar
            return;
        }

        double segundos = (agora - apareceu).TotalSeconds;
        DevolverFoco();
        if (!painel.Visible)
        {
            if (agora > soltarEm) Soltar();
            relogio.Interval = trocando || segundos < 4 || reserva == 0 ? 50 : 2000;
            return;
        }
        if (segundos > EsperaPagina) Espelhar();
        relogio.Interval = trocando || segundos < 4 ? 50 : 500;
    }

    void Espelhar()
    {
        RECT util, p;
        var canto = new Point(0, 0);
        if (!ClientToScreen(janela, ref canto) || !GetClientRect(janela, out util)) return;
        double fator = Fator();
        Rectangle pagina;
        IntPtr filha = AcharPagina(janela);
        if (filha != IntPtr.Zero && GetWindowRect(filha, out p) && p.C > canto.Y)
            pagina = Rectangle.FromLTRB(p.E - canto.X, p.C - canto.Y, p.D - canto.X, p.B - canto.Y);
        else // alguns navegadores não expõem a página como janela; usa a altura da barra do Edge
            pagina = new Rectangle(0, (int)(31 * fator), util.D, util.B - (int)(31 * fator));
        painel.Espelhar(janela, pagina, ajuste);
    }

    // Tira a janela do navegador da tela, da barra de tarefas e do Alt+Tab, sem parar de desenhar.
    void EsconderPagina(IntPtr j)
    {
        double fator = Fator();
        var tela = SystemInformation.VirtualScreen;
        ShowWindow(j, 0);
        SetWindowLong(j, -20, (GetWindowLong(j, -20) | 0x80) & ~0x40000);
        SetWindowPos(j, new IntPtr(1), tela.Right + 200, tela.Y + 40, (int)(Largura * fator), (int)(Altura * fator), 0x10);
        ShowWindow(j, 4); // mostra sem ativar
        DevolverFoco();
    }

    void MostrarPagina()
    {
        double fator = Fator();
        ShowWindow(janela, 0);
        SetWindowLong(janela, -20, (GetWindowLong(janela, -20) | 0x40000) & ~0x80);
        var area = Screen.FromRectangle(painel.Bounds).WorkingArea;
        int l = Math.Min((int)(Largura * fator), area.Width), a = Math.Min((int)(Altura * fator), area.Height);
        int m = (int)(Margem * fator);
        SetWindowPos(janela, new IntPtr(-1), Math.Max(area.X, area.Right - l - m), Math.Max(area.Y, area.Bottom - a - m), l, a, 0);
        ShowWindow(janela, 5);
        SetForegroundWindow(janela);
    }

    bool DoNavegador(IntPtr j)
    {
        uint pid;
        GetWindowThreadProcessId(j, out pid);
        return processos.Contains((int)pid);
    }

    // Sem isto, o que a pessoa digita iria para o navegador escondido.
    void DevolverFoco()
    {
        IntPtr atual = GetForegroundWindow();
        if (atual == IntPtr.Zero) return;
        if (!DoNavegador(atual)) { focoAnterior = atual; return; }
        Rastro("devolve");
        IntPtr alvo = focoAnterior != IntPtr.Zero && IsWindow(focoAnterior) && !DoNavegador(focoAnterior) ? focoAnterior : GetShellWindow();
        // O Windows só deixa mudar o foco quem recebeu a última entrada; esta é uma entrada vazia.
        SendInput(1, new Entrada[1], Marshal.SizeOf(typeof(Entrada)));
        SetForegroundWindow(alvo);
    }

    void MostrarPainel()
    {
        painel.Preparar(Fator());
        var t = painel.Size;
        var n = LerNumeros("lugar.txt");
        if (n.Length == 2)
        {
            var salvo = new Rectangle(n[0], n[1], t.Width, t.Height);
            foreach (var tela in Screen.AllScreens)
            {
                var visivel = Rectangle.Intersect(tela.WorkingArea, salvo);
                if (visivel.Width >= 120 && visivel.Height >= 40) { painel.Location = salvo.Location; painel.Show(); return; }
            }
        }
        var area = Screen.PrimaryScreen.WorkingArea;
        int m = (int)(Margem * Fator());
        painel.Location = new Point(area.Right - t.Width - m, area.Bottom - t.Height - m);
        painel.Show();
    }

    void GuardarPosicao() { Gravar("lugar.txt", painel.Left + "," + painel.Top); }

    // Mantém o canto de baixo, à direita, no mesmo lugar. O navegador reabre para o texto ficar nítido.
    void MudarTamanho(int novo)
    {
        ((ToolStripMenuItem)itemTamanho.DropDownItems[tamanho]).Checked = false;
        tamanho = novo;
        ((ToolStripMenuItem)itemTamanho.DropDownItems[tamanho]).Checked = true;
        Gravar("tamanho.txt", novo.ToString());
        var n = LerNumeros("lugar.txt");
        if (n.Length == 2 && painel.Width > 0)
        {
            var t = Painel.Tamanho(Fator());
            Gravar("lugar.txt", (n[0] + painel.Width - t.Width) + "," + (n[1] + painel.Height - t.Height));
        }
        // A escala é do navegador inteiro, então ele precisa reiniciar.
        bool visivel = painel.Visible;
        if (paginaInteira || (!visivel && janela == IntPtr.Zero)) return;
        CancelarTroca();
        FecharNavegador();
        if (visivel) { painel.Hide(); ComecarAbertura(false); }
    }

    void Ajustar(int quanto)
    {
        ajuste = Math.Max(-230, Math.Min(150, ajuste + quanto));
        Gravar("ajuste.txt", ajuste.ToString());
        if (painel.Visible && janela != IntPtr.Zero && !abrindo) Espelhar();
    }

    int[] LerNumeros(string arquivo, params int[] padrao)
    {
        try { return Array.ConvertAll(File.ReadAllText(Path.Combine(pasta, arquivo)).Split(','), int.Parse); }
        catch (Exception) { return padrao; } // ainda não existe, ou está estragado
    }

    void Gravar(string arquivo, string texto)
    {
        try { File.WriteAllText(Path.Combine(pasta, arquivo), texto); } catch (IOException) { }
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

    List<IntPtr> Janelas()
    {
        var achadas = new List<IntPtr>();
        if (processos.Count == 0) return achadas;
        EnumWindows(delegate(IntPtr j, IntPtr nada)
        {
            uint pid;
            DateTime pedido;
            GetWindowThreadProcessId(j, out pid);
            if (!processos.Contains((int)pid) || !IsWindowVisible(j) || GetWindow(j, 4) != IntPtr.Zero) return true;
            if (fechando.TryGetValue(j, out pedido) && (DateTime.UtcNow - pedido).TotalSeconds < 5) return true; // já está saindo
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
                k.SetValue(NomeInicio, (script == null ? "\"" + Application.ExecutablePath + "\""
                    : "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\"") + " -Silencioso");
            else
                k.DeleteValue(NomeInicio, false);
        }
    }

    void Sair()
    {
        Rastro("sair " + Environment.StackTrace.Replace("\r\n", "<"));
        painel.Hide();
        FecharNavegador();
        if (abrindo || trocando) // ainda ia aparecer uma janela, que ficaria perdida fora da tela
            foreach (int id in processos)
                try { using (var p = Process.GetProcessById(id)) p.Kill(); } catch (Exception) { }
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

    delegate bool EnumProc(IntPtr j, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr j, EnumProc f, IntPtr p);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr j, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr j);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr j);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr j, uint tipo);
    [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr j);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr j, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr j, int i);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr j, int i, int v);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr j, out RECT r);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr j, out RECT r);
    [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr j, ref Point p);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr j, IntPtr depois, int x, int y, int l, int a, uint opcoes);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr j, int modo);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr j);
    [StructLayout(LayoutKind.Sequential)] struct Mouse { public int X, Y, Dados, Opcoes, Hora; public IntPtr Extra; }
    [StructLayout(LayoutKind.Sequential)] struct Entrada { public int Tipo; public Mouse Mouse; }
    [DllImport("user32.dll")] static extern uint SendInput(uint n, Entrada[] entradas, int tamanho);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr j, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr j, int id, int mod, int tecla);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr j, int id);
    [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr c);
    [DllImport("kernel32.dll")] static extern bool FreeConsole();
}
