// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

class Probe : Form {
    readonly WebView2 view = new WebView2();
    readonly string mode;
    readonly string profile;
    readonly string flags;
    Probe(string[] args) {
        mode = args[0]; profile=args[1]; flags=args[2];
        ShowInTaskbar=false; Opacity=0; Controls.Add(view);
        view.Dock=DockStyle.Fill;
        Load += Start;
    }
    async void Start(object sender, EventArgs args) {
        try {
            bool inherited=Environment.GetEnvironmentVariable("WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS")==flags;
            Console.WriteLine("mode={0} envInherited={1} elevated={2}",mode,inherited,
                new System.Security.Principal.WindowsPrincipal(System.Security.Principal.WindowsIdentity.GetCurrent())
                .IsInRole(System.Security.Principal.WindowsBuiltInRole.Administrator));
            var options=new CoreWebView2EnvironmentOptions(mode=="option"?flags:null);
            var env=await CoreWebView2Environment.CreateAsync(null,profile,options);
            await view.EnsureCoreWebView2Async(env);
            var core=view.CoreWebView2;
            Console.WriteLine("runtime={0} pid={1} uniqueProfile={2}",env.BrowserVersionString,
                core.BrowserProcessId,env.UserDataFolder.Equals(profile,StringComparison.OrdinalIgnoreCase));
            var ready=new TaskCompletionSource<bool>();
            core.NavigationCompleted+=(s,e)=>ready.TrySetResult(e.IsSuccess);
            core.SetVirtualHostNameToFolderMapping("fixture.invalid",Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"fixture"),CoreWebView2HostResourceAccessKind.DenyCors);
            core.Navigate("https://fixture.invalid/index.html");
            if(!await ready.Task) throw new Exception("navigation");
            var ok=await core.ExecuteScriptAsync("localStorage.setItem('probe','ok');document.body.textContent=localStorage.getItem('probe');document.body.textContent==='ok'");
            Console.WriteLine("DOM+storage="+ok);
            if(ok!="true")throw new Exception("storage");
            var version=await core.CallDevToolsProtocolMethodAsync("Browser.getVersion","{}");
            Console.WriteLine("DOM success, runtime API returned version="+version.Contains("protocolVersion"));
            Console.WriteLine("lang="+await core.ExecuteScriptAsync("navigator.language"));
            Console.WriteLine("Browser version API="+version);
            if(mode!="control") {
                using (var http = new System.Net.WebClient()) {
                    http.Proxy=null;
                    try { Console.WriteLine("loopback version="+http.DownloadString("http://127.0.0.1:9222/json/version").Contains("Browser")); }
                    catch(System.Net.WebException ex) {Console.WriteLine("CDP "+ex.Status);}
                }
            }
        }catch(Exception ex){Console.Error.WriteLine(ex);Environment.ExitCode=1;}
        Close();
    }
    [STAThread] static void Main(string[] args){Application.Run(new Probe(args));}
}
