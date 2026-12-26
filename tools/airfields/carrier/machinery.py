"""Machinery modules. Forma solids authored about their true joints."""
from math import sin, cos, pi
from yard import Cad, vec, tube


def launch_system():
    m=Cad("catapult","forma")
    # The rail carriage and bridle share only a hinge line, so the fork can
    # unlatch from the nose-gear tow pin before the piston runs to its stop.
    m.part("Carriage","tread",(.077,.255,1.33),(0,-.139,.04),.014)
    m.part("Carriage","steel",(.072,.081,.52),(0,-.016,-.038),.011)
    m.part("Carriage","brass",(.077,.059,.33),(0,.052,-.084),.014)
    for x in (-.028,.028):
        m.part("Carriage","chrome",(.018,.071,.108),(x,.067,-.007),.008)
        m.strut("Bridle","steel",(x,.0,.0),(x*1.57,.228,.156),.012,12)
        m.strut("Bridle","girder",(x,.0,.0),(x*1.57,.192,.159),.011,12)
    m.cylinder("Bridle","steel",.018,.094,(0.,.101,.07),"x",16)
    m.cylinder("Carriage","steel",.016,.11,(0.,.07,0.),"x",12)
    for x in [-.044,.044]:
        m.add("Bridle","brass","pipe(.036,.018,.018,segs=16) | rot(0,90,0)"+
              f" | move({x},-.156,.228)")
        m.cylinder("Bridle","steel",.019,.022,(x,.228,.156),"x",8)
    # The cooled deflector spans the two jet axes and is articulated at z=0.
    m.part("Deflector","girder",(14.8,.19,4.31),(0,-.133,2.17),.054)
    for index in range(8):
        x=-6.44+1.84*index
        m.part("Deflector","steel",(1.797,.054,4.07),(x,-.019,2.155),.015)
        m.part("Deflector","tread",(1.704,.031,3.87),(x,.019,2.155),.013)
        for i in (-1,1):
            m.part("Deflector","steel",(.093,.18,3.88),(x+.72*i,-.273,2.17),.026)
            m.cylinder("Deflector","warning",.088,.64,(x+.45*i,-.007,.06),"x",12)
            for z in (.35,1.54,2.73,3.91):
                m.cylinder("Deflector","chrome",.036,.034,(x+.742*i,.041,z),"y",6)
        for j in range(6):
            m.part("Deflector","rib",(.075,.033,3.78),(x-.537+.214*j,.038,2.16),.009)
        m.cylinder("Deflector","red",.063,3.58,(x,-.283,2.17),"z",8)
        for z in (.39,2.17,3.89):
            m.cylinder("Deflector","steel",.093,.079,(x,-.283,z),"z",12)
    m.cylinder("Deflector","black",.101,14.58,(0,-.008,.06),"x",20)
    for edge in (-1,1):
        m.part("Deflector","warning",(.176,.071,4.125),(edge*7.266,.004,2.17),.021)
        m.cylinder("Deflector","brass",.143,.44,(edge*5.16,-.207,3.11),"x",16)
        m.cylinder("Deflector","steel",.077,.51,(edge*5.16,-.207,3.11),"x",16)
    for x in (-7.19,7.19):
        for i in range(7):
            m.part("Deflector","weld",(.255,.014,.26),(x,.049,.45+i*.56),turns=(0,32.,0))
    m.part("Deflector","red",(14.72,.067,.104),(0.,.011,4.26),.021)
    # Normalized +Y ram from bottom y=0 to top y=1, stretched by its live pins.
    m.cylinder("Ram","tread",.155,.52,(0,.26,0),"y",16)
    m.cylinder("Ram","chrome",.084,.47,(0,.759,0),"y",16)
    m.cylinder("Ram","warning",.179,.068,(0,.54,0),"y",16)
    m.cylinder("Ram","steel",.181,.064,(0,.119,0),"y",16)
    m.cylinder("Ram","rubber",.098,.046,(0,.937,0),"y",16)
    m.part("Ram","steel",(.37,.074,.37),(0,.036,0),.032)
    # Recessed service hatches, locking cleats and opposed steel ports.
    m.part("RailLocks","girder",(.151,.031,.41),(0,.0,.0),.011)
    for z in [-.111,.111]:
        m.cylinder("RailLocks","steel",.041,.019,(0,.021,z),"y",8)
        m.cylinder("RailLocks","black",.019,.006,(0,.033,z),"y",6)
    m.cylinder("Anchor","tread",.157,.032,(0,-.009,0),"y",12)
    m.add("Anchor","steel","pipe(.156,.115,.011,segs=12) | move(0,0,.009)")
    for j in range(3):
        m.part("Anchor","rib",(.034,.017,.232),(0,.012,0),turns=(0,60*j,0))
    m.part("Drain","rib",(.38,.025,.922),(0,.0,0),.011)
    for i in range(7):
        m.part("Drain","black",(.29,.014,.071),(0,.013,-.36+.119*i))
    m.cylinder("Inset","steel",.211,.032,(0,0,0),"y",12)
    m.cylinder("Inset","black",.161,.039,(0,.013,0),"y",12)
    # Plated light pedestal and optical element are distinct instance groups.
    m.cylinder("Optic","star",.123,.048,(0,.036,0),"y",12)
    m.part("Optic","star",(.198,.039,.18),(0,.059,0),.017)
    m.cylinder("Wire","tread",.028,1.,(0,.5,0),"y",8)
    m.cylinder("Wire","steel",.032,.022,(0,.012,0),"y",8)
    m.cylinder("Wire","steel",.032,.022,(0,.988,0),"y",8)
    m.cylinder("Jack","steel",.033,1.,(0,.5,0),"y",8)
    m.cylinder("Jack","warning",.057,.33,(0,.22,0),"y",8)
    m.cylinder("Jack","black",.065,.13,(0,.91,0),"y",8)
    return m


