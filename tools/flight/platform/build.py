"""Local, reproducible Windows lab. Never build inside the player's project or profile."""
from pathlib import Path
import argparse, base64, hashlib, json, os, re, shutil, struct, subprocess, sys, zipfile
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa, padding

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
# This offline prototype has its own source snapshots and test credentials.
# Keep machine-specific paths out of published source and release builds.
_local=HERE/"local.json"
_defaults=json.loads(_local.read_text("utf-8-sig")) if _local.is_file() else {}
def location(name, fallback):
    return Path(os.environ.get(name) or _defaults.get(name) or REPO.parent/fallback).resolve()
ROOT = location("FALCON_LAB","Falcon-Platform")
ART = location("FALCON_REFIT","Falcon-Refit")
PREV = location("FALCON_P2","Falcon-Refit-P2/game")
KIT = location("FALCON_KIT","Falcon-release-kit")
GODOT = KIT/"engine/Godot_v4.7.2-stable_win64_console.exe"
STAGE = ROOT/"build"
GAME = STAGE/"game"
SNAP = ROOT/"SourceInputs"
OUT = ROOT/"Windows"
DEPOT = OUT/"Depot"
PARTS = ("echo","refit","relay","tandem","homecoming")
COMMON = "res://packs/wing/common/"
SKY = "res://packs/airspace/r1/"
ENV = dict(os.environ, APPDATA=str(STAGE/"profile"),LOCALAPPDATA=str(STAGE/"local"),
           TEMP=str(STAGE/"tmp"),TMP=str(STAGE/"tmp"),PYTHONIOENCODING="utf-8",PYTHONDONTWRITEBYTECODE="1")
def write(p, data):
    p.parent.mkdir(parents=True,exist_ok=True)
    if isinstance(data,str):data=data.encode()
    if not p.is_file() or p.read_bytes()!=data:p.write_bytes(data)
def cp(a,b):
    b.parent.mkdir(parents=True,exist_ok=True)
    if b.is_file() and (a.stat().st_mtime_ns,a.stat().st_size)==(b.stat().st_mtime_ns,b.stat().st_size):return
    shutil.copy2(a,b)
def json_bytes(o):return json.dumps(o,ensure_ascii=False,sort_keys=True,separators=(",",":")).encode()
def sha(p):
    with p.open('rb') as fp:return hashlib.file_digest(fp,'sha256').hexdigest()
def logrun(cmd,log,timeout=480,allow=False,env=None):
    print('>',log,flush=True)
    res=subprocess.run(list(map(str,cmd)),stdout=subprocess.PIPE,stderr=subprocess.STDOUT,env=env or ENV,timeout=timeout)
    data=res.stdout.decode("utf-8",errors="replace")
    write(STAGE/(log+'.log'),res.stdout)
    errors=[l for l in data.splitlines() if any(e in l for e in ('ERROR:', 'FAIL ', 'SCRIPT ERROR', 'Parse Error', 'Compile Error'))]
    if (res.returncode or errors) and not allow:
        print('\n'.join(errors[:24]) or data[-1800:])
        raise RuntimeError((log,res.returncode))
    print(data[-340:] if len(data)>900 else data,flush=True)
    return data
def godot(log,*args,**kw):
    return logrun([GODOT,'--headless','--audio-driver','Dummy','--path',GAME,'--max-fps','60','--single-threaded-scene',*args],log,**kw)
