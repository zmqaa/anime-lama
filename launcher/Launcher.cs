using System;
using System.IO;
using System.Net;
using System.Threading;
using System.Threading.Tasks;
using System.Drawing;
using System.Windows.Forms;
using System.Management;
using System.Linq;

class Launcher : Form {
    Label status;
    RadioButton cpu, gpu;
    ProgressBar bar;
    Button start, cancel;
    CancellationTokenSource running;
    string Mode { get { return gpu.Checked ? "cu128" : "cpu"; } }

    static string Detect() {
        try {
            using (var search = new ManagementObjectSearcher("SELECT Name FROM Win32_VideoController"))
            using (var adapters = search.Get())
                foreach (ManagementObject adapter in adapters) {
                    string name = Convert.ToString(adapter["Name"]);
                    if (name.IndexOf("NVIDIA", StringComparison.OrdinalIgnoreCase) >= 0) return name;
                }
        } catch (Exception) { }
        return "";
    }

    T Place<T>(T control, int x, int y, int w, int h, string text) where T:Control {
        control.SetBounds(x,y,w,h);
        control.Text = text;
        Controls.Add(control);
        return control;
    }

    Button ActionButton(int x, int width, string label, Color background) {
        var b = Place(new Button(), x, 294, width, 36, label);
        b.FlatStyle = FlatStyle.Flat;
        b.FlatAppearance.BorderSize = 0;
        b.BackColor = background;
        return b;
    }

    Launcher(string previous) {
        Text = "Anime LaMa";
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        Font = new Font("Microsoft YaHei UI", 10);
        BackColor = Color.FromArgb(29,29,32);
        ForeColor = Color.WhiteSmoke;
        ClientSize = new Size(528,354);
        AutoScaleDimensions = new SizeF(96,96);
        AutoScaleMode = AutoScaleMode.Dpi;
        string card = Detect();
        Place(new Label(),24,20,480,36,"选择运行方式").Font = new Font(Font.FontFamily,15);
        Place(new Label(),26,62,480,27,card == "" ? "未检测到 NVIDIA 显卡，建议使用 CPU。" : "检测到 " + card).AutoEllipsis = true;
        cpu = Place(new RadioButton(),28,100,470,30,"CPU 通用模式     " + Runtime.Size("cpu"));
        gpu = Place(new RadioButton(),28,139,470,30,"NVIDIA GPU 加速     " + Runtime.Size("cu128"));
        Place(new Label(),26,184,485,28,"包含模型和运行组件。安装完成后可离线使用。").ForeColor = Color.Silver;
        status = Place(new Label(),26,222,476,28,"");
        status.AutoEllipsis = true;
        bar = Place(new ProgressBar(),28,254,470,7,"");
        cancel = ActionButton(236,92,"退出",Color.FromArgb(56,56,62));
        start = ActionButton(340,158,"下载并启动",Color.FromArgb(70,105,199));
        cpu.CheckedChanged += delegate { RefreshMode(); };
        gpu.CheckedChanged += delegate { RefreshMode(); };
        gpu.Checked = previous == "cu128" || (previous != "cpu" && card != "");
        cpu.Checked = !gpu.Checked;
        start.Click += async delegate { await Install(); };
        cancel.Click += delegate { Close(); };
        FormClosing += (s,e) => {
            if (running != null) {
                e.Cancel = true;
                running.Cancel();
                status.Text = "正在取消…";
            }
        };
    }

    void RefreshMode() {
        bool ready = Runtime.Ready(Mode);
        start.Text = ready ? "启动" : "下载并启动";
        status.Text = ready ? "已安装。按住 Ctrl 点击启动可重新下载。" :
            (gpu.Checked ? "建议预留 10 GB，需兼容的 NVIDIA 驱动。" : "建议预留 2 GB 可用磁盘空间。");
    }

    async Task Install() {
        var mode = Mode;
        var reinstall = (ModifierKeys & Keys.Control) != 0;
        running = new CancellationTokenSource();
        cpu.Enabled = gpu.Enabled = start.Enabled = false;
        cancel.Text = "取消";
        bool launched = false;
        try {
            if (!Runtime.Ready(mode) || reinstall)
                await Task.Run(() => Runtime.Install(mode, (label,pct) => BeginInvoke(new Action(() => {
                    status.Text = label; bar.Value = pct;
                })), running.Token));
            File.WriteAllText(Runtime.Config, mode);
            if (mode == "cu128" && Runtime.UsedCpu(mode))
                MessageBox.Show("GPU 初始化未通过，当前使用 CPU。可检查显卡驱动后重新启动。", Text);
            Runtime.Launch(mode);
            launched = true;
        } catch (OperationCanceledException) {
            status.Text = "已取消。重新下载时将复用已下载的文件。";
        } catch (Exception ex) {
            Report(ex, false);
            status.Text = "准备失败，请检查网络和磁盘空间后重试。";
        } finally {
            running.Dispose();
            running = null;
            cpu.Enabled = gpu.Enabled = start.Enabled = true;
            cancel.Text = "退出";
            if (launched) Close();
        }
    }

    static void Report(Exception ex, bool unattended) {
        try { File.AppendAllText(Runtime.Log, ex + Environment.NewLine); } catch (IOException) {}
        if (!unattended) MessageBox.Show(ex.Message.Substring(0, Math.Min(380,ex.Message.Length)) +
            "\n详见 data\\setup.log。请将程序解压至可写目录。", "Anime LaMa", MessageBoxButtons.OK, MessageBoxIcon.Warning);
    }

    [STAThread]
    static int Main(string[] args) {
        bool unattended = args.Length == 1 && (args[0] == "--install-cpu" || args[0] == "--install-cu128");
        try {
            Application.EnableVisualStyles();
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
            Directory.CreateDirectory(Runtime.Root);
            using (var guard = new FileStream(Path.Combine(Runtime.Root, "setup.lock"),FileMode.OpenOrCreate,FileAccess.Write,FileShare.None)) {
                if (unattended) {
                    Runtime.Install(args[0].Substring(10), (s,n) => {}, CancellationToken.None);
                    return 0;
                }
                string mode = File.Exists(Runtime.Config) ? File.ReadAllText(Runtime.Config).Trim() : "";
                if (Runtime.Ready(mode) && (ModifierKeys & Keys.Shift) == 0) Runtime.Launch(mode);
                else Application.Run(new Launcher(mode));
            }
            return 0;
        } catch (Exception e) { Report(e, unattended); return 1; }
    }
}