def sensors():
    m=Cad("mast_gear","forma")
    m.cylinder("Radar","slab",1.1,.19,(0,.094,0),"y",24)
    m.cylinder("Radar","light",.75,.79,(0,.55,0),"y",24)
    m.cylinder("Radar","girder",.94,.232,(0,.97,0),"y",24)
    m.part("Radar","girder",(5.22,.26,1.43),(0,1.24,.17),.086)
    m.part("Radar","battleship",(7.04,3.38,.49),(0,2.88,0),.23,"vertical",(-11.,0,0))
    m.part("Radar","slab",(6.72,3.21,.24),(0,2.823,-.236),.11,"vertical",(-11.,0,0))
    for j in range(11):
        y=1.504+j*.26
        m.part("Radar","girder",(6.58,.11,.087),(0,y,-.37-(y-2.82)*.194),
               .021,turns=(-11.,0,0))
    for j in range(9):
        x=-3.218+j*.8045
        m.part("Radar","light",(.097,3.05,.16),(x,2.936,.263),.024,turns=(-11.,0,0))
        m.strut("Radar","rib",(x,1.43,.869),(x,4.27,.019),.072)
        if j<8:
            m.strut("Radar","steel",(x,1.43,.869),(x+.8045,4.27,.019),.027,6)
    m.cylinder("Radar","steel",.084,6.73,(0,4.528,-.324),"x",10)
    m.cylinder("Radar","steel",.119,6.74,(0,1.373,.861),"x",10)
    for s in [-1.,1.]:
        m.cylinder("Radar","light",.083,1.78,(s*3.17,5.257,-.338),"y",8)
        m.cylinder("Radar","marker",.107,.14,(s*3.17,6.14,-.338),"y",8)
        m.strut("Radar","girder",(s*2.56,1.25,.73),(s*2.21,4.23,.07),.12,6)
    # A tapered four-panel windsock with two open ends and a braced swivel.
    for j in range(5):
        base=.425-.049*j
        tail=base-.049
        segment = [(base,0.),(tail,.61),(tail-.013,.61),(base-.013,0.),(base,0.)]
        m.add("Sock","rescue" if j%2 == 0 else "ivory",
              "revolve(["+",".join(vec(a) for a in segment)+"],segs=16) | smooth(angle=35)"
              + f" | rot(90,0,0) | move(0,{-.61*j-.74},0)")
    for j in range(4):
        a=j*pi*.5
        m.strut("Sock","chrome",(0.,0.,0.),(.423*cos(a),.423*sin(a),.74),.013,6)
    m.add("Sock","steel","pipe(.443,.404,.066,segs=20) | rot(-90,0,0) | move(0,-.74,0)")
    m.cylinder("Mast","girder",.273,.38,(0,.19,0))
    m.cylinder("Mast","steel",.119,5.56,(0,2.95,0))
    m.cylinder("Mast","steel",.071,1.45,(0,6.09,0))
    m.cylinder("Mast","black",.147,.29,(0,6.78,0))
    for i in range(5):
        m.cylinder("Mast","warning",.125,.39,(0,.73+i*.94,0),"y",12)
    for i in range(7):
        m.cylinder("Mast","steel",.035,.042,(.21*cos(i*2*pi/7),.398,.21*sin(i*2*pi/7)),"y",6)
    return m


