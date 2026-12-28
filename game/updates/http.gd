extends RefCounted
## One transfer per worker. No credentials, no cookies, no HTTP fallback.
const HOSTS = ["github.com","api.github.com","release-assets.githubusercontent.com",
	"objects.githubusercontent.com","github-releases.githubusercontent.com"]
const REPO = "JHJ1848/Falcon"
const API = "https://api.github.com/repos/"+REPO+"/releases/latest"
const ROOT = "https://github.com/"+REPO+"/releases/"
const FEED = "nightfalcon-stable.json"
const Store = preload("res://updates/store.gd")
var mutex:=Mutex.new()
var _stop:=false
var progress:Callable
var proxy:=""

func detect_proxy(helper:String):
	var source:=""
	if OS.get_name()=="Windows" and FileAccess.file_exists(helper):
		var out:=[]
		if OS.execute(helper,["--system-proxy"],out,false,false)==0 and not out.is_empty():
			source=str(out[0]).strip_edges()
	elif OS.get_name() in ["Linux","macOS"]:
		source=OS.get_environment("HTTPS_PROXY")
		if source.is_empty():source=OS.get_environment("https_proxy")
	source=source.trim_prefix("http://").trim_suffix("/")
	if source.count(":")!=1 or "@" in source or "/" in source:return
	var port:=int(source.get_slice(":",1))
	if port>0 and port<=65535:proxy=source

func cancel():
	mutex.lock()
	_stop=true
	mutex.unlock()

func cancelled()->bool:
	mutex.lock()
	var stop:=_stop
	mutex.unlock()
	return stop

static func allowed(url:String)->bool:
	if not url.begins_with("https://") or "\n" in url or "\r" in url or "\\" in url:return false
	var host:=url.get_slice("/",2)
	return host in HOSTS and url.length()>host.length()+8

static func range_ok(header:String,offset:int,total:int)->bool:
	return header=="bytes %d-%d/%d"%[offset,total-1,total]

# After a hard power cut, the last persisted page of an unfinished file
# can end in zero padding. Fetch that tail again without truncating the
# original before a valid response. Legitimate zeros are safe to replay.
static func resume_offset(path:String,saved:int)->int:
	if saved<=0:return saved
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file:return -1
	var length:=mini(saved,65536)
	file.seek(saved-length)
	var tail:=file.get_buffer(length)
	file.close()
	if tail.size()!=length:return -1
	var used:=length
	while used>0 and tail[used-1]==0:used-=1
	return saved-length+used

static func _header(headers:PackedStringArray,key:String)->String:
	for s in headers:
		if s.get_slice(":",0).to_lower()==key:
			return s.substr(s.find(":")+1).strip_edges()
	return ""

func _poll(c:HTTPClient,states:Array,timeout:int)->bool:
	var limit:=Time.get_ticks_msec()+timeout
	while c.get_status() in states:
		if cancelled() or Time.get_ticks_msec()>limit or c.poll()!=OK:return false
		if c.get_status() in states:OS.delay_msec(8)
	return true

