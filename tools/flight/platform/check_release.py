"""Windows acceptance against a disposable copy. No overrides or test scripts are distributed."""
import base64, json, os, secrets, shutil, subprocess, sys, tempfile, time
from pathlib import Path
import build as b

class Product:
    def __init__(self,folder=None):
        self.case=Path(folder).resolve() if folder else Path(tempfile.mkdtemp(prefix="test-product-",dir=b.STAGE/'tmp'))
        if self.case.parent!=(b.STAGE/'tmp').resolve() or not self.case.name.startswith('test-product-'):raise ValueError('Use disposable product fixture only')
        self.windows=self.case/'Windows'
        self.data=self.case/'Godot/app_userdata/FalconPlatform'
        self.data.mkdir(parents=True,exist_ok=True)
        self.env=dict(b.ENV,APPDATA=str(self.case),LOCALAPPDATA=str(self.case/'Local'),FALCON_SMOKE='isolated')
        Path(self.env['LOCALAPPDATA']).mkdir(exist_ok=True)
        self.exe=self.windows/'Falcon.exe'
        self.core=self.exe.with_suffix('.pck')
        self.patch=self.data/'core.delta'
        self.channel=self.data/'channel.json'
        self.notes=self.data/'update.log'
        self.hook=self.windows/'override.cfg'
        self.signed=(b.DEPOT/'catalog.json').read_bytes()
        self.record=json.loads(base64.b64decode(json.loads(self.signed)['payload']))
        self.update=self.record['core']
        print('QA',self.case,flush=True)
        for filename in ('Falcon.exe','Falcon.pck','FlightService.exe'):
            b.cp(b.OUT/filename,self.windows/filename)
        b.write(self.windows/'platform.qa','isolated')
    def launch(self,cmd,timeout=155):
        return subprocess.run(list(map(str,cmd)),cwd=self.windows,env=self.env,timeout=timeout,creationflags=subprocess.CREATE_NO_WINDOW).returncode
    def game(self,name,script="",args=(),ticks=7200,landmark="LAB RESULT"):
        log=self.case/(name+'.log')
        if script:
            path=(b.HERE/'qa'/script).resolve()
            if not path.is_file():raise ValueError(path)
            b.write(self.hook,'[autoload]\nLabCheck="*'+path.as_posix()+'"\n')
        elif self.hook.exists():self.hook.unlink()
        try:
            code=self.launch([self.exe,'--headless','--audio-driver','Dummy','--log-file',log,'--max-fps','60','--quit-after',str(ticks),'--','--platform-qa',*args])
        finally:
            if self.hook.exists():self.hook.unlink()
        text=log.read_text(encoding='utf8')
        errors=[x for x in text.splitlines() if any(e in x for e in ("ERROR:",'FAIL ','SCRIPT ERROR','ERROR ','Parse Error'))]
        if errors or code or landmark not in text:
            print(text[-1700:])
            raise RuntimeError((name,code,errors[:8]))
        print(name,text.strip().splitlines()[-1],flush=True)
    def depot(self):
        for path in b.DEPOT.iterdir():
            if path.is_file():b.cp(path,self.windows/'Depot'/path.name)
    def resume(self):
        for key in ("catalog.json","deck.pck","core.delta"):
            b.cp(b.DEPOT/key,self.windows/'Depot'/key)
        self.game("partial","resume.gd",["--first"])
        self.game("resume","resume.gd",["--second"])
        b.cp(b.DEPOT/'airspace.pck',self.windows/'Depot/airspace.pck')
        self.game("recover","resume.gd",["--third"])
    def full(self):
        self.depot()
        self.game("journey","flow.gd")
        assert b.sha(self.patch)==self.update["sha"] and self.channel.read_bytes()==self.signed
    def offline(self):
        if (self.windows/'Depot').exists():
            (self.windows/'Depot').rename(self.windows/'held')
        self.game("offline","offline.gd",ticks=1450)
        if (self.windows/'held').exists():(self.windows/'held').rename(self.windows/'Depot')
    def apply(self,mode):
        if self.hook.exists() or not (self.windows/'platform.qa').exists():raise RuntimeError("isolated copy required")
        assert b.sha(self.core)==self.update['source']
        channel=self.signed
        if mode=='bad-signature':
            obj=json.loads(channel)
            obj["signature"]=('A' if obj['signature'][:1]!='A' else 'B')+obj['signature'][1:]
            channel=b.json_bytes(obj)
        elif mode=='no-ack':
            # Sign a lab manifest that deliberately asks for a different boot receipt.
            channel=b.signed(dict(self.record,core=dict(self.update,version='1.0.9')))
        if mode=='accepted' and self.channel.is_file() and self.patch.is_file():
            assert self.channel.read_bytes()==channel and b.sha(self.patch)==self.update["sha"]
        else:
            b.write(self.channel,channel)
            b.cp(b.DEPOT/'core.delta',self.patch)
        if mode=="corrupt":
            with self.patch.open("r+b") as f:f.write(b"X")
        before=self.notes.stat().st_size if self.notes.exists() else 0
        progress={f:b.sha(f) for f in self.data.rglob('*') if f.is_file() and (f.suffix in {'.cfg','.pck'} or f.name in ("receipts.json","progress.json"))}
        # The external test autoload asks the restarted client to leave through the menu.
        b.write(self.hook,'[autoload]\nLabCheck="*'+(b.HERE/'qa/boot.gd').as_posix()+'"\n')
        if mode=='accepted' and progress:
            log=self.case/'apply.log'
            result=self.launch([self.exe,'--headless','--audio-driver','Dummy','--log-file',log,
                          '--max-fps','60','--quit-after','1300','--','--qa-apply'],timeout=55)
            message=log.read_text(encoding='utf8')
            if result or 'FAIL ' in message or 'ERROR:' in message:raise RuntimeError(message[-1400:])
            limit=time.monotonic()+55
            while time.monotonic()<limit:
                text=self.notes.read_bytes()[before:] if self.notes.exists() else b''
                if b'ready 1.0.1' in text or b'rejected:' in text:break
                time.sleep(.15)
        else:
            result=self.launch([self.windows/'FlightService.exe','apply','2147483000',secrets.token_hex(16)])
        events=self.notes.read_bytes()[before:].decode()
        print("UPDATE",mode,result,events.strip().replace('\n',' | '),flush=True)
        if mode=="accepted":
            assert result==0 and "ready 1.0.1" in events
            assert b.sha(self.core)==self.update["target"] and b.sha(self.windows/"Falcon.pck.previous")==self.update["source"]
            assert not self.patch.exists()
        else:
            assert result==2 and b.sha(self.core)==self.update["source"]
            if mode=="no-ack":assert "rolled back" in events
            elif mode=="bad-signature":assert "Bad catalog signature" in events and "candidate" not in events
            elif mode=="corrupt":assert "Wrong input or delta digest" in events and "candidate" not in events
        report=self.data/('test-candidate.json' if mode=='accepted' else 'test-restored.json')
        limit=time.monotonic()+38
        while not report.is_file() and time.monotonic()<limit:time.sleep(.15)
        ready=json.loads(report.read_bytes())
        assert ready['version']==('1.0.1' if mode=='accepted' else '1.0.0') and ready['menu']=='home'
        if mode=='accepted' and ready['proof']>0:assert ready['resume']
        print('Restarted game',ready,flush=True)
        self.hook.unlink()
        assert all(f.is_file() and b.sha(f)==digest for f,digest in progress.items())
        print("Unchanged progress and content files",len(progress),flush=True)
    def patch_test(self,mode):
        # Each independent failure case gets its own path, including its restarted game.
        b.write(self.data/'modules/wing/progress.json','{"schema":2,"flights":4,"completed":true}')
        b.write(self.data/'lab/receipts.json','{"fleetB":{"order":"validation"}}')
        self.apply(mode)

if __name__=="__main__":
    for mode in sys.argv[1:]:
        product=Product()
        if mode=="full":
            product.full()
            product.apply("accepted")
            (product.windows/'Depot').rename(product.windows/'held')
            product.game("continued","continued.gd",ticks=1900)
        elif mode=="offline":product.offline()
        elif mode=="resume":product.resume()
        else:product.patch_test(mode)