def service():
    m=Cad("deck_services","forma")
    # Port service cells shared by all catwalks, with real wire-open geometry.
    m.cylinder("Stanchion","steel",.038,1.143,(0,.571,0),"y",6)
    m.part("Stanchion","girder",(.22,.18,.22),(0,.09,0),.036)
    m.strut("Stanchion","rib",(0,.67,0),(.19,.09,0),.024,6)
    # A 3 m horizontal hinged safety net installed below wheel level, facing +X.
    m.part("Net","slab",(2.23,.11,.1),(1.07,0,-1.42),.028)
    m.strut("Net","light",(0,-.6,-1.42),(2.11,.0,-1.42),.059)
    m.part("Net","rib",(.098,.115,2.95),(2.12,0,0),.034)
    m.cylinder("Net","steel",.032,2.94,(.07,.006,0),"z",8)
    for j in range(7):
        m.cylinder("Net","steel",.014,2.92,(.31+j*.26,.015,0),"z",5)
    for j in range(8):
        m.cylinder("Net","girder",.016,2.06,(1.1,.008,-1.22+j*.344),"x",5)
    # Pressure vessel, rail brackets, gauge protectors and transfer pipes.
    for s in (-1,1):
        m.part("Plant","girder",(.38,.48,2.91),(s*1.83,.24,0),.061)
        m.cylinder("Plant","rubber",1.082,.154,(s*1.85,1.45,0),"x",16)
        m.cylinder("Plant","rib",.89,.19,(s*2.99,1.45,0),"x",16)
        m.add("Plant","battleship","sphere(.853,segs=16) | scale(.66,1,1)"+
              f" | move({s*3.06},0,1.45)")
        for z in [-1.,1.]:
            m.strut("Plant","steel",(s*1.83,.44,z*1.27),(s*1.83,1.33,z*.98),.09)
    m.cylinder("Plant","light",1.04,5.99,(0,1.45,0),"x",24)
    m.cylinder("Plant","warning",1.052,.424,(.14,1.45,0),"x",24)
    for x in [-.98,1.27]:
        m.cylinder("Plant","steel",.25,.43,(x,2.51,0),"y",12)
        m.cylinder("Plant","red",.32,.093,(x,2.75,0),"y",16)
        m.cylinder("Plant","steel",.047,.22,(x,2.9,0),"y",12)
        m.add("Plant","red",f"pipe(.187,.13,.048,segs=12) | move({x},0,3.012)")
    m.add("Plant","red",tube([(1.27,2.71,0.),(1.27,2.71,.87),(1.27,2.38,1.24),
          (1.27,.46,1.24),(1.02,.275,1.24),(-3.45,.275,1.24)],.071,8))
    m.part("Power","tread",(2.19,.22,4.04),(0,.12,0),.069)
    m.part("Power","battleship",(2.09,1.94,3.94),(0,1.14,0),.069)
    for s in (-1.,1.):
        m.part("Power","black",(.21,1.49,2.01),(s,1.22,-.58),.043)
        for j in range(7):
            m.part("Power","rib",(.156,.074,1.88),(1.119*s,.647+j*.192,-.58),.021,turns=(0,0,29*s))
        m.part("Power","rib",(.19,1.39,1.13),(s,1.12,1.12),.046)
        m.cylinder("Power","lit",.073,.046,(s*1.12,1.52,1.38),"x",8)
    m.part("Power","light",(2.23,.143,4.02),(0,2.149,0),.067)
    m.cylinder("Power","tread",.108,1.34,(.75,2.32,1.61),"y",10)
    m.cylinder("Power","steel",.139,.08,(.75,2.97,1.61),"y",10)
    return m

