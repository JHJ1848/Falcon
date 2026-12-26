"""Flight-deck tow tractor and six-wheel crash tender, authored in metres."""
from math import sin, cos, pi
from yard import Cad, tube, vec


def wheel(m,key,r,width):
    # Hub-centric wheel local X outwards. A hollow, rounded tire surrounds
    # the rim; wheel nuts and twin grooves share its rotating reference frame.
    profile=[(.54*r,-.49*width),(.83*r,-.49*width),(.961*r,-.36*width),
             (r,-.19*width),(r,.19*width),(.961*r,.36*width),
             (.83*r,.49*width),(.54*r,.49*width),(.54*r,-.49*width)]
    m.add(key,"rubber","revolve(["+",".join(vec(p) for p in profile)+"],segs=18)"
          +" | smooth(angle=49) | rot(0,90,0)")
    m.cylinder(key,"tread",r*.56,width*.85,(0,0,0),"x",16)
    m.cylinder(key,"light",r*.52,width*.24,(width*.377,0,0),"x",16)
    m.cylinder(key,"slab",r*.25,width*.15,(width*.492,0,0),"x",12)
    for j in range(6):
        a=j*pi/3
        m.cylinder(key,"steel",r*.066,width*.087,(width*.533,r*.381*sin(a),r*.381*cos(a)),"x",6)


def tractor():
    m=Cad("aircraft_tractor","forma")
    wheel(m,"TugWheel",.424,.389)
    k="Tug"
    m.part(k,"tread",(2.21,.438,4.55),(0,.55,0),.11,"vertical",sides=2)
    m.part(k,"tow",(2.59,.45,4.66),(0,.997,0),.19,"vertical",sides=2)
    m.part(k,"tow",(2.39,.438,1.55),(0,1.279,1.47),.128,"vertical",sides=2)
    m.part(k,"tow",(1.33,.37,1.93),(.503,1.348,-.413),.094,"all",sides=2)
    m.part(k,"weld",(1.1,.39,.91),(-.648,1.136,-1.84),.1,"vertical",sides=2)
    m.part(k,"rubber",(.681,.136,.635),(-.657,1.266,-.04),.061)
    m.part(k,"rubber",(.71,.51,.161),(-.657,1.491,.278),.058,turns=(13.,0,0))
    m.strut(k,"steel",(-.63,1.16,-.95),(-.63,1.562,-.638),.056)
    m.add(k,"rubber","pipe(.229,.194,.047,segs=16) | rot(-22,0,0) | move(-.63,.63,1.55)")
    m.part(k,"rubber",(.398,.046,.047),(-.63,1.55,-.63),.014)
    m.part(k,"glass",(1.02,.6,.041),(-.66,1.705,-1.298),0,turns=(14.,0,0))
    for s in [-1,1]:
        m.strut(k,"tread",(-.66+.52*s,1.335,-1.39),(-.66+.52*s,2.099,-1.2),.045)
        m.cylinder(k,"tread",.044,.878,(-.66+.52*s,1.66,.571),"y",8)
        m.part(k,"slab",(.34,.327,.88),(s*1.196,.626,.0),.068)
        m.part(k,"warning",(.32,.108,.83),(s*1.235,.48,.0),.036)
        m.part(k,"weld",(.573,.302,.141),(s*.749,.907,-2.341),.051)
        m.part(k,"lit",(.456,.17,.089),(s*.749,.907,-2.402),.031)
        m.part(k,"marker",(.267,.18,.06),(s*1.,.967,2.336),.023)
        for z in [-1.446,1.446]:
            m.cylinder(k,"steel",.086,.82,(s*.822,.424,z),"x",12)
            m.part(k,"tow",(.593,.116,1.238),(s*1.107,.932,z),.053)
        for z in [-2.35,2.35]:
            m.part(k,"rubber",(.51,.22,.218),(s*.943,.55,z),.065)
    m.part(k,"ivory",(1.349,.107,2.138),(-.61,2.076,-.333),.042)
    m.part(k,"black",(.59,.271,.097),(0,.96,-2.31),.044)
    for j in range(6):
        m.part(k,"steel",(.041,.224,.032),(-.23+j*.092,.96,-2.371))
        m.part(k,"black",(.962,.05,.037),(.528,1.528,-.889+j*.166),.012)
    m.part(k,"tread",(1.791,.267,.125),(0,1.321,2.269),.047)
    for i in range(6):
        m.part(k,"warning",(.127,.247,.043),(-.731+.28*i,1.321,2.342),.014,turns=(0,0,-27.))
    m.cylinder(k,"steel",.173,.391,(0,.68,2.477),"z",12)
    m.cylinder(k,"brass",.067,.359,(0,.68,2.64),"y",8)
    m.cylinder(k,"slab",.127,.132,(-.62,2.19,.28),"y",12)
    m.cylinder(k,"caution",.093,.129,(-.62,2.32,.28),"y",12)
    return m


