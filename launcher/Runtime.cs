using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Security.Cryptography;
using System.Threading;
using System.Web.Script.Serialization;

class Component {
    public string name { get; set; }
    public string sha256 { get; set; }
    public string group { get; set; }
    public long bytes { get; set; }
    public string[] urls { get; set; }
}

static class Runtime {
    public static readonly string Root = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "data");
    public static readonly string App = Path.Combine(Root, "app");
    public static readonly string Config = Path.Combine(Root, "device.txt");
    public static readonly string Log = Path.Combine(Root, "setup.log");
    static readonly string Cache = Path.Combine(Root, "cache");
    static readonly Component[] Files;
    static readonly string Version;

    static Runtime() {
        using (var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("components.json"))
        using (var reader = new StreamReader(stream)) {
            var text = reader.ReadToEnd();
            Files = new JavaScriptSerializer().Deserialize<Component[]>(text);
            Version = Hash(System.Text.Encoding.UTF8.GetBytes(text)).Substring(0, 12);
        }
    }

    static string Hash(byte[] data) {
        using (var h = SHA256.Create()) return BitConverter.ToString(h.ComputeHash(data)).Replace("-", "");
    }

    static string PathFor(Component c) {
        return Path.Combine(c.group == "model" ? Path.Combine(App, "models") : Cache, c.name);
    }

    static bool Valid(string path, Component c) {
        if (!File.Exists(path) || new FileInfo(path).Length != c.bytes) return false;
        using (var input = File.OpenRead(path))
        using (var h = SHA256.Create())
            return BitConverter.ToString(h.ComputeHash(input)).Replace("-", "").ToLowerInvariant() == c.sha256;
    }

    static string Dir(string mode) {
        return Path.Combine(Root, "runtime-" + mode + "-" + Version);
    }

    static Component[] Selected(string mode) {
        return Files.Where(c => c.group == "base" || c.group == "model" || c.group == mode).ToArray();
    }

    public static bool UsedCpu(string mode) {
        return File.ReadAllText(Path.Combine(Dir(mode), "backend.txt")) == "cpu";
    }

    public static bool Ready(string mode) {
        if (mode != "cpu" && mode != "cu128") return false;
        var model = Files.Single(c => c.group == "model");
        return File.Exists(Path.Combine(Dir(mode), "ready")) &&
               File.Exists(Path.Combine(Dir(mode), "backend.txt")) &&
               File.Exists(Path.Combine(Dir(mode), "pythonw.exe")) &&
               File.Exists(Path.Combine(App, "desktop.py")) &&
               File.Exists(PathFor(model)) && new FileInfo(PathFor(model)).Length == model.bytes;
    }

    public static string Size(string mode) {
        double mib = Selected(mode).Sum(c => c.bytes) / 1048576.0;
        return mib > 1024 ? (mib / 1024).ToString("0.00") + " GiB" : Math.Ceiling(mib) + " MiB";
    }

    // Use bounded ranges even for multi-gigabyte wheels. A server may return the whole file.
    static void Transfer(Component c, string url, string part, Action<long> progress, CancellationToken token) {
        long pos = File.Exists(part) ? new FileInfo(part).Length : 0;
        if (pos >= c.bytes) pos = 0;
        while (pos < c.bytes) {
            token.ThrowIfCancellationRequested();
            var request = (HttpWebRequest)WebRequest.Create(url);
            request.Timeout = 60000;
            request.ReadWriteTimeout = 60000;
            request.UserAgent = "AnimeLaMa-Setup/1";
            request.AddRange(pos, Math.Min(pos + 32L*1024*1024, c.bytes) - 1);
            using (token.Register(request.Abort))
            using (var response = (HttpWebResponse)request.GetResponse()) {
                if (response.StatusCode == HttpStatusCode.OK) pos = 0;
                else if (response.StatusCode != HttpStatusCode.PartialContent ||
                         !(response.Headers["Content-Range"] ?? "").StartsWith("bytes " + pos + "-"))
                    throw new IOException("下载服务器未返回正确的文件范围");
                long start = pos;
                using (var input = response.GetResponseStream())
                using (var output = new FileStream(part, pos == 0 ? FileMode.Create : FileMode.Append)) {
                    var buf = new byte[262144];
                    int n;
                    while ((n = input.Read(buf, 0, buf.Length)) > 0) {
                        token.ThrowIfCancellationRequested();
                        if (pos + n > c.bytes) throw new IOException("文件大小不匹配");
                        output.Write(buf, 0, n);
                        pos += n;
                        progress(pos);
                    }
                }
                if (pos == start) throw new IOException("未收到数据");
            }
        }
    }

    static void Fetch(Component c, Action<long> progress, CancellationToken token) {
        string target = PathFor(c), part = target + ".part";
        if (Valid(target, c)) return;
        for (int i = 0; i < 3; i++) {
            try {
                Transfer(c, c.urls[i % c.urls.Length], part, progress, token);
                if (!Valid(part, c)) {
                    File.Delete(part);
                    throw new IOException("SHA-256 校验不一致");
                }
                if (File.Exists(target)) File.Replace(part, target, null);
                else File.Move(part, target);
                return;
            } catch (Exception ex) {
                token.ThrowIfCancellationRequested();
                File.AppendAllText(Log, c.name + " " + ex.Message + Environment.NewLine);
                if (i == 2) throw new IOException(c.name + " 下载失败\n" + ex.Message, ex);
                token.WaitHandle.WaitOne(1200);
            }
        }
    }

    static ProcessStartInfo Python(string mode, string args, bool windowless) {
        var p = new ProcessStartInfo(Path.Combine(Dir(mode), windowless ? "pythonw.exe" : "python.exe"), args);
        p.WorkingDirectory = App;
        p.UseShellExecute = false;
        p.CreateNoWindow = true;
        p.EnvironmentVariables["ANIME_LAMA_DEVICE"] = mode == "cpu" ? "cpu" : "auto";
        foreach (var key in new[]{"PYTHONHOME","PYTHONPATH","QT_PLUGIN_PATH","QML2_IMPORT_PATH"})
            p.EnvironmentVariables.Remove(key);
        return p;
    }

    public static void Launch(string mode) {
        Process.Start(Python(mode, "-X utf8 start.py", true));
    }

    public static void Install(string mode, Action<string,int> status, CancellationToken token) {
        Directory.CreateDirectory(Cache);
        Directory.CreateDirectory(Path.Combine(App, "models"));
        var files = Selected(mode);
        long total = files.Sum(c => c.bytes), done = 0;
        foreach (var c in files) {
            token.ThrowIfCancellationRequested();
            var timer = Stopwatch.StartNew();
            string label = c.group == "model" ? "修复模型" : c.name.Split('-')[0];
            status("下载或校验  " + label, (int)(done*85/total));
            Fetch(c, pos => {
                if (timer.ElapsedMilliseconds < 120) return;
                timer.Restart();
                status(label + "   " + pos/1048576 + " / " + c.bytes/1048576 + " MiB", (int)((done+pos)*85/total));
            }, token);
            done += c.bytes;
        }
        token.ThrowIfCancellationRequested();
        status("正在解压并验证运行环境…", 88);
        string dir = Dir(mode);
        Directory.CreateDirectory(dir);
        File.Delete(Path.Combine(dir, "ready"));
        using (var zip = ZipFile.OpenRead(PathFor(files.First()))) {
            foreach (var entry in zip.Entries) {
                if (entry.Name != entry.FullName) throw new InvalidDataException(entry.FullName);
                entry.ExtractToFile(Path.Combine(dir, entry.Name), true);
            }
        }
        var wheels = files.Where(c => c.name.EndsWith(".whl")).Select(c => c.name);
        File.WriteAllLines(Path.Combine(dir, "wheels.txt"), wheels);
        var info = Python(mode, "-X utf8 setup.py", false);
        info.RedirectStandardError = true;
        info.StandardErrorEncoding = System.Text.Encoding.UTF8;
        using (var p = Process.Start(info)) {
            using (token.Register(() => { try { if (!p.HasExited) p.Kill(); } catch (InvalidOperationException) {} })) {
                var errors = p.StandardError.ReadToEnd();
                p.WaitForExit();
                token.ThrowIfCancellationRequested();
                if (p.ExitCode != 0) throw new IOException("运行环境验证失败\n" + errors);
            }
        }
        File.WriteAllText(Path.Combine(dir, "ready"), Version);
        File.WriteAllText(Config, mode);
        foreach (var c in files.Where(c => c.group != "model")) {
            try { File.Delete(PathFor(c)); } catch (IOException) {}
        }
        status("准备完毕", 100);
    }
}