def landing_lights():
    """Port visual landing aid, facing aircraft arriving from the bow."""
    m=Cad("glide_lens","forma")
    name="Datum"
    m.part(name,"tread",(1.01,3.583,.77),(0,2.65,0),.092)
    m.part(name,"black",(.868,3.48,.17),(0,2.65,-.437),.057)
    m.part(name,"girder",(7.13,.92,.814),(0,2.61,.014),.135,"vertical")
    m.cylinder(name,"chrome",.091,6.56,(0,2.114,.08),"x",12)
    m.cylinder(name,"warning",.134,6.29,(0,2.095,.08),"x",12)
    for side in (-1.,1.):
        x=2.23*side
        m.part(name,"slab",(1.38,.141,2.18),(x,.07,0),.047)
        m.part(name,"steel",(.587,.288,.689),(x,.28,.0),.062)
        m.part(name,"rib",(.368,1.78,.458),(x,1.273,0),.051)
        m.strut(name,"girder",(x,.171,.91),(x,1.821,.0),.09)
        m.strut(name,"rib",(x,.171,-.88),(x,1.821,.0),.075)
        m.strut(name,"girder",(.41*side,1.22,.11),(x,2.33,.11),.091)
        m.part(name,"black",(2.81,.767,.169),(x-.213*side,2.64,-.389),.047)
        m.part(name,"rib",(3.24,.081,1.),(x-.18*side,3.085,-.118),.026)
        m.part(name,"tread",(1.64,.497,.52),(x,3.42,-.068),.078)
        for j in range(3):
            m.cylinder(name,"rubber",.199,.181,(x+side*(.51*j-.51),3.42,-.365),"z",12)
        for j in range(5):
            px=side*(.91+j*.566)
            m.cylinder(name,"steel",.217,.236,(px,2.65,-.487),"z",16)
            m.cylinder(name,"rubber",.194,.217,(px,2.65,-.523),"z",16)
            m.part(name,"girder",(.489,.032,.42),(px,2.864,-.551),.009)
            m.cylinder(name,"green",.121,.145,(px,2.65,.41),"z",12)
        for i in (-1.,1.):
            for s in (-1.,1.):
                m.cylinder(name,"chrome",.062,.049,(x+s*.54,.172,i*.94),"y",6)
        m.cylinder(name,"brass",.062,3.26,(.424*side,2.64,-.587),"y",8)
    for j in range(-3,4):
        y=2.65+j*.433
        m.part(name,"weld",(.804,.41,.223),(0.,y,-.604),.032)
        m.part(name,"slab",(.774,.033,.352),(0.,y+.186,-.656),.015)
        m.cylinder(name,"black",.168,.144,(0.,y,-.688),"z",16)
    m.part(name,"rib",(1.156,.137,.986),(0.,4.453,-.095),.04)
    m.part(name,"girder",(.853,1.517,.344),(0.,2.46,.562),.093)
    m.add(name,"black",tube([(-2.12,.18,.4),(-2.12,1.38,.4),
          (-1.98,1.6,.4),(-.464,2.37,.4),(-.3,2.37,.639)],.032,8))
    m.cylinder("Lens","star",.149,.09,(0.,0.,-.025),"z",16)
    return m
