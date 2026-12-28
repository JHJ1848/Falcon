"""Append a mission revision to an existing *local* depot, without re-exporting Falcon.
Build a reviewable drop by default. --publish-local makes it visible after verification.
"""
import argparse, base64, hashlib, json, os, re, tempfile
from pathlib import Path
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding
import build as b

def key():
    path=b.ROOT/'dev-only/publisher.pem'
    if not path.is_file():raise RuntimeError("Local publisher key missing")
    return serialization.load_pem_private_key(path.read_bytes(),None)

def verified(raw):
    env=json.loads(raw)
    data=base64.b64decode(env['payload'],validate=True)
    key().public_key().verify(base64.b64decode(env['signature'],validate=True),data,padding.PKCS1v15(),hashes.SHA256())
    info=json.loads(data)
    if (info['app'],info['schema'])!=('falcon.windows',1):raise ValueError("Unknown channel")
    return info

def semver(value):
    if not re.fullmatch(r'[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}',value):raise ValueError(value)
    return tuple(map(int,value.split('.')))

def check_item(module,catalog):
    name=module['id']
    for f in 'id title tagline cover model summary includes reward icon price'.split():
        if not isinstance(module[f],str):raise ValueError(f)
    if not module['released'] or module['kind']!='mission' or module['group'] not in ('modes','campaigns','fleet','maps'):raise ValueError(name)
    if module['license'] not in ('included','dlc','free') or module['gate'] not in ('open','carrier','combat'):raise ValueError(name)
    if not isinstance(module['save_version'],int) or module['save_version'] not in (1,2):raise ValueError("Unsupported save schema")
    if name in catalog.get('bundles',{}):raise ValueError(name)
    if not all(re.fullmatch('[a-zA-Z][a-zA-Z0-9_-]{0,60}',module[k]) for k in ('cover','icon')):raise ValueError("Invalid asset key")
    if not isinstance(module['depends'],list):raise ValueError('depends')
    semver(module['min_host'])
    by_name={m['id']:m for m in catalog['modules']}
    old=by_name.get(name,{'versions':[]})
    if any(n.lower()==name.lower() and n!=name for n in by_name):raise ValueError("ID collision")
    if len(module['versions'])!=len(old['versions'])+1 or module['versions'][:-1]!=old['versions']:
        raise ValueError("Append exactly one revision. Published revisions are immutable.")
    if old['versions'] and (old['license']!=module['license'] or module['save_version']<old['save_version']):
        raise ValueError("Cannot change the license or downgrade save version")
    rev=module['versions'][-1]
    if not rev['entry'].endswith('.tscn'):raise ValueError(rev['entry'])
    number=semver(rev['version'])
    if old['versions'] and number<=semver(old['versions'][-1]['version']):raise ValueError('Expected newer version')
    by_name[name]=module
    seen=set()
    def walk(k,path):
        if k in path or k not in by_name or not by_name[k]['released']:raise ValueError("Unresolved dependency "+k)
        if k in seen:return
        for d in by_name[k]['depends']:walk(d,path+[k])
        seen.add(k)
    walk(name,[])
    return rev

def make_drop(name,depot=b.DEPOT,root=None,drops=None):
    if not (b.ROOT/'.lab').is_file():raise RuntimeError('Initialize the build workspace first')
    pair=next(((f,m) for f,m in b.extensions(root) if m['id']==name),None)
    if not pair:raise ValueError('Unknown extension '+name)
    folder,item=pair
    basis=(depot/'catalog.json').read_bytes()
    catalog=verified(basis)
    v=check_item(item,catalog)
    leaf=v['files'][0]
    if leaf.lower() in {f.lower() for f in catalog['files']}:raise ValueError('Existing file '+leaf)
    publisher=drops or b.ROOT/'Publisher'
    publisher.mkdir(parents=True,exist_ok=True)
    drop=Path(tempfile.mkdtemp(prefix=name+'-'+v['version']+'-',dir=publisher))
    inputs=list(b.raw_pack(folder,item,len(item['versions'])))
    config=v.get('config')
    if config and not isinstance(json.loads(dict(inputs)[config].read_bytes()),dict):raise ValueError('Config must be an object')
    output=drop/leaf
    plan=drop/'pack-plan.json'
    b.write(plan,b.json_bytes({str(output):[[s,str(f)] for s,f in inputs]}))
    b.cp(b.HERE/'pack.gd',b.GAME/'qa/pack.gd')
    b.godot('publish-'+name,'--script','res://qa/pack.gd','--',plan)
    plan.unlink()
    catalog['files'][leaf]=dict(name=leaf,sha=b.sha(output),size=output.stat().st_size)
    modules=catalog['modules']
    index=next((i for i,m in enumerate(modules) if m['id']==name),len(modules))
    modules[index:index+1]=[item]
    catalog['epoch']+=1
    data=b.json_bytes(catalog)
    sig=key().sign(data,padding.PKCS1v15(),hashes.SHA256())
    raw=b.json_bytes(dict(payload=base64.b64encode(data).decode(),signature=base64.b64encode(sig).decode()))
    if verified(raw)!=catalog:raise ValueError('Verification failed')
    b.write(drop/'catalog.json',raw)
    b.write(drop/'basis.sha256',hashlib.sha256(basis).hexdigest())
    return drop

def publish(drop,depot=b.DEPOT):
    old=depot/'catalog.json'
    if not (b.ROOT/'.lab').is_file() or not depot.resolve().is_relative_to(b.ROOT.resolve()):raise ValueError(depot)
    basis=(drop/'basis.sha256').read_text().strip()
    previous=verified(old.read_bytes())
    body=(drop/'catalog.json').read_bytes()
    catalog=verified(body)
    if b.sha(old)!=basis or catalog['epoch']!=previous['epoch']+1:raise ValueError("Newer release exists. Regenerate the drop.")
    if catalog.get('core')!=previous.get('core'):raise ValueError('Core updates cannot be published here')
    for k,v in previous['files'].items():
        if catalog['files'].get(k)!=v:raise ValueError('Immutable file changed')
    new_files=set(catalog['files']).difference(previous['files'])
    if len(new_files)!=1:raise ValueError('Expected one PCK')
    name=new_files.pop()
    if not re.fullmatch(r'[A-Za-z][a-zA-Z0-9_-]{0,60}\.pck',name):raise ValueError(name)
    meta=catalog['files'][name]
    if b.sha(drop/name)!=meta['sha'] or (drop/name).stat().st_size!=meta['size']:raise ValueError('File mismatch')
    with tempfile.TemporaryDirectory(prefix='publish-',dir=depot) as work:
        copy=Path(work)/name
        b.cp(drop/name,copy)
        if b.sha(copy)!=meta['sha']:raise ValueError('Copy failed')
        dest=depot/name
        if dest.exists():
            if b.sha(dest)!=meta['sha']:raise ValueError('Filename already in use')
        else:copy.rename(dest)
        if b.sha(old)!=basis:raise ValueError('Live manifest changed, rebase first')
        catalog_new=Path(work)/'catalog.json'
        b.write(catalog_new,body)
        os.replace(catalog_new,old)
    print('PUBLISHED',name,'epoch',catalog['epoch'],flush=True)

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('id')
    parser.add_argument('--publish-local',action='store_true')
    opts=parser.parse_args()
    release=make_drop(opts.id)
    print('DROP',release)
    if opts.publish_local:publish(release)
