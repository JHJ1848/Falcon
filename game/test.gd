extends SceneTree
const Pilot=preload("res://pilot.gd")
func _init():
    var ok=true
    for correct in [true,false]:
        var p=Pilot.new()
        for i in range(3600):
            var u=p.demo_input()
            if not correct:u.z=0
            p.advance(1./120.,u)
        print("SWEEP=",correct,"  gates=",p.passed,"  status=",p.victory,"  clearance=",p.narrow_clearance,"  time=",p.clock)
        print(JSON.stringify(p.events))
        ok=ok and ((p.passed==5 and p.victory and not p.failed) if correct else (p.failed and p.passed==3 and p.narrow_clearance<0))
    quit(0 if ok else 1)
