// TetherLibre · aplicación de escritorio (WinForms + WebView2). Sin consola.
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

[assembly: System.Reflection.AssemblyTitle("TetherLibre")]
[assembly: System.Reflection.AssemblyProduct("TetherLibre")]
[assembly: System.Reflection.AssemblyVersion("1.0.0.0")]
[assembly: System.Reflection.AssemblyFileVersion("2026.12.24.1")]

namespace TetherLibre
{
    static class Nativo
    {
        [DllImport("user32.dll")] public static extern int RegisterWindowMessage(string s);
        [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] public static extern bool ChangeWindowMessageFilterEx(IntPtr h, int msg, int accion, IntPtr extra);
        [DllImport("user32.dll")] public static extern uint GetDpiForSystem();
        [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
        [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int valor, int tam);
        public static readonly int WM_MOSTRAR = RegisterWindowMessage("TetherLibre.Mostrar");
        public static readonly int WM_CERRAR = RegisterWindowMessage("TetherLibre.Cerrar");
    }

    static class Programa
    {
        public const string Version = "2026.12.24.1";
        // Con --bandeja (inicio con Windows) la ventana arranca oculta junto al reloj.
        public static bool EnBandeja, Reabriendo;

        [STAThread]
        static void Main()
        {
            bool nuevo;
            foreach (string a in Environment.GetCommandLineArgs()) { if (a == "--bandeja") EnBandeja = true; if (a == "--reabrir") Reabriendo = true; }
            // Misma versión ya abierta: solo se muestra. Si esta ventana reemplaza a la anterior (--reabrir), espera a que esa se cierre.
            Mutex propiaM;
            for (int i = 0; ; i++)
            {
                try { propiaM = new Mutex(true, @"Local\TetherLibre.Aplicacion." + Version, out nuevo); }
                catch (UnauthorizedAccessException) { Nativo.PostMessage((IntPtr)0xffff, Nativo.WM_MOSTRAR, IntPtr.Zero, IntPtr.Zero); return; }
                if (nuevo || !Reabriendo || i >= 60) break;
                propiaM.Dispose(); Thread.Sleep(250);
            }
            using (var propia = propiaM)
            {
                if (!nuevo) { Nativo.PostMessage((IntPtr)0xffff, Nativo.WM_MOSTRAR, IntPtr.Zero, IntPtr.Zero); return; }
                // Otra versión abierta: se le pide que se cierre; si no responde, se explica cómo cerrarla.
                Mutex general = TomarGeneral();
                if (general == null)
                {
                    if (!Reabriendo) Nativo.PostMessage((IntPtr)0xffff, Nativo.WM_CERRAR, IntPtr.Zero, IntPtr.Zero);
                    for (int i = 0; i < (Reabriendo ? 60 : 20) && general == null; i++) { Thread.Sleep(250); general = TomarGeneral(); }
                }
                if (general == null)
                {
                    Nativo.PostMessage((IntPtr)0xffff, Nativo.WM_MOSTRAR, IntPtr.Zero, IntPtr.Zero);
                    MessageBox.Show("Hay otra versión de TetherLibre abierta. Ciérrala desde su ícono junto al reloj con «Salir de TetherLibre» (o reinicia el equipo) y vuelve a abrir este.",
                        "TetherLibre", MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                try
                {
                    Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
                    Application.ThreadException += (s, e) => { Anotar("Error: " + e.Exception); MessageBox.Show("TetherLibre tuvo un error y lo anotó en su registro (diagnostico\\app.log o %LOCALAPPDATA%\\TetherLibre\\app.log):\n\n" + e.Exception.Message, "TetherLibre", MessageBoxButtons.OK, MessageBoxIcon.Warning); };
                    AppDomain.CurrentDomain.UnhandledException += (s, e) => Anotar("Error grave: " + e.ExceptionObject);
                    Anotar("Inicio de la ventana, versión " + Version);
                    try { Nativo.SetProcessDpiAwarenessContext((IntPtr)(-4)); } catch { }
                    Application.EnableVisualStyles();
                    Application.SetCompatibleTextRenderingDefault(false);
                    Application.Run(new Ventana());
                }
                finally { general.Dispose(); }
            }
        }

        public static void Anotar(string texto)
        {
            string linea = DateTime.Now.ToString("yyyy-MM-ddTHH:mm:ss") + "  " + texto + "\r\n";
            try
            {
                string d = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "TetherLibre");
                Directory.CreateDirectory(d); File.AppendAllText(Path.Combine(d, "app.log"), linea);
            }
            catch { }
            try
            {
                string d = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "diagnostico");
                Directory.CreateDirectory(d); File.AppendAllText(Path.Combine(d, "app.log"), linea);
            }
            catch { }
        }

