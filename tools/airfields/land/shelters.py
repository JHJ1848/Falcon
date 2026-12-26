"""Sliding hardened shelters. The two sites use different load paths."""
from math import cos, sin, pi
import numpy as np
from fabricate import Kit, rotation, SIDES, strip


def doors(k, ice):
    """Two leaves per side. The first leaf carries the powered drop arm."""
    half = 20. if ice else 18.
    high = 12.12 if ice else 11.59
    throat = -1.65 if ice else -1.43
    hydro = high+1.01
    stem = throat-.49
    accent = "orange" if ice else "rail"
    width = half*.5
    for leaf,depth in enumerate((.46,1.26)):
        # Recessed threshold guides with parallel cheeks and raised railhead.
        for y in (depth-.087,depth+.087):
            k.block((0,y,.071),(half*3.06,.058,.053),"steel","Trim")
        k.block((0,depth,.061),(half*3.06,.12,.015),"pit","Trim")
        k.block((0,depth,high+.22),(half*3.04,.32,.51),"beam")
        for s,label in zip(SIDES,("L","R")):
            group = ("Inner" if not leaf else "Outer")+label
            cx = s*width*(leaf+.5)
            root = lambda x,y,z: (cx+s*x, depth+y, z)
            m = (("icy","whiteleaf") if ice else ("greenside","redleaf"))[leaf]
            k.use("steel_panel",root(0,0,high*.5+.066),m,group,(width-.055,1.,high-.068))
            k.block(root(0,-.178,.67),(width-.10,.10,1.12),"navy" if ice else "olive",group)
            # Corrugated plate bays between I-shaped mullions.
            for j in range(6):
                x = (j-2.5)*(width-.55)/6.
                k.block(root(x,-.166,high*.55),((width-.55)/6-.044,.079,high-2.36),m,group)
            for x in [-width*.5+.145,0,width*.5-.145]:
                k.block(root(x,-.187,high*.5),(.16,.16,high-.28),"slate",group)
                k.block(root(x,-.278,high*.5),(.24,.055,high-.18),"steel",group)
            for z in (.25,1.35,high*.52,high-.55):
                k.block(root(0,-.29,z),(width-.06,.13,.125),"navy" if ice else "beam",group)
            # The inside face has an open Warren stiffening frame.
            for side in SIDES:
                k.link(root(side*width*.47,.215,.73),root(0,.215,high-.55),.14,.20,"beam",group)
                for z in (.53,high-.53):
                    k.block(root(side*width*.36,.218,z),(width*.235,.15,.52),"steel",group)
            k.block(root(0,-.223,2.03),(width-.19,.044,.47),accent,group)
            k.block(root(0,-.258,2.44),(width-.19,.042,.097),"chalk",group)
            # High-contrast sight edges and rollers are visible from the apron.
            if not leaf:
                x = -width*.5
                k.block(root(x+.18,-.328,high*.5),(.32,.12,high-.19),"rubber",group)
                for j in range(9):
                    k.block(root(x+.18,-.408,1.03+j*.98),(.31,.045,.45),accent,group,
                            axes=rotation(s*16,1))
                k.block(root(x+.54,-.40,high-1.79),(.63,.39,.86),"steel",group,"foot")
            for dx in (-.30,.30):
                k.use("bogie",root(width*dx,0,.228),"jet",group,axes=rotation(90,0))
                k.block(root(width*dx,-.19,.395),(.64,.12,.29),"steel",group)
            for x in (-.27,.27):
                for z in (1.54,high*.52+.23,high-.80):
                    k.use("bolt",root(width*x,-.235,z),"chrome",group)
    for sign,label in zip(SIDES,("L","R")):
        def v(x,y,z):
            return (sign*x,y,z)
        # Hydraulic cylinders telescope from the outboard pivot. A separate
        # carriage pulls the second leaf through a 2:1 synchronising chain.
        axis = rotation(sign*90,1)
        scale = (1.,1.,half/18.)
        fixed = half+.68
        k.use("jack_barrel",v(fixed+7.12*scale[2],stem,hydro),"primer" if not ice else "navy",
              scale=scale,axes=rotation(-sign*90,1))
        k.use("jack_middle",v(half*2/3+.42,stem,hydro),"steel","StageA"+label,scale,axis)
        k.use("jack_stage",v(half/3+.4,stem,hydro),"chrome","StageB"+label,scale,axis)
        k.use("jack_rod",v(.45,stem,hydro),"chrome","Inner"+label,scale,axis)
        k.use("flange",v(fixed+.25,stem,hydro),"chrome","Trim",axes=axis)
        for station in (fixed+.52, fixed+half*.335):
            k.block(v(station,stem+.375,hydro),(.51,.91,1.07),"steel","Trim","foot")
            k.block(v(station,stem+.10,hydro),(.13,.92,.93),"beam","Trim","foot")
            k.use("cross_pin",v(station,stem+.07,hydro),"chrome","Trim")
        for z in (.56,.65):
            k.rod(v(.08,stem+.29,hydro+z),v(fixed+4.,stem+.29,hydro+z),.058,"jet")
        k.block(v(.48,stem,hydro),(.46,.45,.43),"slate","Inner"+label,"foot")
        k.link(v(.48,stem,hydro),v(.48,stem,high-1.84),.32,.31,"beam","Inner"+label)
        k.block(v(.48,stem*.5,high-1.84),(.31,-stem+.34,.26),"steel","Inner"+label)
        k.use("clevis",v(.48,stem,high-1.84),accent,"Inner"+label)
        k.use("cross_pin",v(.48,stem,high-1.84),"chrome","Inner"+label)
        # Platform brackets and fixed winches terminate outside the open gate.
        for z in (1.5,5.5,9.):
            k.block(v(half+.96,throat-.09,z),(.83,.25,1.84),"navy","Trim","foot")
            k.block(v(half+.96,throat-.24,z),(.64,.08,1.48),accent,"Trim")
            for dz in SIDES:
                k.use("bolt",v(half+.96,throat-.30,z+dz*.67),"steel","Close",1.42)
        k.block(v(half+.28,throat-.14,5.25),(.135,.12,9.57),"jet")
        for z in (1.2,3.65,6.1,8.55):
            k.block(v(half+.28,throat-.22,z),(.118,.063,.80),"signal","Trim")
    # The flashing strip is separate from the steady interior light family.
    k.block((0,throat-.16,high+.16),(half*1.89,.30,.32),"jet")
    for x in np.linspace(-half+.8,half-.8,31):
        k.block((x,throat-.349,high+.16),(.62,.08,.14),"signal","Trim")


