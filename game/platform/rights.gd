extends RefCounted
## Offline substitute for a storefront. Ledger and the client's cached grants are separate.
const V = preload("res://platform/vault.gd")
const LEDGER := "user://lab/receipts.json"
const TRIAL_TIME := 900
var state:Dictionary
var offers:Dictionary
var open_test:=false

func _init(d:Dictionary,preview:=false):
	state=d
	open_test=preview
func free_preview(item:Dictionary)->bool:
	return open_test and item.released and item.kind in ["mission","model"]
func price(item:Dictionary)->String:
	return "测试期免费" if free_preview(item) else item.price
func now()->int:
	return int(Time.get_unix_time_from_system())
func owns(item:Dictionary)->bool:
	return item.license!="dlc" or state.receipts.has(item.id)
func remaining(id:String)->int:
	return maxi(0,int(state.trials.get(id,0))-now())
func can_use(item:Dictionary)->bool:
	return free_preview(item) or owns(item) or remaining(item.id)>0
func order(id:String)->bool:
	if open_test:return false
	var products:Array=offers.get(id,[id])
	var book:=V.read(LEDGER)
	if book.is_empty() and FileAccess.file_exists(LEDGER):return false
	for key in products:
		if not book.has(key):book[key]={"order":"local-"+str(now()),"offer":id}
	if not V.save(LEDGER,book):return false
	return restore()
func restore()->bool:
	var book:=V.read(LEDGER)
	if book.is_empty() and FileAccess.file_exists(LEDGER):return false
	state.receipts=book
	return true
func trial(id:String)->bool:
	if open_test:return false
	if state.trials.has(id) or state.receipts.has(id):return false
	state.trials[id]=now()+TRIAL_TIME
	return true