        static Mutex TomarGeneral()
        {
            bool creado;
            Mutex m;
            try { m = new Mutex(true, @"Local\TetherLibre.Aplicacion", out creado); }
            catch (UnauthorizedAccessException) { return null; }
            if (creado) return m;
            m.Dispose();
            return null;
        }
    }

    sealed class Sesion
    {
        public string Token;
        public string Verificador;
    }

    sealed class Ventana : Form
    {
        const int Puerto = 47800;
        static readonly string Origen = "http://127.0.0.1:" + Puerto;
        static readonly string DirApp = AppDomain.CurrentDomain.BaseDirectory;
        static readonly string DirLocal = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "TetherLibre");
        static readonly string ArchSesion = Path.Combine(DirLocal, "sesion.json");

        readonly WebView2 web = new WebView2();
        readonly NotifyIcon bandeja = new NotifyIcon();
        readonly System.Windows.Forms.Timer latido = new System.Windows.Forms.Timer();
        Sesion ses;
        bool saliendo, avisoBandeja, iniciando, panelCargado;
        int fallosLatido, relanzos;
        DateTime ultimaCaida = DateTime.MinValue;
        string tema = "oscuro";

        public Ventana()
        {
            Text = "TetherLibre";
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }
            BackColor = Color.FromArgb(22, 24, 28);
            Rectangle area = Screen.FromPoint(Cursor.Position).WorkingArea;
            float esc = 1f; try { esc = Math.Max(1f, Nativo.GetDpiForSystem() / 96f); } catch { }
            Size = new Size(Math.Min((int)(1300 * esc), area.Width - 40), Math.Min((int)(880 * esc), area.Height - 40));
            MinimumSize = new Size(Math.Min(1000, area.Width - 40), Math.Min(600, area.Height - 40));
            StartPosition = FormStartPosition.CenterScreen;
            AutoScaleMode = AutoScaleMode.Dpi;
            // Oculta junto al reloj: sin tocar ShowInTaskbar, que rehace la ventana y cancela la carga del panel (E_ABORT).
            if (Programa.EnBandeja) Opacity = 0;

            web.Dock = DockStyle.Fill;
            web.DefaultBackgroundColor = Color.FromArgb(22, 24, 28);
            Controls.Add(web);

            var menu = new ContextMenuStrip();
            menu.Items.Add("Abrir TetherLibre", null, (s, e) => Mostrar());
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Salir de TetherLibre", null, (s, e) => Salir(true));
            bandeja.ContextMenuStrip = menu;
            bandeja.Icon = Icon;
            bandeja.Text = "TetherLibre";
            bandeja.Visible = true;
            bandeja.DoubleClick += (s, e) => Mostrar();
            bandeja.BalloonTipClicked += (s, e) =>
            {
                Mostrar();
                string d = destinoAviso; destinoAviso = "";
                if (d.Length > 0 && panelCargado) { try { web.CoreWebView2.PostWebMessageAsString("ir:" + d); } catch { } }
            };

            latido.Interval = 4000;
            latido.Tick += Latido;
        }

