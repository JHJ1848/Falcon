"""Local Windows edition of the main game, with temporary free access, not a store build."""
import base64, json, os, re, shutil, sys, zipfile
from pathlib import Path
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding
import build as b

dest=b.location("FALCON_OPEN_OUTPUT","Falcon-OpenTest")
if dest==b.ROOT or dest==b.REPO or dest.parent==dest:raise ValueError(dest)
if dest.exists() and not (dest/'.open-test').is_file() and any(dest.iterdir()):raise ValueError('Choose a clean output directory')
b.write(dest/'.open-test','Falcon Windows open test')
b.STAGE=dest/'build'
b.GAME=b.STAGE/'game'
b.OUT=dest/'Windows'
b.DEPOT=b.OUT/'Depot'
for name,key in [('profile','APPDATA'),('local','LOCALAPPDATA'),('tmp','TEMP'),('tmp','TMP')]:
    folder=b.STAGE/name
    folder.mkdir(parents=True,exist_ok=True)
    b.ENV[key]=str(folder)
source=b.REPO/'game'
def prepare():
    # Only the allowlisted content in the signed catalog goes into the preview.
    stock=source/'platform/stock.json'
    outer=json.loads(stock.read_bytes())
    raw=base64.b64decode(outer['payload'])
    key=(source/'platform/public.gd').read_text().split('"""')[1]
    serialization.load_pem_public_key(key.encode()).verify(base64.b64decode(outer['signature']),raw,padding.PKCS1v15(),hashes.SHA256())
    catalog=json.loads(raw)
    assert 'core' not in catalog and catalog['app']=='falcon.windows'
    for name,obj in catalog['files'].items():
        if not re.fullmatch(r'[a-zA-Z0-9_-]+\.pck',name):raise ValueError(name)
        target=b.DEPOT/name
        b.cp(b.ROOT/'Windows/Depot'/name,target)
        if target.stat().st_size!=obj['size'] or b.sha(target)!=obj['sha']:raise ValueError(name)
    b.cp(stock,b.DEPOT/'catalog.json')
    for f in ['GODOT_LICENSES.txt','OFL-NotoSansSC.txt']:
        b.cp(b.REPO/'reference'/('career' if f.startswith('GODOT') else 'release')/f,b.OUT/f)
    for f in ['试玩说明.txt','夜隼素材来源.md','audio.json']:
        b.cp(b.REPO/'reference/career'/f,b.OUT/f)
    # Build the helper from local source with only the public key.
    nums=serialization.load_pem_public_key(key.encode()).public_numbers()
    def field(n):return base64.b64encode(n.to_bytes((n.bit_length()+7)//8,'big')).decode()
    xml=f'<RSAKeyValue><Modulus>{field(nums.n)}</Modulus><Exponent>{field(nums.e)}</Exponent></RSAKeyValue>'
    b.write(b.STAGE/'Pin.cs','static class Pin { public const string PublicKey = "'+xml+'"; }\n')
    b.helper()
    for f in ['windows_release_x86_64.exe','windows_debug_x86_64.exe']:
        template=Path('profile/Godot/export_templates/4.7.2.stable')/f
        b.cp(b.KIT/template,b.STAGE/template)
def sync():
    # No script overlays. The host, menu, catalog and preview media live in game/.
    for f in source.rglob('*'):
        rel=f.relative_to(source)
        if '.godot' in rel.parts or f.name in ('project.godot','export_presets.cfg','export_credentials.cfg') or not f.is_file():continue
        b.cp(f,b.GAME/rel)
    cfg=(source/'project.godot').read_text(encoding='utf-8-sig')
    assert cfg.count('Wings="*res://platform/service.gd"')==1
    cfg=re.sub(r'^config/custom_user_dir_name=.*$', 'config/custom_user_dir_name="Godot/app_userdata/FalconOpenTest"',cfg,flags=re.M)
    assert 'FalconOpenTest' in cfg
    b.write(b.GAME/'project.godot',cfg)
    preset=(source/'export_presets.cfg').read_text(encoding='utf-8-sig')
    preset=preset.replace('custom_features=""','custom_features="falcon_open_test"',1).replace('exclude_filter="platform/media/*,','exclude_filter="',1)
    assert 'falcon_open_test' in preset.split('[preset.0.options]')[0]
    b.write(b.GAME/'export_presets.cfg',preset)
def deliver():
    b.cp(b.HERE/'开放测试.txt',b.OUT/'开放测试.txt')
    files={'Nightfalcon.exe','Nightfalcon.pck','FlightService.exe','开放测试.txt','GODOT_LICENSES.txt','OFL-NotoSansSC.txt','试玩说明.txt','夜隼素材来源.md','audio.json','Depot/catalog.json'}
    files.update('Depot/'+n for n in json.loads(base64.b64decode(json.loads((b.DEPOT/'catalog.json').read_bytes())['payload']))['files'])
    if {f.relative_to(b.OUT).as_posix() for f in b.OUT.rglob('*') if f.is_file()}!=files:raise ValueError("Unexpected output file")
    z=dest/'Nightfalcon-OpenTest-Win64.zip'
    with zipfile.ZipFile(z,'w',zipfile.ZIP_DEFLATED,compresslevel=3) as out:
        for f in sorted(files):out.write(b.OUT/f,'Nightfalcon/'+f)
    with zipfile.ZipFile(z) as out:assert out.testzip() is None
    b.write(dest/(z.name+'.sha256'),b.sha(z)+'  '+z.name+'\n')
    print(z,z.stat().st_size)
if __name__=='__main__':
    for stage in sys.argv[1:] or ['prepare','sync','import','export','deliver']:
        if stage=='prepare':prepare()
        elif stage=='sync':sync()
        elif stage=='import':
            if not (b.GAME/'.godot/imported').exists():b.godot('first-import','--import',allow=True)
            b.godot('import','--import')
        elif stage=='export':b.godot('export','--export-release','Windows Desktop',b.OUT/'Nightfalcon.exe')
        elif stage=='deliver':deliver()
        else:raise ValueError(stage)