def credentials():
    keyfile=ROOT/'dev-only'/'publisher.pem'
    if not keyfile.exists():
        if (OUT/'Falcon.pck').exists():raise RuntimeError("Missing local publisher key, use a new FALCON_LAB")
        k=rsa.generate_private_key(65537,3072)
        write(keyfile,k.private_bytes(serialization.Encoding.PEM,serialization.PrivateFormat.PKCS8,serialization.NoEncryption()))
    k=serialization.load_pem_private_key(keyfile.read_bytes(),None)
    pub=k.public_key()
    write(GAME/'platform/public.gd', 'extends RefCounted\nconst PEM = """'+pub.public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo).decode()+'"""\n')
    n=pub.public_numbers()
    def b64(i):return base64.b64encode(i.to_bytes((i.bit_length()+7)//8,'big')).decode()
    xml='<RSAKeyValue><Modulus>'+b64(n.n)+'</Modulus><Exponent>'+b64(n.e)+'</Exponent></RSAKeyValue>'
    write(STAGE/'Pin.cs','static class Pin { public const string PublicKey = "' + xml + '"; }\n')
    return k
def signed(body):
    raw=json_bytes(body)
    sig=credentials().sign(raw,padding.PKCS1v15(),hashes.SHA256())
    return json_bytes({'payload':base64.b64encode(raw).decode(),'signature':base64.b64encode(sig).decode()})
def prepare():
    if ROOT==ART.resolve() or ROOT==REPO.resolve() or ROOT==PREV.resolve() or ROOT.parent==ROOT:raise ValueError(ROOT)
    if ROOT.exists() and not (ROOT/'.lab').exists() and any(ROOT.iterdir()):raise ValueError('Choose an empty staging folder')
    write(ROOT/'.lab','falcon-platform-01')
    for f in [STAGE/'profile',STAGE/'tmp',STAGE/'local',DEPOT, GAME/'platform']:f.mkdir(parents=True,exist_ok=True)
    if not (SNAP/'snapshot.json').exists():
        if 'FalconRefitP2' not in (PREV/'project.godot').read_text(encoding='utf8'):raise ValueError(PREV)
        mapping={}
        for folder in PARTS:
            for f in (PREV/folder).rglob('*'):
                if not f.is_file():continue
                rel=f.relative_to(PREV)
                cp(f,SNAP/rel)
                if f.suffix=='.import':
                    path=re.search(r'^path(?:\.bptc|\.s3tc)?="res://([^"]+)"',f.read_text(encoding='utf8'),re.M)[1]
                    if not path.startswith('.godot/imported/'):raise ValueError(path)
                    cp(PREV/path,SNAP/path)
                    mapping[rel.with_suffix('').as_posix()]=path
        for v in 'ABC':
            src=ART/('P2' if v=='A' else 'Wingmen/'+v)/'Models'
            for name in ('Qingsuo.glb','Chiyi.glb'):cp(src/name,SNAP/v/name)
        for key,rel in {'deck':'After/01-deck','canopy':'After/03-glass','ocean':'After/10-water',
                         'ridge':'After/09-lands','flight':'Interface/lead','threat':'Interface/chase',
                         'hangar':'After/04-engine','crew':'After/05-crew','intel':'Interface/focus'}.items():
            cp(ART/'Review'/(rel+'.png'),SNAP/'media'/(key+'.png'))
        write(SNAP/'snapshot.json',json_bytes(mapping))
    for file in ['GODOT_LICENSES.txt','OFL-NotoSansSC.txt']:cp(ART/'P2'/file,OUT/file)
    for file in ['windows_debug_x86_64.exe','windows_release_x86_64.exe']:
        path=Path('profile/Godot/export_templates/4.7.2.stable')/file
        cp(KIT/path,STAGE/path)
    credentials()
def base():
    # Freeze the host pair with its source tree. A live editor may add a new
    # autoload midway through a build; sync must not import only half that edit.
    cp(REPO/'game/project.godot',SNAP/'host/project.godot')
    cp(REPO/'game/menu/Menu.tscn',SNAP/'host/Menu.tscn')
    for f in (REPO/'game').rglob('*'):
        rel=f.relative_to(REPO/'game')
        if f.is_dir() or '.godot' in rel.parts or f.name in ('project.godot','export_presets.cfg','export_credentials.cfg'):continue
        if rel.as_posix() in ('platform/public.gd','platform/stock.json','platform/.gdignore'):continue
        cp(f,GAME/rel)
    for name in ('deck','canopy','ocean','ridge','flight','threat','hangar','crew','intel'):
        cp(SNAP/'media'/(name+'.png'),GAME/'platform/media'/(name+'.png'))
    cp(SNAP/'tandem/xf42.glb',GAME/'platform/media/xf42.glb')
    for v in 'BC':
        for name in ('Qingsuo.glb','Chiyi.glb'):cp(SNAP/v/name,GAME/'platform/media'/(v+name))
    cfg=(REPO/'game/export_presets.cfg').read_text(encoding='utf-8-sig')
    cfg=cfg.replace('include_filter="*.bin,*.json"','include_filter="*.bin,*.json,*.gdshaderinc"')
    cfg=cfg.replace('exclude_filter="platform/*,','exclude_filter="qa/*,').replace("binary_format/embed_pck=true","binary_format/embed_pck=false")
    write(GAME/'export_presets.cfg',cfg)
    sync()
def sync(version='1.0.0'):
    cfg=(SNAP/'host/project.godot').read_text(encoding='utf-8-sig')
    cfg=re.sub(r'^config/version=.*$',f'config/version="{version}"',cfg,flags=re.M)
    cfg=re.sub(r'^config/custom_user_dir_name(?:\.linux)?=.*$',lambda m:m.group(0).split('=')[0]+'="Godot/app_userdata/FalconPlatform"',cfg,flags=re.M)
    if '[autoload]' not in cfg or 'FalconPlatform' not in cfg:raise ValueError("Unexpected project.godot")
    for f in (HERE/'qa').glob('*.gd'):cp(f,GAME/'qa'/f.name)
    for f in (REPO/'game/platform').glob('*.gd'):
        if f.name!='public.gd':cp(f,GAME/'platform'/f.name)
    menu=(SNAP/'host/Menu.tscn').read_text(encoding='utf-8-sig')
    # A frozen pre-integration lab can still be rebuilt with its own test key.
    if 'Wings=' not in cfg:
        cfg=cfg.replace('ScoreAudio="*res://career/score.gd"','ScoreAudio="*res://career/score.gd"\nWings="*res://platform/service.gd"')
    menu=menu.replace('res://menu/hub.gd','res://platform/hub.gd')
    preset=GAME/'export_presets.cfg'
    if preset.exists():
        options=preset.read_text(encoding='utf-8-sig')
        if 'falcon_lab' not in options:
            write(preset,options.replace('custom_features=""','custom_features="falcon_lab"',1))
    assert cfg.count('Wings="*res://platform/service.gd"')==1 and 'res://platform/hub.gd' in menu
    write(GAME/'menu/Menu.tscn',menu)
    write(GAME/'project.godot',cfg)
def extensions(root=None):
    # Mini-pack convention: one signed version record for each rN subdirectory.
    # Shared media, geometry or engine-imported assets belong in a dependency.
    for path in sorted((root or HERE/'extensions').glob('*/module.json')):
        item=json.loads(path.read_text(encoding='utf-8-sig'))
        name=path.parent.name
        if item['id']!=name or not re.fullmatch('[a-zA-Z][a-zA-Z0-9_-]{0,60}',name):raise ValueError(path)
        if name in {'core','academy','race','free','wing','deck','wing1','wing2','fleetB','fleetC','airspace','polar','deep'}:raise ValueError(name)
        for n,v in enumerate(item['versions'],1):
            suffix='' if n==1 else '_'+str(n)
            namespace='res://packs/'+name+'/r'+str(n)+'/'
            if v['files']!=[name+suffix+'.pck']:raise ValueError(v)
            for key in ('entry','config'):
                value=v.get(key,'')
                if not value and key=='config':continue
                if not value.startswith(namespace) or '..' in value or not (path.parent/('r'+str(n))/value[len(namespace):]).is_file():
                    raise ValueError(value)
        yield path.parent,item
def raw_pack(folder,item,n):
    base=folder/('r'+str(n))
    for f in sorted(base.rglob('*')):
        if not f.is_file() or f.suffix in ('.uid','.import'):continue
        if not f.resolve().is_relative_to(base.resolve()) or f.suffix not in ('.gd','.tscn','.tres','.gdshader','.gdshaderinc','.json'):raise ValueError(f)
        yield 'res://packs/'+item['id']+'/'+f.relative_to(folder).as_posix(),f

def convert_models():
    # Imported .scn files store texture URIs. Reimport GLBs under the final namespace;
    # never alias old res://tandem or res://homecoming paths into the base game.
    asset_root=STAGE/'embedded'
    sub=asset_root/COMMON[6:]
    if not (asset_root/'ready').exists():
        write(asset_root/'project.godot','config_version=5\n[application]\nconfig/name="Falcon Pack Conversion"\n[rendering]\ntextures/vram_compression/import_s3tc_bptc=true\n')
        for name in PARTS:
            for f in (SNAP/name).rglob('*'):
                if f.suffix=='.glb':
                    dest=sub/f.relative_to(SNAP)
                    cp(f,dest)
                    opts=Path(str(f)+'.import').read_text(encoding='utf-8-sig').split('[params]')[-1]
                    opts=opts.replace('gltf/embedded_image_handling=1','gltf/embedded_image_handling=3')
                    write(Path(str(dest)+'.import'),'[remap]\n\nimporter="scene"\n\n[params]'+opts)
        logrun([GODOT,'--headless','--path',asset_root,'--import'],'pack-convert')
        write(asset_root/'ready','4.7.2')
    return asset_root
def packs():
    conversion=convert_models()
    mapping=json.loads((SNAP/'snapshot.json').read_bytes())
    plan={}
    def add(pk,target,file):
        if not target.startswith('res://packs/') or not file.is_file():raise ValueError((pk,target,file))
        plan.setdefault(str(DEPOT/(pk+'.pck')),[]).append([target,str(file)])
    def text(pk,target,data):
        f=STAGE/'packdata'/target[6:]
        write(f,data)
        add(pk,target,f)
    def is_sky(s):return s.startswith(('homecoming/refit/encounter/','homecoming/refit/sortie.gd','homecoming/refit/quick.gd','refit/P2.tscn'))
    def ns(s):return (SKY if is_sky(s) else COMMON)+s
    def rewrite(s):
        return re.sub(r'res://((?:echo|refit|relay|tandem|homecoming)/[^"\'\n ]*)',lambda m:ns(m[1]),s)
    for folder in PARTS:
        for f in sorted((SNAP/folder).rglob('*')):
            if not f.is_file() or f.suffix in ('.uid','.import'):continue
            rel=f.relative_to(SNAP).as_posix()
            pk='airspace' if is_sky(rel) else 'deck'
            if rel in mapping:
                asset=SNAP/mapping[rel]
                if f.suffix=='.glb':
                    meta=conversion/(ns(rel)[6:]+'.import')
                    asset=conversion/re.search(r'^path="res://([^"]+)"',meta.read_text(encoding='utf8'),re.M)[1]
                # Runtime remaps keep all converted GLBs, textures and audio private to this package.
                remap=ns(rel)+asset.suffix
                add(pk,remap,asset)
                text(pk,ns(rel)+'.remap','[remap]\n\npath="'+remap+'"\n')
            elif f.suffix in ('.gd','.gdshader','.gdshaderinc','.tscn','.json'):
                s=f.read_text(encoding='utf-8-sig')
                if rel=='tandem/cabin.gd':
                    s=s.replace('clearance: float, ground: bool):','clearance: float, ground: bool, flight_run, body: Basis):')
                    s=s.replace('_display.sample(pilot, clearance)','_display.sample(pilot, clearance, flight_run, body)')
                if rel=='tandem/theatre.gd':
                    s=s.replace('bay.sample(pilot,clear_height,airfield.on_ground())','bay.sample(pilot,clear_height,airfield.on_ground(),run,xf.global_basis.orthonormalized())')
                if rel=='relay/formation.gd':
                    s=s.replace('OS.get_executable_path().get_base_dir().path_join("Models")','Wings.wing_models()')
                if rel=='echo/mission.gd':
                    # Isolate only the flight variant. Never reset a live profile inside a plug-in.
                    a=s.index('\tProfile.isolated = true')
                    b=s.index('\tEngine.max_fps',a)
                    s=s[:a]+'\tWings.enter_session()\n'+s[b:]
                    s=s.replace('if DisplayServer.get_name() == "headless":','if DisplayServer.get_name() == "headless" and not Wings.testing:')
                if rel=='tandem/theatre.gd':
                    s=s.replace('Profile.graphics = 2','Profile.graphics = clampi(Profile.graphics, 0, 2)')
                if rel=='homecoming/log.gd':s=s.replace('user://homecoming_v1.cfg','user://modules/wing/homecoming_v1.cfg')
                if rel=='homecoming/deck/guide.gd':s=s.replace('user://flightdeck_ui_v1.cfg','user://modules/wing/deck_v1.cfg')
                if rel.endswith(('desk.gd','modal.gd')):
                    s=s.replace('退出游戏？','返回扩展中心？').replace('退出游戏','扩展中心').replace('确认退出','确认返回').replace('Q   退出','Q   返回中心').replace('Esc   退出','Esc   返回中心')
                if rel=='refit/flight.gd':
                    # Optional missions may supply a FlightMenu subclass before super._ready().
                    # Delay the default node until its ownership is known.
                    s=s.replace('var panel := FlightMenu.new()','var panel:FlightMenu')
                    s=s.replace('func _ready():','func _ready():\n\tif not panel:panel=FlightMenu.new()',1)
                    s=s.replace('滚轮打开机组指令    ·    也可 Tab 切后席，按 2 派青梭。','Tab 切后席，按 2 派青梭。'+'" if not Wings.in_airspace() else "'+'滚轮打开机组指令    ·    也可 Tab 切后席，按 2 派青梭。')
                if rel=='homecoming/refit/presentation.gd':
                    s+='\n'+(HERE/'module/bridge.gdpart').read_text(encoding='utf8')
                if rel=='homecoming/refit/sortie.gd':
                    # A high-risk sortie has its own deck briefing. Use the existing
                    # neutral ground-crew call, not the chapter's next SAR instruction.
                    s+='\nfunc dispatch() -> String:\n\treturn "crew"\n'
                if rel=='homecoming/flight.gd':
                    s=s.replace('else: _start(book.evidence > 0)','else: _start(book.evidence > 0 and not (hangar and Wings.in_airspace()))')
                if rel=='homecoming/deck/desk.gd':
                    s=s.replace('const OBJECTIVES := {','const OBJECTIVES := {"crew":"空域巡查",')
                    s=s.replace('"第二个回波   /   归队",16,INK','"空域回波   /   巡查" if Wings.in_airspace() else "第二个回波   /   归队",16,INK')
                    s=s.replace('if game.book.evidence>0: rects["again"]','if game.book.evidence>0 and not Wings.in_airspace(): rects["again"]')
                    s=s.replace('match stage:\n\t\t"search":','match stage:\n\t\t"crew":\n'
                        '\t\t\ttitle = "空域回波    /    海燕巡查"\n'
                        '\t\t\trows = ["平台附近有陌生的航迹。先去浮标上空识别目标，带回一张清晰的照片。",'
                        '"照片到手后，按 I 返航，或按 J 前往断潮。注意侧后方的伴飞机。",'
                        '"收到邀请时可以按 Q 接受挑战。放弃挑战也能带回照片。"]\n'
                        '\t\t\ttip = "滚轮或 Alt 打开机组指令。安全着舰后，才会结算挑战奖励。"\n\t\t"search":')
                if rel=='refit/modal.gd':
                    s=s.replace('["编队","滚轮或 Alt 打开机组指令。Tab 切席，2 青梭，3 赤翼。"]',
                        '["编队","滚轮或 Alt 打开机组指令。Tab 切席，2 青梭，3 赤翼。" if Wings.in_airspace() else "Tab 切换前后席。后席按 2 派出青梭，按 3 请求赤翼掩护。"]')
                text(pk,ns(rel),rewrite(s))
            else:add(pk,ns(rel),f)
    for v in 'ABC':
        for name in ('Qingsuo.glb','Chiyi.glb'):
            add('deck' if v=='A' else 'fleet'+v,'res://packs/models/'+v+'/'+name,SNAP/v/name)
    for rev in (1,2):
        target='res://packs/wing/r'+str(rev)+'/'
        module='wing'+str(rev)
        text(module,target+'Main.tscn',rewrite((SNAP/'refit/P1.tscn').read_text(encoding='utf8')))
        text(module,target+'contract.json',json_bytes({'version':rev,'badge':'归队' if rev==1 else '归队 · 双证据','bonus':0 if rev==1 else 80}))
    for folder,item in extensions():
        for n,v in enumerate(item['versions'],1):
            for target,f in raw_pack(folder,item,n):add(v['files'][0][:-4],target,f)
    cp(HERE/'pack.gd',GAME/'qa/pack.gd')
    write(STAGE/'pcks.json',json_bytes(plan))
    godot('pcks','--script','res://qa/pack.gd','--',STAGE/'pcks.json')
def helper():
    logrun([Path(os.environ['WINDIR'])/'Microsoft.NET/Framework64/v4.0.30319/csc.exe','/nologo','/optimize+','/target:winexe',
            '/reference:System.Web.Extensions.dll','/out:'+str(OUT/'FlightService.exe'),STAGE/'Pin.cs',HERE/'FlightService.cs'],'helper')
def run(jobs):
    import publication as pub
    b=sys.modules[__name__]
    prepare()
    for op in jobs:
        if op=='base':base()
        elif op=='sync':sync()
        elif op=='import':
            if not list((GAME/'.godot/imported').glob('NotoSansSC-Falcon.ttf-*.fontdata')):
                godot('first-import','--import',allow=True)
            godot('import','--import')
        elif op=='packs':packs()
        elif op=='helper':helper()
        elif op in ('fast','qa','drill','run'):
            args=['--','--platform-qa']
            if op=='fast':args.append('--fast-mount')
            if op=='drill':args.append('--drill')
            import tempfile
            case=Path(tempfile.mkdtemp(prefix='test-',dir=STAGE/'tmp'))
            data=godot(op,'--quit-after','6500',*args,timeout=150,env=dict(ENV,APPDATA=str(case)))
            if 'LAB RESULT' not in data:raise RuntimeError("Test never finished")
            print('Test user data:',case)
        elif op=='catalog':pub.catalog(b)
        elif op=='export':pub.export(b)
        elif op=='deliver':pub.deliver(b)
        elif op=='source':pub.source_archive(b)
        elif op=='preview':pub.preview(b)
        else:raise ValueError(op)
if __name__=='__main__':run(sys.argv[1:])
