"""Rock sections for the cut-and-cover galleries, in the same mesh datum
as the game survey. Only the lining occupies the inside of a tunnel."""
from math import cos, sin

import numpy as np
import trimesh


def _shell(s, group, n, m, profile):
    # Front and rear bulkheads, weathered upper surface, interior soffit,
    # base and flanks form a single watertight closed profile.
    points, faces = [], []
    for j in range(m):
        for i in range(n):
            above, below = profile(i, j)
            points.extend([above, below])

    def quad(a,b,c,d):
        faces.extend([(a,b,c),(a,c,d)])

    for j in range(m):
        for i in range(n):
            q = (j*n+i)*2
            if i<n-1 and j<m-1:
                u,v = q+2,q+n*2
                quad(q,v,v+2,u)
                quad(q+1,u+1,v+3,v+1)
            if i==0 and j<m-1:
                quad(q,q+1,q+2*n+1,q+2*n)
            if i==n-1 and j<m-1:
                quad(q,q+2*n,q+2*n+1,q+1)
            if j==0 and i<n-1:
                quad(q,q+2,q+3,q+1)
            if j==m-1 and i<n-1:
                quad(q,q+1,q+3,q+2)
    mesh=trimesh.Trimesh(points,faces,process=False)
    assert mesh.is_watertight and mesh.is_winding_consistent and mesh.volume>0
    s.mesh(group,points,faces,"stone")


def ice_cut(s):
    # Retain real vertical shoulders beside the gallery. The crown may vary
    # but all sections share an unobstructed 62 m by 41 m portal.
    rng=np.random.default_rng(9718)
    m=24
    for group,xx in (
        ("RockLeeward",np.linspace(-435.,-34.27,40)),
        ("RockSpine",np.linspace(-34.48,34.48,36)),
        ("RockWindward",np.linspace(34.27,425.,39)),
    ):
        def profile(i,j):
            x=xx[i]
            w=float(np.clip((abs(x)-41.)/145.,0.,1.))
            v=2*j/(m-1.)-1.
            z=v*(94.+w*(147.+104.*sin(.0131*x)))
            # Outer ridges break into smaller scree fans. Fractured cliff
            # lips roll down toward the entrance abutments at each end.
            left=np.exp(-((x+128.)/78.)**2-((z-31.)/148.)**2)
            right=np.exp(-((x-174.)/71.)**2-((z+29.)/151.)**2)
            talus=max(0.,1.-(abs(x)/388.)**1.83)
            ridge=22.*sin(x*.037+z*.033)+12.*cos(z*.054-x*.061)
            ridge+=6.4*cos(.169*x+.102*z)+5.2*sin(.118*x-.192*z)
            top=talus*(136.+116.*left+164.*right+ridge)
            top*=1.-(.46+.54*w)*abs(v)**2.29
            top-=14.+8.*w
            top+=rng.uniform(-9.,9.)*w
            upper=(x+rng.uniform(-2.8,2.8)*w,top,z*(.94+w*(-.03+.04*sin(x*.153))))
            if abs(x)<46.:
                upper=(x,max(top,63.),z*.94)
            if group=="RockSpine":
                q=min(abs(x)/34.48,1.)
                arch=17.34+28.7*(max(0.,1.-q*q)**.5)
                lower=(x,arch,z)
            else:
                lower=(x,-290.,z*(1.+w*.038*cos(x*.178)))
            return upper,lower
        _shell(s,group,len(xx),m,profile)


def mesa(s):
    n,m=54,15

    def profile(i,j):
        x=344.*(i/(n-1.)-.5)
        v=j/(m-1.)
        edge=abs(x)/172.
        long=124.+8.*sin(x*.067)+6.*sin(x*.147)
        front=58.-min(1.,max(0.,(abs(x)-36.)/40.))*(12.+9.*cos(.129*x))
        zn=-long+v*(long-front)
        crest=83.+14.*sin(.044*x+zn*.021)+6.*sin(.118*x-zn*.134)
        crest+=4.3*cos(.22*x-.262*zn)+7.*sin(.041*x+.142*zn)
        height=(crest+34.)*(1.-abs(v-.5)**2.31*1.47)*(1.-edge**2.61)-18.
        return (x,height,zn), (x,-185.,zn)
    _shell(s,"RockMesa",n,m,profile)