func get_url(url:String,path:="",total:=0,limit:=524288)->Dictionary:
	var binary:=not path.is_empty()
	var offset:=Store.length(path) if binary else 0
	if binary and (offset<0 or offset>total):return {"error":"range"}
	if binary and offset==total:return {"error":""}
	if offset>0:
		offset=resume_offset(path,offset)
		if offset<0:return {"error":"write"}
	for hop in 6:
		if cancelled():return {"error":"paused"}
		if not allowed(url):return {"error":"redirect"}
		var c:=HTTPClient.new()
		c.read_chunk_size=262144
		if not proxy.is_empty():c.set_https_proxy(proxy.get_slice(":",0),int(proxy.get_slice(":",1)))
		var host:=url.get_slice("/",2)
		if c.connect_to_host(host,443,TLSOptions.client())!=OK:return {"error":"network"}
		if not _poll(c,[HTTPClient.STATUS_RESOLVING,HTTPClient.STATUS_CONNECTING],11500) or c.get_status()!=HTTPClient.STATUS_CONNECTED:
			return {"error":"tls" if c.get_status()==HTTPClient.STATUS_TLS_HANDSHAKE_ERROR else "network"}
		var accept:="application/vnd.github+json" if url==API else "application/octet-stream"
		var headers:=PackedStringArray(["User-Agent: Nightfalcon-Release/1","Accept: "+accept,"Accept-Encoding: identity","Cache-Control: no-cache"])
		if offset>0:headers.append("Range: bytes=%d-"%offset)
		if c.request(HTTPClient.METHOD_GET,url.substr(8+host.length()),headers)!=OK:return {"error":"network"}
		if not _poll(c,[HTTPClient.STATUS_REQUESTING],16000) or not c.has_response():return {"error":"network"}
		var status:=c.get_response_code()
		var reply:=c.get_response_headers()
		if status in [301,302,303,307,308]:
			url=_header(reply,"location")
			c.close()
			continue
		if status not in [200,206]:
			return {"error":"unpublished" if status==404 else ("rate" if status in [403,429] else "network"),"http":status}
		if status==206:
			if not binary or not range_ok(_header(reply,"content-range"),offset,total):return {"error":"range"}
		else:offset=0
		var length:=c.get_response_body_length()
		if length>=0 and ((binary and length!=total-offset) or (not binary and length>limit)):
			return {"error":"size"}
		var f:FileAccess
		if binary:
			f=FileAccess.open(path,FileAccess.READ_WRITE if offset>0 else FileAccess.WRITE)
			if not f:return {"error":"write"}
			f.seek(offset)
		var now:=Time.get_ticks_msec()
		var last:=now
		var start:=offset
		var idle:=now
		var count:=offset
		var rate:=0.
		var body:=PackedByteArray()
		while c.get_status()==HTTPClient.STATUS_BODY:
			if cancelled():return {"error":"paused"}
			if c.poll()!=OK:return {"error":"network"}
			var block:=c.read_response_body_chunk()
			now=Time.get_ticks_msec()
			if block.is_empty():
				if now-idle>18000:return {"error":"network"}
				OS.delay_msec(3)
				continue
			idle=now
			count+=block.size()
			if count>(total if binary else limit):return {"error":"size"}
			if binary:
				if not f.store_buffer(block) or f.get_error()!=OK:return {"error":"write"}
				if now-last>=220 or count==total:
					var speed:=float(count-start)*1000./maxi(1,now-last)
					rate=speed if rate==0. else lerpf(rate,speed,.28)
					if progress.is_valid():progress.call_deferred(count,rate)
					last=now
					start=count
			else:body.append_array(block)
		c.close()
		if binary:
			f.flush()
			if f.get_error()!=OK:return {"error":"write"}
			f.close()
			if count!=total:return {"error":"network"}
		elif length>=0 and count!=length:return {"error":"network"}
		return {"error":"","body":body,"offset":offset}
	return {"error":"redirect"}

# Resolve the same public artifact via the GitHub API if the web route
# is unavailable. The API cannot authorize a different build or digest.
func asset_url(name:String,version:="")->String:
	var listing:=get_url(API,"",0,1048576)
	if listing.error!="":return ""
	var data:=Store.parse(listing.body)
	if data.get("draft",true) or data.get("prerelease",true):return ""
	if version!="" and data.get("tag_name","")!="v"+version:return ""
	for item in data.get("assets",[]):
		if item is Dictionary and item.get("name")==name and int(item.get("id",0))>0:
			return API.trim_suffix("latest")+"assets/"+str(int(item.id))
	return ""

func get_feed()->Dictionary:
	var res:=get_url(ROOT+"latest/download/"+FEED)
	if res.error!="" and not cancelled():
		var mirror:=asset_url(FEED)
		if mirror!="":res=get_url(mirror)
	return res

func download(version:String,asset:Dictionary,path:String)->String:
	var primary:String=ROOT+"download/v"+version+"/"+asset.name
	var last:="network"
	for attempt in 4:
		if cancelled():return "paused"
		var url:=primary
		if attempt in [1,3]:
			var alternative:=asset_url(asset.name,version)
			if alternative!="":url=alternative
		var res:=get_url(url,path,int(asset.size))
		last=res.error
		if last in ["","paused","write","size","redirect","tls","range"]:break
		if attempt<3:
			for i in 6*(1<<attempt):
				if cancelled():return "paused"
				OS.delay_msec(100)
	return "paused" if cancelled() else last