def trusses(k, ice):
    """Crown arches on the snow site, knee-braced trapezoids in the mesa."""
    red = [(-23,11.35),(-21.1,13.6),(-14.5,15.8),(0.,15.8),
           (14.5,15.8),(21.1,13.6),(23,11.35)]
    white = [(-23,8.94),(-22,11),(-19,14),(-14,16.5),(-7.3,17.8),
             (0.,18.2),(7.3,17.8),(14,16.5),(19,14),(22,11),(23,8.94)]
    curve = np.asarray(white if ice else red)
    crown = curve*[.986,1.]-[0.,.21]
    lower = crown*[.975,1.]-[0.,1.42 if ice else 1.22]
    for i,depth in enumerate(np.linspace(3.12,52.08,7)):
        # Columns bolt to plinths and flank a protected clear span.
        for sign in SIDES:
            x = sign*crown[0,0]
            k.block((x,depth,.59),(1.32,1.39,1.16),"ash","Mass","foot")
            k.block((x,depth,crown[0,1]*.5),(.39,.26,crown[0,1]),"beam")
            for dy in SIDES:
                k.block((x,depth+dy*.185,crown[0,1]*.5),(.55,.112,crown[0,1]),"steel","Trim")
            k.link((x,depth,crown[0,1]-3.4),(x*.84,depth,lower[1,1]),.24,.37,"slate")
            for y in SIDES:
                k.block((x,depth+.32*y,1.19),(.92,.31,.099),"jet","Trim")
                k.use("bolt",(x-sign*.305,depth+.34*y,1.26),"chrome","Close",1.21,rotation(90,0))
        for j in range(len(crown)-1):
            def point(ring, p):
                return np.array([ring[p,0],depth,ring[p,1]])
            a,b,c,d = point(crown,j),point(crown,j+1),point(lower,j),point(lower,j+1)
            # The centre of a mesa truss has an unbroken straight chord.
            if ice or j!=3:
                end = 4 if not ice and j==2 else j+1
                k.link(a,point(crown,end),.38,.28,"steel","Mass")
                k.link(c,point(lower,end),.32,.21,"slate","Mass")
            k.link(a,c,.16,.16,"beam")
            count = max(1,round(np.linalg.norm(b-a)/1.8))
            for q in range(count):
                t = (q+.50)/count
                p = c+(d-c)*t
                k.link(a+(b-a)*q/count,p,.106,.133,"steel")
                k.link(a+(b-a)*(q+1)/count,p,.106,.133,"steel")
        for x in [-14.,-7.,0.,7.,14.]:
            z = np.interp(x,lower[:,0],lower[:,1])-.19
            k.block((x,depth,z),(2.46,.68,.22),"beam","Trim")
            k.block((x,depth,z-.128),(2.25,.54,.07),"bulb","Trim")
    for x in (-19,-13,-7,0,7,13,19):
        z = np.interp(x,crown[:,0],crown[:,1])-.1
        k.block((x,27.54,z),(.17,50.95,.28),"steel","Trim")



