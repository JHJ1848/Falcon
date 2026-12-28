"""Publisher-side content definitions. Changes to DLC metadata do not require editing game code."""
import hashlib, os, subprocess, struct, shutil, zipfile
from pathlib import Path

def catalog(b, core=None):
    records=[]
    def version(number,files,entry='',config=''):
        return dict(version=number,files=files,entry=entry,config=config)
    def item(key,name,section,cover,short,story,features,**opts):
        d=dict(id=key,title=name,group=section,cover=cover,tagline=short,summary=story,includes=features,
               model="xf42",license="included",kind="mission",depends=[],gate="open",price="基础游戏",min_host="1.0.0",
               versions=[],save_version=1,reward="",icon="launch",released=True)
        d.update(opts)
        records.append(d)
    item("academy","离舰考核","modes","ocean","飞行学院  /  01",
         "从潮汐海岸起飞，进入航线后稳定飞行 5 秒。完成考核后即可驾驶凌鸢登舰。也可以完成任一竞速航线，或将飞行员升到 2 级。",
         "基础机型   ·   起飞与爬升   ·   开放空域",kind="base",model="base",icon="medal",reward="首次完成获得舰载资格")
    item("race","航线竞速","modes","ridge","破晓航线  /  01",
         "沿潮汐海岸飞抵终点。航门和信标都是可选挑战，完成任意一条航线即可取得舰载资格。",
         "九条航线   ·   飞行记录   ·   接力挑战",kind="base",model="base",icon="route",reward="按主游戏航线结算")
    item("free","自由飞行","modes","ocean","探索已有空域",
         "前往潮汐海岸、赤岩盆地或白夜雪岭，探索地标，练习进近和着陆。可以随时回到机库。",
         "地标发现   ·   机场起降   ·   临时委托",kind="base",model="base",icon="jet",reward="沿用飞行档案")
    item("wing","第二个回波","campaigns","deck","联队出航   /   第一章",
         "夜隼 07 号独自返舰，座舱里空无一人。驾驶 XF-42 前往海燕平台，带回照片。要继续追查第二个信号，还是立刻返航？",
         "海隼号   ·   XF-42 凌鸢   ·   双座协同   ·   侦察与搜救",
         icon="wings",gate="carrier",license="free",price="免费扩展",rollout="after_first_sortie",reward="照片返舰 650 CR   /   双证据 1,850 CR",versions=[
             version("1.0.0",["deck.pck","wing1.pck"],"res://packs/wing/r1/Main.tscn","res://packs/wing/r1/contract.json"),
             version("1.1.0",["deck.pck","wing2.pck"],"res://packs/wing/r2/Main.tscn","res://packs/wing/r2/contract.json")],
         changes="1.1 新增「双证据」纪念章，首次交付两份证据奖励 80 飞行经验。",save_version=2)
    item("airspace","空域回波","modes","threat","高风险空域   /   战斗资格",
         "重返海燕，选择追查第二个信号。留意侧后方的伴飞者。可以回应询问、主动脱离，也可以在收到邀请时接受挑战。",
         "动态接触   ·   机组指令   ·   伴飞警告   ·   限量反制",
         icon="target",license="free",price="免费扩展",gate="combat",depends=["wing"],
         versions=[version("1.0.0",["airspace.pck"],"res://packs/airspace/r1/refit/P2.tscn")],
         reward="完成挑战并带回双证据，最高 2,200 CR")
    for v,title,tag,body in [
        ('B','试验中队','B 型   /   折翼验证机','两种以折线翼面为特征的试验机。装备后将同时替换侦察机与护航机外观，能力和奖励保持不变。'),
        ('C','重装中队','C 型   /   重型机体','厚重的机身、紧凑的翼面。两架僚机沿用原有的编队姿态和任务能力。')]:
        item('fleet'+v,title,"fleet","canopy" if v=="B" else "hangar",tag,body,"青梭与赤翼外观   ·   随时切回 A 型",
             kind="model",model=v,icon="jet",gate="carrier",depends=["wing"],license="dlc",price="模拟授权 · 不扣费",
             versions=[version("1.0.0",["fleet"+v+".pck"])],reward="外观扩展，不改变飞行性能")
    item("polar","极地行动","maps","ridge","规划中   /   地图与战役",
         "在高纬度雪山寻找失联的观测站。天气系统与新地图仍在规划中，当前仅展示已有山地环境和机型。",
         "拟加入雪山航线、极端天气与独立任务",released=False,license="dlc",price="未定价",icon="route")
    item("deep","深海远征","campaigns","ocean","规划中   /   远征篇",
         "跟随远洋联队调查来自深海的回波。新航母、新战机与独立剧情仍在规划中，当前为联队预览。",
         "拟加入远洋基地与新型舰载机",released=False,license="dlc",price="未定价",icon="wings")
    records.extend(desc for _,desc in b.extensions())
    files={n for d in records for v in d['versions'] for n in v['files']}
    body={"app":"falcon.windows","schema":1,"epoch":1,"modules":records,
          "files":{n:dict(name=n,sha=b.sha(b.DEPOT/n),size=(b.DEPOT/n).stat().st_size) for n in sorted(files)},
          "bundles":{"squadron":["fleetB","fleetC"]}}
    if core:
        body.update(core=core,epoch=2)
        b.write(b.DEPOT/'catalog.json',b.signed(body))
    else:
        b.write(b.GAME/'platform/stock.json',b.signed(body))
        b.write(b.DEPOT/'catalog.json',b.signed(body))
    return body

