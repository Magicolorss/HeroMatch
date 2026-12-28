"""Numerical ACES 2.0 regression, no image I/O. See charts/aces2.md for provenance."""
import argparse
import bisect
import hashlib
import json
import math
from pathlib import Path
from statistics import mean
import subprocess
import tempfile

CONFIG = 'studio-config-v4.0.0_aces-v2.0_ocio-v2.5'
CONFIG_SHA = '3a48b0421e51d4284ec07187f86b74387321550b65f5a2f237885bf269dbc99e'
DATA = Path('charts/aces2.json')
DATA_SHA = '673c0e40a76011af808eddad6494526c448c89022521a8a68b95fcd3b72996e6'
VIEWS = [
    ['Rec.1886 Rec.709 - Display', 'ACES 2.0 - SDR 100 nits (Rec.709)'],
    ['P3-D65 - Display', 'ACES 2.0 - SDR 100 nits (P3 D65)'],
    ['Rec.2100-PQ - Display', 'ACES 2.0 - HDR 1000 nits (P3 D65)'],
]
# AP1 linear. Include the toe, 18% grey, over-range, strong chroma and signed RGB.
GREYS = [0, .0005, .003, .007, .0078125, .01, .02, .04, .09, .18, .36,
         .5, .72, 1, 2, 4, 8, 16, 32, 64, 128]
PATCHES = [[x]*3 for x in GREYS] + [
    [.65,.02,.02],[.02,.65,.02],[.02,.02,.65],[.65,.65,.02],[.02,.65,.65],[.65,.02,.65],
    [4,.5,.4],[.5,4,.4],[.4,.5,4],[-.002,.04,.11],[.38,.18,.09],
]
STOPS = [0,-2,2]


def reference():
    import PyOpenColorIO as ocio
    assert ocio.__version__ == '2.5.2'
    config = ocio.Config.CreateFromBuiltinConfig(CONFIG)
    assert hashlib.sha256(config.serialize().encode()).hexdigest() == CONFIG_SHA
    def processor(*args):
        return config.getProcessor(*args).getOptimizedCPUProcessor(ocio.OPTIMIZATION_NONE).applyRGB
    encode = processor('ACEScg','ACEScct')
    views = [processor('ACEScct',d,v,ocio.TRANSFORM_DIR_FORWARD) for d,v in VIEWS]
    chart = [[encode([x*2**ev for x in p]) for p in PATCHES] for ev in STOPS]
    display = [[[view(p) for p in row] for row in chart] for view in views]
    return dict(config=CONFIG, views=VIEWS, stops=STOPS, acescct=chart, display=display), views


def pq_nits(v):
    x = max(0,v)**(32/2523)
    return 10000*(max(0,x-3424/4096)/(2413/128-2392/128*x))**(16384/2610)


def check_anchors(data):
    # Academy neutral-axis targets in nits, rounded to three decimals.
    for view,expect,eotf in (
        (0,[0,10,45.757,63.988],lambda v:100*v**2.4),
        (1,[0,10,45.757,63.988],lambda v:100*v**2.6),
        (2,[0,14.512,106.564,205.783],pq_nits)):
        for neutral,want in zip([0,.18,1,2],expect):
            got = data['display'][view][0][GREYS.index(neutral)]
            assert all(abs(eotf(v)-want)<.025 for v in got), (view,neutral,got,want)


def process(binary, chart, model):
    with tempfile.TemporaryDirectory(prefix='hm-aces2-') as folder:
        runner = str(Path(folder)/'meter')
        subprocess.run(['clang++','-std=c++17','-O1','-Wall','-Wextra','-Werror','-Ivendor','-Isrc',
                        'tests/aces2.cpp','-o',runner],check=True)
        stream = '\n'.join(' '.join(map(str,p)) for row in chart for p in row)
        raw = subprocess.check_output([runner,binary,*model],text=True,input=stream)
    values = [list(map(float,row.split())) for row in raw.splitlines()]
    assert len(values)==160 and all(len(p)==3 and all(map(math.isfinite,p)) for p in values)
    return [values[i:i+32] for i in range(0,160,32)]


def peak(a,b):
    return max(abs(x-y) for x,y in zip(a,b))