def bay(k, ice):
    """Floor markings, suspended crane, service balcony and accessible stairs."""
    accent = "orange" if ice else "rail"
    k.block((0.,27.18,-.098),(49.4,54.7,.306),"tarmac")
    k.wall((-24.7,-1.76,0.),(24.7,-1.76,0.),(24.7,-.16,.055),(-24.7,-.16,.055),.17,"ash")
    for y in np.arange(4.,53.,4.):
        k.block((0.,y,.057),(45.9,.022,.014),"seal","Trim")
    for s in SIDES:
        k.block((s*12.3,27,.065),(.13,50,.017),"rail","Trim")
        k.block((s*18.3,27,.065),(.14,50,.017),"ivory","Trim")
        k.block((s*17.85,27,.058),(.36,50,.008),"jet","Trim")
        for y in range(3,53,2):
            k.block((s*17.85,y,.065),(.31,1.84,.012),"slate","Trim")
        k.block((s*22.53,27,.81),(.77,51,1.5),"plinth")
        k.block((s*22.49,27,1.81),(.88,51,.26),accent,"Trim")
        # Overhead crane runway, one track on either side.
        for z in (8.47,9.12):
            k.block((s*20.58,27,z),(.68,50,.12),"steel")
        k.block((s*20.58,27,8.79),(.14,50,.67),"beam")
        for y in np.linspace(3.12,52.08,7):
            k.link((s*22.56,y,6.83),(s*20.67,y,8.48),.28,.28,"steel")
            k.block((s*21.40,y,8.35),(2.3,.36,.18),"navy","Trim")
    for y in range(2,51,3):
        k.block((0,y,.068),(.16,1.85,.016),"rail","Trim")
    for y in (8.,26.,44.):
        k.block((0.,y,.068),(5.25,.18,.015),"rail","Trim")
        for s in SIDES:
            k.block((s*2.565,y,.068),(.12,1.4,.015),"rail","Trim")
    # Girder trolley, transverse rail and static hook at the hardstand.
    k.block((0,37,9.96),(41.43,1.31,1.32),accent,"Mass","wall_plug")
    for z in (9.41,10.5):
        k.block((0,37,z),(41.58,1.52,.13),"navy","Trim")
    for x in range(-19,20,2):
        k.block((x,36.32,9.93),(.102,.134,1.),accent,"Trim")
    k.block((-12.,37.,9.42),(3.5,2.25,1.64),"beam","Trim","foot")
    k.use("housing",(-12.,37.,8.43),accent,"Trim")
    for s in SIDES:
        k.rod((-12+s*.42,37.,8.53),(-12+s*.21,37.,5.7),.035,"jet","Trim")
    k.block((-12.,37.,5.46),(.73,.49,.68),accent,"Trim","foot")
    arc = [(-11.85+.21*cos(t),37,4.96+.24*sin(t)) for t in np.linspace(pi,2.20*pi,7)]
    k.rod((-12.06,37.,5.21),arc[0],.073,"jet")
    # Swept hook, with one ring per bend instead of overlapping end caps.
    rings = []
    t = np.arange(8)*pi/4
    for point,delta in zip(arc,np.gradient(np.array(arc),axis=0)):
        side = np.cross(delta,[0.,1.,0.])
        side /= np.linalg.norm(side)
        rings.append(point+.068*(np.outer(np.sin(t),side)+np.outer(np.cos(t),[0.,1.,0.])))
    k.mesh(*strip(rings),"jet","Close")
    # Fixed catwalk and boiler cells sit outside the 32 m marshalling envelope.
    k.block((20.,30.,3.08),(4.41,32,.29),"slate","Trim")
    k.rail((17.83,14.14,3.22),(17.83,45.87,3.22),height=1.12)
    k.rail((17.83,45.87,3.22),(22.28,45.87,3.22))
    k.steps((18.93,8.7,.055),(18.93,14.,3.22),1.39)
    for y in range(15,47,5):
        k.block((18.19,y,1.54),(.16,.16,3.15),"beam","Trim")
        k.link((18.19,y,.64),(20.12,y,3.01),.14,.14,"slate")
    for y in (21,25,31,35,40):
        k.block((21.3,y,4.43),(1.5,2.24,2.31),"mint" if not ice else "slate","Trim","foot")
        k.louver((20.5,y,4.88),1.66,.81,"navy",rotation(-90),"Close")
    for i,x in enumerate((-15.,-9.,-3.,3.,9.,15.)):
        k.louver((x,52.68,7.41),5.37,2.58,"steel")
        k.block((x,52.61,4.08),(5.89,.17,.35),accent,"Trim")
        k.block((x,52.32,9.48),(3.75,.23,.11),"bulb","Trim")
        if not i%2:
            k.block((x,51.25,1.47),(4.22,3.09,2.98),"olive","Trim","slab")
            for dx in (-1.44,1.44):
                k.block((x+dx,51.25,1.49),(.12,3.22,3.07),"steel","Trim")
    for j in range(3):
        code = ("2" if ice else "1")+str(j+1)
        k.digits(code,(0.,52.55,10.8),1.93,"chalk","Code"+str(j))


