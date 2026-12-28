"""Release a new playable mission twice without rebuilding or closing the Windows client."""
import json, time, concurrent.futures
from check_release import Product,b
import publish_extension as feed

def revision(root,n):
    name="reviewflight"
    prefix='res://packs/'+name+'/r'+str(n)+'/'
    origin=b.HERE/'extensions/crew'
    stub=origin/'module.json' if n==1 else root/name/'module.json'
    item=json.loads(stub.read_bytes())
    if n==1:
        item.update(id=name,title='发布验收',versions=[])
    item['versions'].append(dict(version='1.0.0' if n==1 else '1.1.0',files=[name+('.pck' if n==1 else '_2.pck')],
                                 entry=prefix+'Main.tscn',config=prefix+'brief.json'))
    b.write(root/name/'module.json',b.json_bytes(item))
    for p in (origin/'r1').iterdir():
        text=p.read_text(encoding='utf8').replace('res://packs/crew/r1/',prefix)
        if n==2 and p.name=='brief.json':text=text.replace('双翼归队','新版本验收')
        b.write(root/name/('r'+str(n))/p.name,text)

def run():
    prod=Product()
    prod.depot()
    source=prod.case/'extensions'
    depot=prod.windows/'Depot'
    drops=prod.case/'drops'
    old={f:b.sha(f) for f in [prod.exe,prod.core,prod.windows/'FlightService.exe',*depot.glob('*.pck'),depot/'core.delta']}
    with concurrent.futures.ThreadPoolExecutor(max_workers=1) as workers:
        game=workers.submit(prod.game,'live','live.gd',(),5600)
        for index,tag in enumerate(['one','two'],1):
            start=time.monotonic()
            while not (prod.data/f'await-{tag}.json').exists():
                if game.done():game.result()
                if time.monotonic()-start>55:raise RuntimeError('Did not receive '+tag)
                time.sleep(.08)
            revision(source,index)
            release=feed.make_drop('reviewflight',depot,source,drops)
            feed.publish(release,depot)
            b.write(prod.data/f'sent-{tag}.json','{}')
            try:feed.publish(release,depot)
            except ValueError as exc:
                assert 'Newer release exists' in str(exc)
            else:raise AssertionError('repeated publication not refused')
        game.result()
    assert all(b.sha(p)==h for p,h in old.items())
    print('Same process, two releases, original game and depot payloads unchanged:',len(old))

if __name__=='__main__':run()
