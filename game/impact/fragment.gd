extends RigidBody3D
# The solver consistently sees scaled linear/angular velocity; gravity follows rate squared.
# Preserve solver contact impulses when returning from slow motion, including ricochets.
var rate=.095
var previous=.095
var resistance=.032
var initial=Vector3.ZERO
var generation=0
var source_tag=""
var inherited=Vector3.ZERO
var collide_at=.048

func _integrate_forces(state:PhysicsDirectBodyState3D):
	var dt=state.step*rate
	var v=state.linear_velocity/previous
	v/=1.+resistance*v.length()*dt
	v.y-=9.81*dt
	state.linear_velocity=v*rate
	state.angular_velocity*=rate/previous*exp(-.43*dt)
	previous=rate

