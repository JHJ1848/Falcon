// Local publishing fixture and independent, bounded Windows update helper.
// .NET Framework 4.8, no installer, no HTTP.sys reservations, no elevated rights.
using System;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Diagnostics;
using System.Collections.Generic;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

class FlightService {
    static readonly string Root = AppDomain.CurrentDomain.BaseDirectory;
    static readonly string Data = Path.Combine(Environment.GetEnvironmentVariable("APPDATA") ?? Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Godot", "app_userdata", "FalconPlatform");
    static readonly string Core = Path.Combine(Root,"Falcon.pck");
    static readonly string Depot = Path.Combine(Root,"Depot");
    static string Local(string file) { return Path.Combine(Data,file); }
    static void Log(string info) {
        try { Directory.CreateDirectory(Data); File.AppendAllText(Local("update.log"),DateTime.UtcNow.ToString("s")+" "+info+Environment.NewLine); } catch {}
    }
    static int Main(string[] a) {
        try {
            if (a.Length==3 && a[0]=="serve") { Serve(int.Parse(a[1]),int.Parse(a[2])); return 0; }
            if (a.Length==3 && a[0]=="apply" && Regex.IsMatch(a[2],@"^[a-f0-9]{32}$")) {
                return Apply(int.Parse(a[1]),a[2]);
            }
        } catch(Exception ex) { Log(ex.ToString()); }
        return 1;
    }
    static void Serve(int pid, int port) {
        if (port < 1024 || port > 65535 || !Directory.Exists(Depot)) return;
        using (Process parent=Process.GetProcessById(pid)) {
            TcpListener listener = new TcpListener(IPAddress.Loopback,port);
            listener.ExclusiveAddressUse=true;
            listener.Start(8);
            try {
                while(!parent.HasExited) {
                    if (!listener.Pending()) { Thread.Sleep(12); continue; }
                    using(TcpClient peer=listener.AcceptTcpClient()) {
                        peer.ReceiveTimeout=1800;peer.SendTimeout=2500;peer.NoDelay=true;
                        try { Send(peer.GetStream()); } catch(IOException) {} catch(SocketException) {}
                    }
                }
            } finally {listener.Stop();}
        }
    }
    static void Reply(Stream s,string status,string extra,long length) {
        byte[] b=Encoding.ASCII.GetBytes("HTTP/1.1 "+status+"\r\nConnection: close\r\nAccept-Ranges: bytes\r\nContent-Type: application/octet-stream\r\nContent-Length: "+length+"\r\n"+extra+"\r\n");
        s.Write(b,0,b.Length);
    }
    static void Send(NetworkStream s) {
        byte[] head=new byte[8192];
        int count=0;
        while (count<head.Length) {
            int read=s.Read(head,count,head.Length-count);
            if(read<=0)return;
            count+=read;
            if(count>=4 && head[count-4]==13 && head[count-3]==10 && head[count-2]==13 && head[count-1]==10)break;
        }
        string request=Encoding.ASCII.GetString(head,0,count);
        Match m=Regex.Match(request,@"^GET /(catalog\.json|[a-zA-Z0-9_-]{1,80}\.(?:pck|delta)) HTTP/1\.[01]\r\n");
        if(!m.Success) {Reply(s,"404 Not Found","",0);return;}
        string path=Path.Combine(Depot,m.Groups[1].Value);
        if(!File.Exists(path) || (File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0) {Reply(s,"404 Not Found","",0);return;}
        using(FileStream f=File.OpenRead(path)) {
            long start=0,end=f.Length-1;
            Match range=Regex.Match(request,@"(?i)\r\nrange:\s*bytes=(\d+)-(\d*)\r\n");
            if(range.Success) {
                if(!long.TryParse(range.Groups[1].Value,out start) || (range.Groups[2].Length>0 && !long.TryParse(range.Groups[2].Value,out end)) ||
                   start<0 || end>=f.Length || start>end) {Reply(s,"416 Range Not Satisfiable","",0);return;}
            }
            Reply(s,range.Success?"206 Partial Content":"200 OK",range.Success?"Content-Range: bytes "+start+"-"+end+"/"+f.Length+"\r\n":"",end-start+1);
            f.Position=start;
            byte[] buf=new byte[65536];
            while(f.Position<=end) {
                int n=f.Read(buf,0,(int)Math.Min(buf.Length,end-f.Position+1));
                if(n==0)return;
                s.Write(buf,0,n);
                // Make progress, pause and range resumes observable on a fast local SSD.
                if(f.Length>2*1024*1024 && ((f.Position-start)%524288)==0)Thread.Sleep(6);
            }
        }
    }
    static string Digest(string file) {
        using(var h=SHA256.Create())using(var f=File.OpenRead(file))
            return BitConverter.ToString(h.ComputeHash(f)).Replace("-","").ToLowerInvariant();
    }
    static Dictionary<string,object> CoreUpdate() {
        var json=new JavaScriptSerializer();
        var outer=json.Deserialize<Dictionary<string,object>>(File.ReadAllText(Local("channel.json")));
        byte[] data=Convert.FromBase64String((string)outer["payload"]);
        using(var rsa=new RSACryptoServiceProvider(new CspParameters(24))) {
            rsa.PersistKeyInCsp=false;
            rsa.FromXmlString(Pin.PublicKey);
            if(!rsa.VerifyData(data, CryptoConfig.MapNameToOID("SHA256"), Convert.FromBase64String((string)outer["signature"])))throw new InvalidDataException("Bad catalog signature");
        }
        var manifest=json.Deserialize<Dictionary<string,object>>(Encoding.UTF8.GetString(data));
        if ((string)manifest["app"]!="falcon.windows" || Convert.ToInt32(manifest["schema"])!=1)throw new InvalidDataException("Wrong target");
        return (Dictionary<string,object>)manifest["core"];
    }
    static void Build(string delta,string next,long size) {
        using(var input=new BinaryReader(File.OpenRead(delta)))
        using(var source=File.OpenRead(Core))
        using(var target=new FileStream(next,FileMode.CreateNew,FileAccess.Write,FileShare.None)) {
            if(Encoding.ASCII.GetString(input.ReadBytes(4))!="FDP1" || input.ReadInt64()!=size || size<=0 || size>8589934592L)throw new InvalidDataException();
            var buf=new byte[65536];
            while(target.Length<size) {
                long offset=input.ReadInt64();
                int n=(int)Math.Min(buf.Length,size-target.Length);
                Stream s=input.BaseStream;
                if (offset!=-1) {
                    if (offset<0 || offset>source.Length-n)throw new InvalidDataException("Offset");
                    s=source;s.Position=offset;
                }
                int total=0;
                while(total<n) {
                    int nr=s.Read(buf,total,n-total);
                    if(nr==0)throw new EndOfStreamException();
                    total+=nr;
                }
                target.Write(buf,0,n);
            }
            if(input.BaseStream.Position!=input.BaseStream.Length)throw new InvalidDataException("Trailer");
            target.Flush(true);
        }
    }
    static Process Launch(string args) {
        var si=new ProcessStartInfo(Path.Combine(Root,"Falcon.exe"),args);
        si.UseShellExecute=false;si.WorkingDirectory=Root;
        if(args.StartsWith("--headless "))si.CreateNoWindow=true;
        return Process.Start(si);
    }
    static int Apply(int pid,string token) {
        string backup=Core+".previous", next=Core+"."+token+".staged", ack=Local("boot-"+token+".ok");
        bool swapped=false, closed=false;
        // Only an isolated smoke-test *copy* of this signed PCK uses the headless handshake.
        bool qa=File.Exists(Path.Combine(Root,"platform.qa")) && Environment.GetEnvironmentVariable("FALCON_SMOKE")=="isolated";
        string flags=qa?"--headless --audio-driver Dummy --log-file \""+Local("restart-"+token+".log")+"\" --max-fps 60 --quit-after 1200 ":"";
        try {
            try { using(var parent=Process.GetProcessById(pid)) {
                if(!parent.WaitForExit(30000))throw new TimeoutException("Game still running");
            }}catch(ArgumentException){}
            closed=true;
            var c=CoreUpdate();
            string delta=Local("core.delta");
            if ((string)c["name"]!="core.delta" || Digest(Core)!=(string)c["source"] || Digest(delta)!=(string)c["sha"])
                throw new InvalidDataException("Wrong input or delta digest");
            if(File.Exists(ack))throw new InvalidDataException("Used token");
            long required=Convert.ToInt64(c["installed"]);
            string volume=Path.GetPathRoot(Core);
            if(!volume.StartsWith(@"\\") && new DriveInfo(volume).AvailableFreeSpace<required+8L*1024L*1024L)
                throw new IOException("Insufficient space on the game volume");
            Build(delta,next,required);
            if(Digest(next)!=(string)c["target"])throw new InvalidDataException("Output hash mismatch");
            File.Replace(next,Core,backup);
            swapped=true;
            Log("candidate "+c["version"]);
            using(Process game=Launch(flags+"-- --after-update="+token)) {
                for(int i=0;i<900;i++) {
                    if(File.Exists(ack) && File.ReadAllText(ack)==(string)c["version"]) {
                        swapped=false;
                        Log("ready "+c["version"]);
                        // Cleanup failures cannot invalidate a booted release or launch a second instance.
                        try { File.Delete(ack);File.Delete(delta); } catch(Exception ex) { Log("defer cleanup: "+ex.Message); }
                        return 0;
                    }
                    if(game.HasExited)break;
                    Thread.Sleep(100);
                }
                // Never terminate the player. Restore after the candidate closes.
                if(!game.HasExited)game.WaitForExit();
            }
            throw new InvalidDataException("Candidate did not acknowledge startup");
        } catch(Exception ex) {
            Log("rejected: "+ex.Message);
            if(swapped) {
                File.Replace(backup,Core,null);
                Log("rolled back to previous build");
            }
            if(swapped && File.Exists(ack))File.Delete(ack);
            if(closed) {
                File.WriteAllText(Local("update-failed.txt"),ex.Message);
                using(var restored=Launch(flags+"-- --update-failed")){}
            }
            return 2;
        } finally {if(File.Exists(next))File.Delete(next);}
    }
}