def preview(b):
    # The Godot build uses the native Theora decoder. These cuts are from project-owned stills.
    clips=[
        ("sortie",["deck","canopy","crew","ocean","intel","flight"]),
        ("contact",["flight","threat","intel","deck"]),
        ("wings",["deck","hangar","flight","canopy"])]
    for name,keys in clips:
        folder=b.STAGE/'edit'/name
        for i,key in enumerate(keys):b.cp(b.SNAP/'media'/(key+'.png'),folder/('%d.png'%i))
        output=folder/'reel.ogv'
        if not output.exists():
            cmd=['ffmpeg','-hide_banner','-loglevel','error','-framerate','1/2','-i',folder/'%d.png',
               '-vf',"scale=960:540:force_original_aspect_ratio=decrease,pad=960:540:(ow-iw)/2:(oh-ih)/2,fps=24,fade=in:0:6,fade=out:%d:8"%(len(keys)*48-8),
               '-an','-threads','4','-c:v','libtheora','-pix_fmt','yuv420p','-q:v','7',output]
            b.logrun(cmd,'edit-'+name)
        b.logrun(['ffprobe','-v','error','-show_entries','stream=codec_name,width,height,duration',output],'probe-'+name)
        b.cp(output,b.GAME/'platform/media'/(name+'.ogv'))

def delta(src,dst,file):
    # Each 64 KiB block is either copied from a known input offset or shipped literally.
    block=65536
    with src.open('rb') as old,dst.open('rb') as new,file.open('wb') as patch:
        index={}
        for idx,data in enumerate(iter(lambda:old.read(block),b'')):
            index[hashlib.sha256(data).digest()]=idx*block
        patch.write(struct.pack('<4sq',b'FDP1',dst.stat().st_size))
        for data in iter(lambda:new.read(block),b''):
            offset=index.get(hashlib.sha256(data).digest(),-1)
            patch.write(struct.pack('<q',offset))
            if offset==-1:patch.write(data)
    print('Delta %d / %d bytes'%(file.stat().st_size,dst.stat().st_size))
def export(b):
    b.sync()
    catalog(b)
    b.helper()
    target=b.OUT/'Falcon.exe'
    old=target.with_suffix('.pck')
    new=b.STAGE/'Falcon-1.0.1.pck'
    b.godot('export-windows','--export-release','Windows Desktop',target)
    try:
        b.sync('1.0.1')
        b.godot('export-core','--export-pack','Windows Desktop',new)
    finally:b.sync()
    if b.sha(old)==b.sha(new):raise ValueError('Patch did not change the build')
    patch=b.DEPOT/'core.delta'
    delta(old,new,patch)
    catalog(b,dict(version='1.0.1',base='1.0.0',name=patch.name,size=patch.stat().st_size,sha=b.sha(patch),
        source=b.sha(old),target=b.sha(new),installed=new.stat().st_size,
        notes='主菜单新增「继续出航」，一键返回上次的可用任务。兼容本地进度与已安装扩展。'))