def offline(data, out):
    # Interpolate *only* near a neutral reference knot. Never substitute
    # independent RGB curves for the full colour appearance transform.
    chart = data['acescct']
    worst = max(peak(test,ref) for frame in out for test,ref in zip(frame,chart[0]))
    assert worst<2e-6, ('unexpected ACEScct recovery',worst)
    axis = [p[1] for p in chart[0][:len(GREYS)]]
    assert all(x<y for x,y in zip(axis,axis[1:]))
    maximum = 0.
    for table in data['display']:
        codes = [p[1] for p in table[0][:len(GREYS)]]
        assert all(x<=y for x,y in zip(codes,codes[1:]))
        for frame in out[1:]:
            for rgb,want in zip(frame,codes):
                value = mean(rgb)
                i = min(len(axis)-1,max(1,bisect.bisect_left(axis,value)))
                t = (value-axis[i-1])/(axis[i]-axis[i-1])
                estimate = codes[i-1]+t*(codes[i]-codes[i-1])
                maximum = max(maximum,1023*abs(estimate-want))
    assert maximum<.03
    print('PASS ACES 2.0 offline 32 patches at +/-2 EV, Live and Freeze, '
          f'peak ACEScct error {worst:.7g}, neutral LUT peak {maximum:.5f} normalized 10-bit steps')


def direct(data, out, views, binary, model):
    # Additional direct end-to-end check of every before/after triplet.
    from collections import defaultdict
    cases = defaultdict(list)
    for frame,ev in [(1,-2),(3,2)]:
        cases[32,ev] = list(zip(out[0],data['acescct'][STOPS.index(ev)],out[frame],out[frame+1]))
    stream = subprocess.check_output(['build/test-binary',binary,*model],text=True)
    for line in stream.splitlines():
        n,k,i,*v = line.split()
        rows = cases[int(n),int(k)]
        assert int(i)==len(rows) and len(v)==12
        rows.append([list(map(float,v[j:j+3])) for j in range(0,12,3)])
    assert set(cases)=={(32,-2),(32,2)} | {(n,k) for n in (24,140) for k in (1,2,3)}
    for index,view in enumerate(views):
        print(VIEWS[index][0],VIEWS[index][1])
        for (n,k),rows in cases.items():
            assert len(rows)==n
            outputs = [[view(p) for p in row] for row in rows]
            assert all(math.isfinite(v) for row in outputs for p in row for v in p)
            def error(j):
                return mean(1023*abs(x-y) for row in outputs for x,y in zip(row[0],row[j]))
            before,live,lock = map(error,(1,2,3))
            delta = max(1023*peak(r[2],r[3]) for r in outputs)
            worst = max(1023*peak(r[0],r[j]) for r in outputs for j in (2,3))
            print(f'  {n} case {k} mean before={before:.5f} live={live:.5f} '
                  f'locked={lock:.5f} peak={worst:.5f} freeze_delta={delta:.5f}')
            assert max(live,lock)<min(before*.1, .05 if n==32 else 2.5)
            assert delta<.1
            if n==32:
                # SDR power functions may amplify a sub-black sign change.
                # Keep the 1-step limit everywhere except for two readings
                # that are each less than 1 step from zero (never clamp).
                for row in outputs:
                    for p in row[2:]:
                        for x,y in zip(row[0],p):
                            near_black = index<2 and max(abs(x),abs(y))*1023 < 1
                            assert abs(x-y)*1023<1 or near_black, (index,x,y)
            else:
                assert worst<24
    print('PASS direct OCIO ACES 2.0 transforms, 3 displays x 556 target patch comparisons')


def main():
    if not __debug__:
        raise SystemExit('Run with Python assertions enabled')
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--binary',default='dist/HeroMatch.ofx.bundle/Contents/MacOS/HeroMatch.ofx')
    ap.add_argument('--ocio',action='store_true',help='also run the full pinned OCIO transform')
    ap.add_argument('--generate',type=Path,help='write independent reference vectors to a new file')
    args = ap.parse_args()
    if args.generate:
        data,_ = reference()
        check_anchors(data)
        with args.generate.open('x') as f:
            json.dump(data,f,separators=(',',':'),allow_nan=False)
            f.write('\n')
        return
    assert hashlib.sha256(DATA.read_bytes()).hexdigest()==DATA_SHA
    data = json.loads(DATA.read_text())
    assert data['config']==CONFIG and data['views']==VIEWS and data['stops']==STOPS
    check_anchors(data)
    if args.ocio:
        generated,views = reference()
        assert generated==data
    for mode in ([],['bradford']):
        print('Capture model', 'Bradford' if mode else 'CAT16')
        out = process(args.binary,data['acescct'],mode)
        offline(data,out)
        if args.ocio:
            direct(data,out,views,args.binary,mode)


if __name__=='__main__':
    main()