        // ---------- Ventana ----------
        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            // Si esta copia corre como administrador (inicio con Windows), Windows bloquea los mensajes de las copias
            // normales; se deja pasar solo «mostrar la ventana».
            try { Nativo.ChangeWindowMessageFilterEx(Handle, Nativo.WM_MOSTRAR, 1, IntPtr.Zero); } catch { }
            PintarMarco();
        }

        void PintarMarco()
        {
            // Barra de título del color del tema, esquinas rectas y borde fino (Windows 11; en Windows 10 solo modo oscuro).
            bool oscuro = tema != "claro";
            int v = oscuro ? 1 : 0;
            Nativo.DwmSetWindowAttribute(Handle, 20, ref v, 4);
            int esquina = 1; Nativo.DwmSetWindowAttribute(Handle, 33, ref esquina, 4);
            int titulo = oscuro ? 0x0024130d : 0x00f8f6f2; Nativo.DwmSetWindowAttribute(Handle, 35, ref titulo, 4);
            int texto = oscuro ? 0x00f2e9e4 : 0x00241e0f; Nativo.DwmSetWindowAttribute(Handle, 36, ref texto, 4);
            int borde = oscuro ? 0x004a2d22 : 0x00e4ded3; Nativo.DwmSetWindowAttribute(Handle, 34, ref borde, 4);
            BackColor = oscuro ? Color.FromArgb(22, 24, 28) : Color.FromArgb(230, 232, 236);
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == Nativo.WM_MOSTRAR) { Mostrar(); return; }
            if (m.Msg == Nativo.WM_CERRAR) { Salir(true); return; }
            base.WndProc(ref m);
        }

        bool bandejaHecha;
        string destinoAviso = "";
        protected override void OnShown(EventArgs e)
        {
            base.OnShown(e);
            if (Programa.EnBandeja && !bandejaHecha) { bandejaHecha = true; Hide(); Opacity = 1; }
        }

        void Mostrar()
        {
            Show();
            if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
            Activate();
            Nativo.SetForegroundWindow(Handle);
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (!saliendo && e.CloseReason == CloseReason.UserClosing)
            {
                // Cerrar la ventana deja TetherLibre en la bandeja: el monitoreo y la conexión siguen.
                e.Cancel = true;
                Hide();
                if (!avisoBandeja)
                {
                    avisoBandeja = true;
                    bandeja.ShowBalloonTip(4000, "TetherLibre sigue activo", "Sigue monitoreando la red. Ábrelo o ciérralo desde este ícono.", ToolTipIcon.None);
                }
                return;
            }
            base.OnFormClosing(e);
        }

        void Salir(bool cerrarVentana)
        {
            if (saliendo) return;
            saliendo = true;
            Programa.Anotar("Cerrada por el usuario");
            latido.Stop();
            if (ses != null) { try { Pedir("POST", "/api/salir", 2500); } catch { } }
            bandeja.Visible = false;
            if (cerrarVentana) Close();
        }

        // ---------- Arranque ----------
        protected override async void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            try { CoreWebView2Environment.GetAvailableBrowserVersionString(); }
            catch (WebView2RuntimeNotFoundException)
            {
                MessageBox.Show("Falta el componente Microsoft Edge WebView2 de Windows. Instálalo desde https://go.microsoft.com/fwlink/p/?LinkId=2124703 y vuelve a abrir TetherLibre.",
                    "TetherLibre", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                Salir(true);
                return;
            }
            Directory.CreateDirectory(DirLocal);
            var entorno = await CoreWebView2Environment.CreateAsync(null, Path.Combine(DirLocal, "WebView2"));
            await web.EnsureCoreWebView2Async(entorno);
            var c = web.CoreWebView2;
            c.Settings.AreDevToolsEnabled = false;
            c.Settings.AreDefaultContextMenusEnabled = false;
            c.Settings.IsStatusBarEnabled = false;
            c.Settings.AreBrowserAcceleratorKeysEnabled = false;
            c.Settings.IsZoomControlEnabled = false;
            c.Settings.IsPasswordAutosaveEnabled = false;
            c.Settings.IsGeneralAutofillEnabled = false;
            c.NavigationStarting += (s, a) =>
            {
                string u = a.Uri ?? "";
                if (!(u.StartsWith(Origen + "/") || u.StartsWith("data:") || u == "about:blank")) a.Cancel = true;
            };
            c.NewWindowRequested += (s, a) => { a.Handled = true; };
            c.WebMessageReceived += Mensaje;
            // El panel sabe así que esta ventana puede volver a abrirse sola después de una actualización.
            c.NavigationCompleted += (s, a) => { try { if (a.IsSuccess && (c.Source ?? "").StartsWith(Origen + "/")) c.PostWebMessageAsString("ventana:reabre"); } catch { } };
            c.ProcessFailed += (s, a) => { if (!saliendo) BeginInvoke((Action)(() => Pagina("El panel se cerró de forma inesperada.", true))); };
            await Iniciar();
        }

        async Task Iniciar()
        {
            if (iniciando) return;
            iniciando = true;
            panelCargado = false;
            latido.Stop();
            Pagina("Iniciando TetherLibre…", false);
            string error = await Task.Run(() => PrepararServidor());
            iniciando = false;
            if (error != null)
            {
                Programa.Anotar("Arranque: " + error); Pagina(error, true);
                // Tras una caída se sigue esperando al motor aunque «Volver a intentar» haya fallado.
                if (relanzos > 0 && !saliendo) EsperarMotor(true);
                return;
            }
            Programa.Anotar("Panel conectado al motor");
            panelCargado = true;
            fallosLatido = 0;
            web.CoreWebView2.Navigate(Origen + "/#t=" + ses.Token);
            latido.Start();
        }

        string PrepararServidor()
        {
            ses = LeerSesion();
            string estado = Comprobar(ses);
            if (estado == "ok") return null;
            if (estado == "viejo")
            {
                Programa.Anotar("Se encontró el motor de otra versión; se apaga");
                try { Pedir("POST", "/api/salir", 3000); } catch { }
                for (int i = 0; i < 40 && AlguienEscucha(); i++) Thread.Sleep(250);
                if (AlguienEscucha()) return "Sigue abierto el motor de una versión anterior de TetherLibre. Reinicia el equipo y vuelve a abrir TetherLibre.";
                estado = "nadie";
            }
            if (estado == "otro")
                return "El puerto " + Puerto + " no responde como TetherLibre: puede ser otro programa, TetherLibre abierto en otra cuenta de Windows o el motor ocupado. Espera unos segundos y vuelve a intentar.";
            // Si la tarea ya abrió el motor tras una caída, puede estar arrancando con la sesión guardada: se usa la misma.
            if (relanzos == 0 || ses == null)
            {
                ses = new Sesion { Token = Aleatorio(32), Verificador = Aleatorio(32) };
                File.WriteAllText(ArchSesion, "{\"token\":\"" + ses.Token + "\",\"verificador\":\"" + ses.Verificador + "\"}", new UTF8Encoding(false));
            }
            string servidor = Path.Combine(DirApp, "scripts", "servidor.ps1");
            if (!File.Exists(servidor)) return "Falta el archivo scripts\\servidor.ps1 junto a TetherLibre.exe.";
            // Primero por la tarea «TetherLibre Motor» que deja el motor: así Windows no pide permiso cada vez.
            if (LanzarPorTarea())
            {
                bool otraCopia = false;
                for (int i = 0; i < 80; i++)
                {
                    Thread.Sleep(500);
                    string c = Comprobar(ses);
                    if (c == "ok") return null;
                    if (c == "viejo")
                    {
                        // La tarea abrió el motor de otra copia de TetherLibre: se cierra y se abre el de esta carpeta.
                        Programa.Anotar("La tarea abrió el motor de otra copia de TetherLibre; se cierra");
                        try { Pedir("POST", "/api/salir", 3000); } catch { }
                        for (int k = 0; k < 40 && AlguienEscucha(); k++) Thread.Sleep(250);
                        otraCopia = true; break;
                    }
                    // Si el motor anterior aún se cerraba, la tarea ignoró el arranque: se vuelve a pedir.
                    if (i % 6 == 5 && c == "nadie") LanzarPorTarea();
                }
                if (!otraCopia) Programa.Anotar("La tarea del motor no respondió; se abre pidiendo permiso");
                if (AlguienEscucha()) return "El servidor de TetherLibre no respondió. Vuelve a intentarlo; si sigue igual, reinicia el equipo.";
            }
            var psi = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"),
                "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + servidor + "\" -Token " + ses.Token + " -Verificador " + ses.Verificador);
            psi.UseShellExecute = true;
            psi.Verb = "runas";
            psi.WindowStyle = ProcessWindowStyle.Hidden;
            try { Process.Start(psi); }
            catch (Win32Exception ex)
            {
                if (ex.NativeErrorCode == 1223) return "TetherLibre necesita el permiso de administrador para crear la conexión de red.";
                return "No se pudo iniciar el servidor: " + ex.Message;
            }
            for (int i = 0; i < 80; i++)
            {
                Thread.Sleep(500);
                if (Comprobar(ses) == "ok") return null;
            }
            return "El servidor de TetherLibre no respondió. Vuelve a intentarlo; si sigue igual, reinicia el equipo.";
        }

        static bool LanzarPorTarea()
        {
            try
            {
                var psi = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "schtasks.exe"), "/Run /TN \"TetherLibre Motor\"");
                psi.UseShellExecute = false; psi.CreateNoWindow = true;
                using (var p = Process.Start(psi)) return p.WaitForExit(10000) && p.ExitCode == 0;
            }
            catch { return false; }
        }

        void Latido(object s, EventArgs e)
        {
            if (!panelCargado || iniciando || saliendo) return;
            Task.Run(() => Comprobar(ses)).ContinueWith(t =>
            {
                if (t.Result == "ok") { fallosLatido = 0; return; }
                if (++fallosLatido >= 3 && !saliendo && panelCargado) { panelCargado = false; latido.Stop(); EsperarMotor(); }
            }, TaskScheduler.FromCurrentSynchronizationContext());
        }

        // Si el motor se reinicia (actualización o «Reiniciar ahora»), vuelve solo con la misma sesión y el panel se recarga. Si
        // en 20 s no hay nadie, se cayó: se abre con la tarea del motor (sin pedir permiso) y se insiste cada 30 s, hasta 10
        // veces en 10 minutos (si se cae sin parar, no se insiste). Al minuto se ofrece «Volver a intentar», pero se sigue esperando.
        async void EsperarMotor(bool conError = false)
        {
            Programa.Anotar("El motor dejó de responder; se espera a que vuelva");
            if (!conError) Pagina("Reconectando con TetherLibre…", false);
            DateTime limite = DateTime.Now.AddSeconds(60);
            if ((DateTime.Now - ultimaCaida).TotalMinutes > 10) relanzos = 0;
            ultimaCaida = DateTime.Now;
            bool avisado = conError; DateTime abrir = DateTime.Now.AddSeconds(20);
            while (!saliendo)
            {
                string r = await Task.Run(() => Comprobar(ses));
                // «Volver a intentar» ya se encarga.
                if (saliendo || iniciando || panelCargado) return;
                if (r != "nadie") abrir = DateTime.Now.AddSeconds(20);
                else if (DateTime.Now >= abrir && relanzos < 10)
                {
                    abrir = DateTime.Now.AddSeconds(30);
                    relanzos++; Programa.Anotar("El motor no está; se abre de nuevo");
                    await Task.Run(() => LanzarPorTarea());
                    if (saliendo || iniciando || panelCargado) return;
                }
                if (r == "ok")
                {
                    Programa.Anotar("El motor volvió");
                    panelCargado = true; fallosLatido = 0;
                    web.CoreWebView2.Navigate(Origen + "/#t=" + ses.Token);
                    latido.Start();
                    return;
                }
                // El motor nuevo es de otra versión y en la carpeta ya está la ventana que le corresponde: se abre esa.
                if (r == "viejo" && ExeNuevoEnDisco()) { Reabrir(); return; }
                if (!avisado && DateTime.Now > limite)
                {
                    avisado = true; Programa.Anotar("El motor no volvió en un minuto"); Pagina("TetherLibre se detuvo.", true);
                    if (!Visible) bandeja.ShowBalloonTip(10000, "TetherLibre se detuvo", "No está midiendo ni compartiendo el internet del celular. Ábrelo desde este ícono.", ToolTipIcon.Warning);
                }
                await Task.Delay(1000);
            }
        }

        static bool ExeNuevoEnDisco()
        {
            try { return new Version(FileVersionInfo.GetVersionInfo(Path.Combine(DirApp, "TetherLibre.exe")).FileVersion) != new Version(Programa.Version); }
            catch { return false; }
        }

        // Abre de nuevo TetherLibre.exe de su carpeta (la versión recién instalada) y cierra esta ventana sin apagar el motor.
        void Reabrir()
        {
            string exe = Path.Combine(DirApp, "TetherLibre.exe");
            if (saliendo || !File.Exists(exe)) return;
            try
            {
                var psi = new ProcessStartInfo(exe, Visible ? "--reabrir" : "--reabrir --bandeja");
                psi.UseShellExecute = false; psi.WorkingDirectory = DirApp;
                Process.Start(psi);
            }
            catch (Exception ex) { Programa.Anotar("No se pudo abrir la versión nueva: " + ex.Message); return; }
            Programa.Anotar("Se abre la versión nueva de la ventana");
            saliendo = true; latido.Stop(); bandeja.Visible = false; Close();
        }

        // ---------- Mensajes del panel ----------
        void Mensaje(object s, CoreWebView2WebMessageReceivedEventArgs a)
        {
            string origen = a.Source ?? "";
            bool dePanel = origen.StartsWith(Origen + "/");
            bool deAviso = origen.StartsWith("data:") || origen == "about:blank";
            string m;
            try { m = a.TryGetWebMessageAsString(); } catch { return; }
            if (dePanel && (m == "tema:claro" || m == "tema:oscuro")) { tema = m.Substring(5); PintarMarco(); }
            else if (dePanel && m == "cerrar-app") { saliendo = true; latido.Stop(); bandeja.Visible = false; Close(); }
            else if (dePanel && m == "acceso-directo") CrearAccesoDirecto();
            else if (dePanel && m == "reabrir") Reabrir();
            else if (dePanel && m.StartsWith("abrir:")) AbrirEnlace(m.Substring(6));
            else if (dePanel && m.StartsWith("notificar:"))
            {
                // Aviso junto al reloj (límite de datos, programa nuevo, malware). Formato «destino|texto»: al tocarlo se abre
                // la ventana en la sección del panel donde se puede actuar.
                string t = m.Substring(10).Trim(), dest = "";
                int barra = t.IndexOf('|');
                if (barra >= 0 && barra < 200) { dest = t.Substring(0, barra); t = t.Substring(barra + 1).Trim(); }
                if (t.Length > 0)
                {
                    if (t.Length > 240) t = t.Substring(0, 240);
                    destinoAviso = dest;
                    try { bandeja.ShowBalloonTip(8000, t.StartsWith("Posible malware") ? "TetherLibre · seguridad" : "TetherLibre", t, t.StartsWith("Posible malware") ? ToolTipIcon.Error : ToolTipIcon.Warning); } catch { }
                }
            }
            else if (deAviso && m == "reintentar") { Iniciar().ContinueWith(t => { }); }
        }

        // Solo se abren páginas de consulta conocidas (en el navegador del usuario, sin permisos de administrador) y algunos
        // ajustes de Windows; cualquier otra dirección se ignora.
        static readonly string[] SitiosPermitidos = { "www.virustotal.com", "www.abuseipdb.com", "who.is", "ipinfo.io" };
        static readonly string[] AjustesPermitidos = { "ms-settings:remotedesktop", "ms-settings:delivery-optimization", "ms-settings:network-status", "ms-settings:windowsdefender" };
        void AbrirEnlace(string url)
        {
            try
            {
                bool ok = Array.IndexOf(AjustesPermitidos, url) >= 0;
                Uri u;
                if (!ok && Uri.TryCreate(url, UriKind.Absolute, out u) && u.Scheme == Uri.UriSchemeHttps && Array.IndexOf(SitiosPermitidos, u.Host) >= 0 && url.Length < 400) ok = true;
                if (!ok) { Programa.Anotar("Enlace no permitido: " + (url.Length > 80 ? url.Substring(0, 80) : url)); return; }
                var psi = new ProcessStartInfo(url); psi.UseShellExecute = true;
                Process.Start(psi);
            }
            catch (Exception ex) { Programa.Anotar("No se pudo abrir el enlace: " + ex.Message); }
        }

        void CrearAccesoDirecto()
        {
            try
            {
                string escritorio = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                Type t = Type.GetTypeFromProgID("WScript.Shell");
                object shell = Activator.CreateInstance(t);
                object lnk = t.InvokeMember("CreateShortcut", System.Reflection.BindingFlags.InvokeMethod, null, shell, new object[] { Path.Combine(escritorio, "TetherLibre.lnk") });
                Type tl = lnk.GetType();
                tl.InvokeMember("TargetPath", System.Reflection.BindingFlags.SetProperty, null, lnk, new object[] { Application.ExecutablePath });
                tl.InvokeMember("WorkingDirectory", System.Reflection.BindingFlags.SetProperty, null, lnk, new object[] { DirApp });
                tl.InvokeMember("Description", System.Reflection.BindingFlags.SetProperty, null, lnk, new object[] { "TetherLibre" });
                tl.InvokeMember("Save", System.Reflection.BindingFlags.InvokeMethod, null, lnk, null);
                bandeja.ShowBalloonTip(3000, "TetherLibre", "Acceso directo creado en el escritorio.", ToolTipIcon.None);
            }
            catch (Exception ex)
            {
                bandeja.ShowBalloonTip(3000, "TetherLibre", "No se pudo crear el acceso directo: " + ex.Message, ToolTipIcon.Warning);
            }
        }

        // ---------- Página de inicio y de error ----------
        void Pagina(string texto, bool conBoton)
        {
            bool oscuro = tema != "claro";
            string fondo = oscuro ? "#16181c" : "#e6e8ec", tx = oscuro ? "#ecf9fb" : "#1a1c20", tx2 = oscuro ? "#b0bac5" : "#4a5260";
            string acento = oscuro ? "#1bd96a" : "#00af5c", sobre = oscuro ? "#0b2615" : "#ffffff", pirita = oscuro ? "#ffa347" : "#c76e00";
            string boton = conBoton
                ? "<button onclick=\"window.chrome.webview.postMessage('reintentar')\">Volver a intentar</button>"
                : "<div class=\"barra\"><i></i></div>";
            string html = "<!DOCTYPE html><html lang=\"es\"><head><meta charset=\"utf-8\"><style>" +
                "html,body{height:100%;margin:0;background:" + fondo + ";color:" + tx + ";font:14px 'Segoe UI',sans-serif;display:grid;place-items:center}" +
                ".c{text-align:center;max-width:520px;padding:24px}" +
                "h1{font:600 26px 'Segoe UI Semibold','Segoe UI',sans-serif;margin:0 0 10px;letter-spacing:.01em}" +
                "p{color:" + tx2 + ";margin:0 0 22px;line-height:1.5}" +
                ".marca{width:44px;height:44px;margin:0 auto 18px;background:" + acento + ";clip-path:polygon(0 0,calc(100% - 10px) 0,100% 10px,100% 100%,0 100%);position:relative}" +
                ".marca:after{content:'';position:absolute;top:0;right:0;width:10px;height:10px;background:linear-gradient(225deg,transparent 45%," + pirita + " 45%," + pirita + " 60%,transparent 60%)}" +
                "button{cursor:pointer;border:0;background:" + acento + ";color:" + sobre + ";font:600 13px 'Segoe UI',sans-serif;padding:9px 20px;border-radius:10px}" +
                ".barra{width:220px;height:2px;margin:0 auto;background:rgba(127,140,170,.25);overflow:hidden}" +
                ".barra i{display:block;width:40%;height:100%;background:" + acento + ";animation:a 1.1s ease-in-out infinite}" +
                "@keyframes a{from{transform:translateX(-100%)}to{transform:translateX(250%)}}" +
                "</style></head><body><div class=\"c\"><div class=\"marca\"></div><h1>TetherLibre</h1><p>" + WebUtility.HtmlEncode(texto) + "</p>" + boton + "</div></body></html>";
            if (web.CoreWebView2 != null) web.CoreWebView2.NavigateToString(html);
        }

        // ---------- Servidor: sesión y verificación ----------
        static Sesion LeerSesion()
        {
            try
            {
                string j = File.ReadAllText(ArchSesion, Encoding.UTF8);
                var t = Regex.Match(j, "\"token\"\\s*:\\s*\"([A-Za-z0-9_-]{43,64})\"");
                var v = Regex.Match(j, "\"verificador\"\\s*:\\s*\"([A-Za-z0-9_-]{43,64})\"");
                if (t.Success && v.Success) return new Sesion { Token = t.Groups[1].Value, Verificador = v.Groups[1].Value };
            }
            catch { }
            return null;
        }

        static bool AlguienEscucha()
        {
            using (var c = new TcpClient())
            {
                try { return c.ConnectAsync("127.0.0.1", Puerto).Wait(800); } catch { return false; }
            }
        }

        string Comprobar(Sesion s)
        {
            // "ok" = es nuestro servidor (prueba HMAC correcta); "nadie" = no hay servidor; "otro" = alguien más ocupa el puerto.
            if (!AlguienEscucha()) return "nadie";
            if (s == null) return "otro";
            try
            {
                string reto = Aleatorio(24);
                string r = Pedir("GET", "/api/ping?n=" + reto, 8000, s);
                var m = Regex.Match(r, "\"prueba\"\\s*:\\s*\"([A-Za-z0-9_-]+)\"");
                if (m.Success && IgualesConstante(m.Groups[1].Value, Hmac(s.Verificador, reto)))
                {
                    var v = Regex.Match(r, "\"version\"\\s*:\\s*\"([0-9.]+)\"");
                    return (v.Success && v.Groups[1].Value == Programa.Version) ? "ok" : "viejo";
                }
            }
            catch { }
            return "otro";
        }

        string Pedir(string metodo, string ruta, int ms, Sesion s = null)
        {
            s = s ?? ses;
            var req = (HttpWebRequest)WebRequest.Create(Origen + ruta);
            req.Method = metodo; req.Proxy = null; req.Timeout = ms; req.ReadWriteTimeout = ms;
            req.Headers.Add("Authorization", "Bearer " + s.Token);
            if (metodo == "POST")
            {
                byte[] b = Encoding.UTF8.GetBytes("{}");
                req.ContentType = "application/json"; req.ContentLength = b.Length;
                using (var st = req.GetRequestStream()) st.Write(b, 0, b.Length);
            }
            using (var resp = (HttpWebResponse)req.GetResponse())
            using (var sr = new StreamReader(resp.GetResponseStream(), Encoding.UTF8))
                return sr.ReadToEnd();
        }

        static string B64Url(byte[] b) { return Convert.ToBase64String(b).TrimEnd(new[] { '=' }).Replace('+', '-').Replace('/', '_'); }
        static string Aleatorio(int n) { var b = new byte[n]; using (var r = RandomNumberGenerator.Create()) r.GetBytes(b); return B64Url(b); }
        static string Hmac(string clave, string texto) { using (var h = new HMACSHA256(new UTF8Encoding(false).GetBytes(clave))) return B64Url(h.ComputeHash(new UTF8Encoding(false).GetBytes(texto))); }
        static bool IgualesConstante(string a, string b)
        {
            if (a == null || b == null || a.Length != b.Length) return false;
            int d = 0;
            for (int i = 0; i < a.Length; i++) d |= a[i] ^ b[i];
            return d == 0;
        }
    }
}
