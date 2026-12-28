"""Color difference for paired, relative-reflectance chart samples. Not a display QA metric."""
from math import sin,cos,degrees,radians,atan2,sqrt,exp,hypot
def de00(a,b):
    l1,a1,b1=a
    l2,a2,b2=b
    c=(hypot(a1,b1)+hypot(a2,b2))/2
    g=(1-sqrt(c**7/(c**7+25**7)))/2
    a1*=1+g;a2*=1+g
    c1,c2=hypot(a1,b1),hypot(a2,b2)
    h1,h2=degrees(atan2(b1,a1))%360,degrees(atan2(b2,a2))%360
    dh=h2-h1
    h=(h1+h2)/2
    if c1*c2==0:h*=2;dh=0
    elif abs(dh)>180+1e-10:
        dh+=360 if dh<0 else -360
        h+=180 if h<180 else -180
    l=(l1+l2)/2;c=(c1+c2)/2
    T=1-.17*cos(radians(h-30))+.24*cos(radians(2*h))+.32*cos(radians(3*h+6))-.20*cos(radians(4*h-63))
    dl=(l2-l1)/(1+.015*(l-50)**2/sqrt(20+(l-50)**2))
    dc=(c2-c1)/(1+.045*c)
    dH=2*sqrt(c1*c2)*sin(radians(dh/2))/(1+.015*c*T)
    rt=-2*sqrt(c**7/(c**7+25**7))*sin(radians(60*exp(-((h-275)/25)**2)))
    return sqrt(dl*dl+dc*dc+dH*dH+rt*dc*dH)
def lab(rgb):
    XYZ=((.6624541811,.1340042065,.156187687),(.2722287168,.6740817658,.0536895174),(-.0055746495,.0040607335,1.0103391003))
    def dot(m,v):return tuple(sum(a*b for a,b in zip(row,v)) for row in m)
    brad=((.8951,.2664,-.1614),(-.7502,1.7135,.0367),(.0389,-.0685,1.0296))
    back=((.9869929,-.1470543,.1599627),(.4323053,.5183603,.0492912),(-.0085287,.0400428,.9684867))
    d50=(.9642,1,.8249)
    val=dot(brad,dot(XYZ,rgb))
    white=dot(brad,dot(XYZ,(1,1,1)))
    xyz=dot(back,tuple(x*t/ref for x,t,ref in zip(val,dot(brad,d50),white)))
    def f(x):return x**(1/3) if x>(6/29)**3 else x*(29/6)**2/3+4/29
    x,y,z=[f(x/w) for x,w in zip(xyz,d50)]
    return 116*y-16,500*(x-y),200*(y-z)

# ACEScct inverse, independent of plug-in code, followed by relative AP1 to D50 Lab.
def linear(x):
    if x <= 0.155251141552511: return (x-0.0729055341958355)/10.5402377416545
    return 2.0**(x*17.52-9.72)
if __name__=='__main__':
    import sys, statistics
    from collections import defaultdict
    assert abs(de00((50,2.6772,-79.7751),(50,0,-82.7485))-2.0425)<.00005
    data=defaultdict(dict)
    for line in sys.stdin:
        n,k,i,*p=line.split()
        n,k,i=int(n),int(k),int(i)
        assert len(p)==12 and i not in data[n,k] and 0<=i<n
        h,b,l,f=[lab(tuple(linear(float(x)) for x in p[j:j+3])) for j in (0,3,6,9)]
        data[n,k][i]=(de00(h,b),de00(h,l),de00(h,f),de00(l,f))
    assert len(data)==6
    for n in (24,140):
        for k in (1,2,3):
            assert len(data[n,k])==n
            before,live,locked,shift=zip(*data[n,k].values())
            print(f'{n} patches variant {k} DE00 mean before={statistics.mean(before):.5f} live={statistics.mean(live):.5f} locked={statistics.mean(locked):.5f} max_freeze_change={max(shift):.6f}')
            assert statistics.mean(locked)<.35 and statistics.mean(live)<.35 and max(shift)<.005
    print("PASS loaded OFX binary, numeric neutral and cast signals, patch centers and freeze")