def frontage(k, ice):
    unit = "ice" if ice else "red"
    concrete = "salt" if ice else "sand"
    panel = "navy" if ice else "teal"
    high = 12.12 if ice else 11.59
    face = -1.65 if ice else -1.43
    half = 20. if ice else 18.
    accent = "orange" if ice else "rail"
    k.use(unit+"_vault",(0,0,0),"cool" if ice else "cast")
    k.use(unit+"_back",(0,0,0),"cool" if ice else "ash")
    k.use(unit+"_portal",(0,0,0),concrete)
    # Close the soffit over both rail pockets. Its top sits under the brow.
    k.block((0,1.05,high+2.21),(47.17,2.01,3.64),"ash")
    for s in SIDES:
        k.use(unit+"_cheek",(0,0,0),"cool" if ice else "cast",scale=(s,1,1))
        k.block((s*30.4,1.08,5.51),(1.66,2.1,11.24),"ash","Mass","wall_plug")
        k.block((s*27.07,1.04,12.04),(7.3,2.08,.72),"ash")
        k.use("baffle",(s*(half+6.66),face-.08,0.),"cool" if ice else "cast")
        k.use("baffle",(s*(half+4.73),face-.17,0.),"salt" if ice else "sand",
              scale=(.95,.83,1.26))
        k.louver((s*(half+3.05),face-.04,6.37),1.45,2.84,"beam")
        k.block((s*(half+3.),face-.12,2.15),(1.68,.26,3.36),"beam","Trim","foot")
        k.block((s*(half+3.),face-.31,1.81),(1.17,.19,2.62),panel,"Trim","foot")
        k.block((s*(half+3.),face-.44,2.23),(.65,.05,.45),"glass","Trim")
        k.block((s*(half+3.),face-.46,3.58),(.83,.13,.21),"bulb","Trim")
        k.block((s*(half+3.),face-.24,.273),(1.83,1.83,.54),"ash","Trim","foot")
        k.block((s*(half+3.),face-1.46,.14),(1.83,.69,.28),"cool","Trim","foot")
        k.rail((s*(half+3.91),face-.43,.54),(s*(half+3.91),face-1.91,.24),gap=2)
        # Cast section joints and paired ferrules.
        for x in (4.6,9.8,14.9,20.15):
            z = high+2.98
            k.block((s*x,face-.017,z),(.035,.038,4.84),"ash","Trim")
            for dz in (-1.4,1.11):
                for dx in (-.21,.21):
                    k.use("bolt",(s*x+dx,face-.032,z+dz),"beam","Close",1.6)
        # Intake cowls have a hollow throat, a cap and live pipework.
        x = s*31.25
        # Bring the air intakes out of the covered arch. Two return shafts
        # tie into the cheek wall and terminate ahead of the rock face.
        k.block((x,.21,6.32),(4.22,6.76,13.44),"cool" if ice else "cast","Mass","wall_plug")
        k.block((x,.21,13.24),(4.39,6.89,.78),"snow" if ice else "ash","Mass","foot")
        k.block((x,-3.233,5.02),(4.02,.22,9.47),panel,"Mass","wall_plug")
        k.block((x,-3.344,1.47),(4.08,.15,.45),accent,"Trim")
        for height in (3.7,7.5,11.34):
            k.louver((x,-3.36,height),3.22,2.43,"steel")
            for edge in SIDES:
                k.block((x+edge*1.89,-3.20,height),(.19,.33,2.82),"slate","Trim")
        k.use("cowl",(x,-1.23,13.63),panel)
        k.use("cowl_cap",(x,-1.23,16.74),"pearl" if ice else "steel")
        for dx in SIDES:
            for dy in SIDES:
                k.rod((x+dx*.77,-1.23+dy*.77,16.15),(x+dx*.77,-1.23+dy*.77,16.75),.064,"jet")
        k.use("fluid_pipe",(x-s*.78,-2.88,13.57),accent,"Trim",scale=(s,1,1))
        for y in (2.51,7.78,14.96):
            k.block((s*36.,y,1.26),(2.77,.49,2.56),"ash","Trim","foot")
        k.block((s*22.2,face-.17,10.28),(2.71,.77,.46),"jet","Trim")
        k.block((s*22.2,face-.62,10.22),(2.39,.18,.29),"bulb","Trim")
        for z in (1.71,3.18,4.65,6.12,7.59):
            k.block((s*(half+4.69),face-1.46,z),(1.42,.052,.42),accent,"Trim",axes=rotation(s*22.,1))
    # Unit number and the cantilevered breakwater above the hydraulic drive.
    k.block((0.,face-.25,high+3.65),(8.43,.52,3.38),panel,"Mass","wall_plug")
    k.block((0.,face-.548,high+3.64),(7.98,.099,2.87),"jet","Trim")
    for j in range(3):
        digits = ("2" if ice else "1")+str(j+1)
        k.digits(digits,(0.,face-.645,high+3.61),2.06,"chalk","Code"+str(j))
    for s in SIDES:
        for i in range(3):
            k.block((s*(2.42+.49*i),face-.618,high+3.65),(.24,.11,1.36),accent,"Trim",axes=rotation(-s*21,1))
        for x in (5.87,8.93,11.99,15.05):
            k.block((s*x,face-.11,high+3.16),(2.72,.24,.31),panel,"Trim")
        for x in (6.,11.,16.,21.):
            k.link((s*x,face-.03,high+1.46),(s*x,face-1.97,high+2.08),.18,.16,"steel")
            k.block((s*x,face-1.81,high+2.08),(1.48,.31,.15),"bulb","Trim")
    k.block((0.,face-1.02,high+2.23),(45.63,2.08,.27),panel,"Mass","wall_plug")
    k.block((0.,face-2.04,high+2.27),(45.61,.17,.24),accent)
    if ice:
        k.block((0.,face-1.08,high+2.48),(45.75,2.23,.31),"snow","Mass","foot")


def build_shelter(ice):
    k = Kit("PolarVault" if ice else "MesaVault")
    frontage(k,ice)
    doors(k,ice)
    trusses(k,ice)
    bay(k,ice)
    return k