def deliver(b):
    b.cp(b.ART/'Credits.txt',b.OUT/'Credits.txt')
    b.write(b.OUT/'开始试玩.txt',(b.HERE/'开始试玩.txt').read_text(encoding='utf-8').replace('\n','\r\n').encode('utf-8-sig'))
    for doc in ['架构与交付.md','模块开发规范.md']:b.cp(b.HERE/doc,b.ROOT/doc)
    files=[p for p in sorted(b.OUT.rglob('*')) if p.is_file() and (p.name in
          ('Falcon.exe','Falcon.pck','FlightService.exe','Credits.txt','GODOT_LICENSES.txt','OFL-NotoSansSC.txt','开始试玩.txt') or (
           p.parent==b.DEPOT and p.suffix in ('.pck','.json','.delta')))]
    expected={'Falcon.exe','Falcon.pck','FlightService.exe','GODOT_LICENSES.txt','OFL-NotoSansSC.txt','开始试玩.txt','Depot/catalog.json','Depot/core.delta'}
    import json,base64
    catalog_data=json.loads(base64.b64decode(json.loads((b.DEPOT/'catalog.json').read_bytes())['payload']))
    expected.add('Credits.txt')
    expected.update('Depot/'+name for name in catalog_data['files'])
    for obj in [*catalog_data['files'].values(),catalog_data['core']]:
        path=b.DEPOT/obj['name']
        if path.stat().st_size!=obj['size'] or b.sha(path)!=obj['sha']:raise ValueError('Not ready: '+str(path))
    if {p.relative_to(b.OUT).as_posix() for p in files}!=expected:raise ValueError(files)
    if b.sha(b.OUT/'Falcon.pck')!=catalog_data['core']['source']:raise ValueError('Depot is for a different version')
    b.write(b.ROOT/'SHA256.txt',''.join(b.sha(p)+'  '+p.relative_to(b.OUT).as_posix()+'\n' for p in files))
    with zipfile.ZipFile(b.ROOT/'Falcon-Platform-Win64.zip','w',zipfile.ZIP_DEFLATED,compresslevel=2) as z:
        for p in files:z.write(p,'Falcon/'+p.relative_to(b.OUT).as_posix())
    with zipfile.ZipFile(b.ROOT/'Falcon-Platform-Win64.zip') as z:
        if z.testzip():raise ValueError('archive failed')
    archive=b.ROOT/'Falcon-Platform-Win64.zip'
    b.write(b.ROOT/'Falcon-Platform-Win64.zip.sha256',b.sha(archive)+'  '+archive.name+'\n')
    print('Delivered',archive,archive.stat().st_size,'bytes',len(files),'files')

def source_archive(b):
    # Include the runtime, never the local signing key.
    out=b.ROOT/'Falcon-Platform-Source.zip'
    files=[]
    for path in sorted(b.HERE.rglob('*')):
        if not path.is_file() or path.suffix not in {'.py','.cs','.gd','.gdpart','.tscn','.json','.md','.txt'}:continue
        if path.resolve()!=path or '.godot' in path.parts:raise ValueError(path)
        files.append(path)
    files.extend(p for p in (b.REPO/'game/platform').iterdir() if p.is_file() and p.suffix in {'.gd','.tscn','.json'})
    with zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
        for path in files:z.write(path,path.relative_to(b.REPO).as_posix())
    with zipfile.ZipFile(out) as z:
        for path in files:
            if z.read(path.relative_to(b.REPO).as_posix())!=path.read_bytes():raise ValueError(path)
    print('Source overlay',out,len(files),'files')