def rescue():
    m=Cad("foam_tender","forma")
    wheel(m,"TenderWheel",.574,.476)
    k="Tender"
    m.part(k,"weld",(2.345,.62,7.182),(0,.694,0),.128)
    m.part(k,"rescue",(2.789,.742,7.201),(0,1.293,0),.172,"vertical",sides=2)
    m.part(k,"red",(2.7,1.301,4.089),(0,2.02,1.36),.116,"vertical",sides=2)
    m.part(k,"rescue",(2.76,1.911,2.52),(0,1.865,-2.151),.148,"vertical",sides=3)
    m.part(k,"glass",(2.56,.866,.127),(0,2.157,-3.399),.039,turns=(11.,0,0))
    m.part(k,"light",(2.93,.146,2.78),(0,2.799,-2.146),.061)
    m.part(k,"weld",(2.811,.367,.273),(0,.781,-3.533),.079)
    m.part(k,"ivory",(2.811,.094,.273),(0,1.517,-3.483),.042)
    m.part(k,"slab",(1.56,.512,.091),(0,1.276,-3.57),.044)
    for j in range(5):
        m.part(k,"rib",(1.38,.046,.054),(0,1.111+.077*j,-3.629),.018)
    m.part(k,"light",(.082,.9,.062),(0,2.17,-3.477),.021,turns=(11.,0,0))
    for s in (-1.,1.):
        m.part(k,"glass",(.054,.725,1.747),(s*1.397,2.199,-2.18),.021)
        m.part(k,"lit",(.36,.234,.128),(s*1.07,1.28,-3.602),.044)
        m.part(k,"marker",(.643,.19,.19),(s*1.02,2.97,-3.139),.053)
        m.part(k,"marker",(.459,.107,.083),(s*1.03,1.12,3.617),.029)
        m.part(k,"ivory",(.104,.138,7.),(s*1.374,1.39,.0),.033)
        m.part(k,"steel",(.27,.163,1.17),(s*1.362,.989,-1.291),.059)
        m.strut(k,"tread",(s*1.36,2.44,-3.04),(s*1.69,2.43,-3.15),.043)
        m.part(k,"black",(.102,.342,.185),(s*1.71,2.304,-3.15),.035)
        for z in (-2.142,1.48,2.841):
            m.cylinder(k,"tread",.133,1.69,(s*.716,.574,z),"x",12)
            m.part(k,"rescue",(.64,.143,1.49),(s*1.216,1.201,z),.039)
        for z in (.052,1.355,2.661):
            m.part(k,"girder",(.157,1.14,1.21),(s*1.329,2.036,z),.042)
            m.part(k,"rib",(.179,.998,1.09),(s*1.343,2.036,z),.045)
            for j in range(6):
                m.part(k,"steel",(.068,.039,1.063),(s*1.412,1.657+j*.139,z),.017)
            m.part(k,"black",(.097,.091,.37),(s*1.434,1.713,z),.031)
        m.cylinder(k,"steel",.044,4.39,(s*1.23,2.99,1.245),"z",8)
        for i in range(5):
            m.cylinder(k,"rib",.048,.331,(s*1.23,2.831,-.72+i*1.0),"y",8)
        m.cylinder(k,"steel",.043,2.41,(s*.36,1.792,3.688),"y",8)
    for i in range(8):
        m.cylinder(k,"steel",.035,.731,(0,.812+i*.288,3.688),"x",8)
    m.cylinder(k,"slab",.413,.334,(0,3.015,-1.32),"y",16)
    m.cylinder(k,"warning",.274,.407,(0,3.302,-1.32),"y",12)
    m.add(k,"rescue",tube([(0,3.409,-1.32),(0,3.48,-1.32),(0,3.71,-1.55),
                           (.0,3.95,-2.83)],.128,12))
    m.cylinder(k,"black",.179,.322,(0,3.96,-2.848),"z",16)
    for z in [.218,1.487,2.686]:
        m.cylinder(k,"slab",.46,.116,(0,2.726,z),"y",16)
        m.cylinder(k,"rib",.35,.068,(0,2.803,z),"y",16)
    return m
