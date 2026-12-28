# No media output. Test the actual embedded demo script with macOS JavaScriptCore.
from pathlib import Path
from html.parser import HTMLParser
import json
import subprocess

# The control mock should fail on a missing DOM target. In particular,
# dynamically constructed names such as skinValue must exist in the guide.
class Guide(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = set()
        self.references = set()
        self.defaults = {}

    def handle_starttag(self, tag, attrs):
        props = dict(attrs)
        name = props.get("id")
        if name:
            assert name not in self.ids, name
            self.ids.add(name)
            if tag == "input":
                self.defaults[name] = props.get("value")
        for field in ("for", "aria-describedby", "aria-labelledby"):
            self.references.update(props.get(field, "").split())
        href = props.get("href", "")
        if href.startswith("#"):
            self.references.add(href[1:])

html = Path("Quick Start.html").read_text()
guide = Guide()
guide.feed(html)
guide.close()
assert guide.references <= guide.ids, guide.references - guide.ids
assert guide.defaults["skin"] == "0"
assert 'targetNode' in guide.ids and all(f'<option>{label}</option>' in html for label in ('01 Balance','02 Contrast','03 Look'))
assert all(term in html for term in ('non-shared', 'System Events', 'Automation', 'Accessibility', 'Resolve in English'))
assert "Choose by #" in html and "include" in guide.ids and "only" in guide.ids
assert Path("VERSION").read_text().strip() in html and "Live Match Group" not in html
assert all(x in html for x in ("Sampling and freeze", "Save reference only", "Hero Status shows Live"))
assert "Capture Hero" not in html
assert "Add Hero Shot" in html and "Add Shots" in html and "Next unvisited" in html
src = html.split("<script>")[1].split("</script>")[0]
before = "var ids=" + json.dumps(sorted(guide.ids)) + ";" + """

var registry={},tick;
const nav=[{hash:'#controls'},{hash:'#lab'},{hash:'#practice'}];
const document={querySelectorAll:()=>nav,getElementById:function(i){if(!ids.includes(i))throw new Error("Missing control "+i);return registry[i]||(registry[i]={style:{},selectedIndex:0,focus:function(){}})}};
const clearTimeout=function(){tick=null},setTimeout=function(f){tick=f};
function check(v){if(!v)throw new Error("Failed at "+new Error().stack)}
"""
after = """
for(const link of nav){
 const panel=by(link.hash.slice(1));panel.tagName=link.hash==='#practice'?'H1':'DETAILS';
 link.onclick();check(!!panel.open===(panel.tagName==='DETAILS'));
}
check(by('ev').textContent==='+0.85 EV' && by('spread').textContent==='0.21 stops');
check(by('warmMix').textContent==='100%'&&by('otherMix').textContent==='100%');
check(by('skinValue').textContent==='0.00'&&by('sampleRange').textContent==='1 of 1 within this clip');
const frames=(n,edge)=>{by('frames').selectedIndex=n;by('edge').selectedIndex=edge;by('edge').onchange()};
for(let n=0;n<3;n++)for(let edge=0;edge<3;edge++){
 frames(n,edge);
 const valid=edge===0?n*2+1:n+1;
 check(by('sampleRange').textContent===valid+' of '+(n*2+1)+' within this clip');
 const html=by('frameStrip').innerHTML;
 check((html.match(/class="here"/g)||[]).length===1);
 check((html.match(/class="asked"/g)||[]).length===valid-1);
 check((html.match(/class="outside"/g)||[]).length===(edge?2:0));
}
frames(0,0);check(by('scanDemo').hidden&&by('demoLock').disabled);
frames(2,0);check(!by('scanDemo').hidden&&by('scanReadout').textContent.includes('1/5 fr'));
by('demoCheck').onclick();check(by('demoLock').disabled);
by('demoScan').onclick();check(by('demoLock').disabled&&by('scanReadout').textContent.includes('returned'));
by('demoCheck').onclick();check(by('scanReadout').textContent==='Scan preview | +0.84 EV | 5/5 fr | Freeze to apply');
check(!by('scanTime').hidden&&by('scanTime').textContent.includes('s left'));
by('exposure').value='0.5';by('exposure').oninput();check(by('scanReadout').textContent.includes('+0.42 EV'));
by('exposure').value='1';by('exposure').oninput();
by('demoLock').onclick();check(by('scanTime').hidden);check(by('scanReadout').textContent==='Locked | +0.84 stops | 5/5 fr');
scanStart-=60001;by('mode').selectedIndex=2;by('mode').onchange();
check(by('scanTime').hidden&&by('scanReadout').textContent==='Locked | 0.00 stops | 5/5 fr');
by('mode').selectedIndex=0;by('mode').onchange();
by('resetScan').onclick();check(by('scanReadout').textContent.includes('1/5 fr'));
frames(2,1);by('demoScan').onclick();by('demoCheck').onclick();
check(by('scanReadout').textContent.includes('3/5 fr'));
scanStart-=60001;remaining();check(by('scanTime').hidden);
check(by('demoLock').disabled&&by('scanReadout').textContent.includes('Expired'));
frames(1,2);by('demoScan').onclick();by('demoCheck').onclick();check(by('scanReadout').textContent.includes('2/3 fr'));
by('area').onchange();check(by('scanReadout').textContent.includes('1/3 fr')&&by('demoLock').disabled);
// Full-window gating affects both the lock and a new hero, never playback or a saved lock.
by('allFrames').checked=true;by('allFrames').onchange();
by('demoScan').onclick();by('demoCheck').onclick();by('demoLock').onclick();
check(by('demoLock').disabled&&by('scanReadout').textContent.includes('Need all')&&scanStage==='checked');
by('sampleRole').selectedIndex=1;by('sampleRole').onchange();by('demoCheck').onclick();
check(by('demoLock').hidden&&by('scanReadout').textContent.includes('Hero pending'));
for(const n of [1,2]){
 frames(n,1);by('demoScan').onclick();by('demoCheck').onclick();
 check(by('scanReadout').textContent.includes('Hero pending')&&by('scanReadout').textContent.includes('Need all'));
 by('allFrames').checked=false;by('allFrames').onchange();check(by('scanReadout').textContent.includes('Hero ready'));
 by('allFrames').checked=true;by('allFrames').onchange();
 frames(n,0);by('demoScan').onclick();by('demoCheck').onclick();check(by('scanReadout').textContent.includes('Hero ready'));
}
by('sampleRole').selectedIndex=0;by('sampleRole').onchange();by('demoScan').onclick();by('demoCheck').onclick();
check(!by('demoLock').disabled);by('demoLock').onclick();by('allFrames').checked=false;by('allFrames').onchange();
check(scanStage==='locked'&&by('scanReadout').textContent.includes('Locked'));
frames(0,0);check(by('allFrames').disabled&&by('scanDemo').hidden);
by('skin').value='0.75';by('skin').oninput();
check(by('warmMix').textContent==='25%'&&by('otherBar').style.width==='100%');
check(by('ev').textContent==='+0.85 EV'&&by('spread').textContent==='0.21 stops');
by('mode').selectedIndex=1;by('mode').onchange();
check(by('skin').disabled&&by('warmMix').textContent==='0%'&&by('otherMix').textContent==='0%');
check(by('balance').disabled && by('spread').textContent==='0.00 stops');
by('mode').selectedIndex=2;by('mode').onchange();check(by('exposure').disabled && by('ev').textContent==='0.00 EV');
check(!by('skin').disabled&&by('skinValue').textContent==='0.75'&&by('warmBar').style.width==='25%');
by('mode').selectedIndex=0;by('mode').onchange();
by('skin').value='1';by('skin').oninput();check(by('warmMix').textContent==='0%'&&by('ev').textContent==='+0.85 EV');
by('strength').value='0.5';by('strength').oninput();check(by('ev').textContent==='+0.42 EV'&&by('otherMix').textContent==='50%'&&by('warmBar').style.width==='0%');
for(let i=0;i<5;i++){
 check(by('pattern').selectedIndex===i);
 check((by('plate').innerHTML.match(/<rect /g)||[]).length===[57,57,60,24,85][i]);
 by('next').onclick();
}
check(by('pattern').selectedIndex===0);by('prev').onclick();check(by('pattern').selectedIndex===4);
by('area').selectedIndex=2;by('area').onchange();check(by('roi').style.inset==='37.5%');
by('area').selectedIndex=4;by('area').onchange();check(by('sampleLabel').textContent==='Right third');
check(by('captureHint').textContent.includes('CAT16'));
by('captureModel').selectedIndex=1;by('captureModel').onchange();check(by('captureHint').textContent.includes('Bradford'));
function queue(){
 check(phase==='start'&&by('scopeChoice').hidden&&by('shotTable').hidden);
 by('addShots').onclick();check(rows.length===0);
 by('addHero').onclick();check(phase==='pinned'&&!by('scopeChoice').hidden&&rows.length===0);
 check(by('heroState').textContent==='Live'&&by('run').hidden);
 by('addShots').onclick();check(phase==='ready'&&!by('shotTable').hidden&&!by('live').checked)
}
queue();
check(by('run').textContent==='Match 4 shots'&&rows.length===6&&rows[5].state==='Ready');
const rowHTML=i=>by('shots').innerHTML.split('<tr data-row="'+i+'"')[1].split('</tr>')[0];
check(rows[2].tc==='01:00:14:12'&&rows[2].sample==='01:00:14:08'&&rows[2].state==='Ready');
check(rowHTML(2).includes('>Visible sample</td>')&&rowHTML(2).includes('>01:00:14:08</td>'));
check(rowHTML(2).includes('A higher clip covers the midpoint at 01:00:14:12'));
check(rows[3].sample===null&&rows[3].state==='Protected'&&rowHTML(3).includes('Fully covered'));
check(rowHTML(3).includes('>—</td>')&&!rowHTML(3).includes('01:00:18:21')&&!rowHTML(3).includes('<button'));
toggle(3);check(rows[3].state==='Protected'&&selectedRows()===4);
check(by('reviewBar').hidden);by('nextLive').onclick();check(cursor===-1);
by('run').onclick();check(phase==='ready');
by('all').onclick();check(by('run').disabled);
by('all').onclick();toggle(0);toggle(1);check(by('run').textContent==='Match 3 shots'&&rows[1].state==='Protected');
by('live').checked=true;by('run').onclick();check(phase==='busy');
tick();by('nextLive').onclick();check(by('reviewBar').hidden&&cursor===-1);
by('stop').onclick();check(phase==='stopped'&&index===1&&rows[4].state==='Not run'&&rows[5].state==='Not run');
check(!by('reviewBar').hidden);by('prevLive').onclick();check(cursor===2);
jump(0);jump(1);jump(3);jump(4);check(!by('position').textContent.includes('01:00:14:12'));check(cursor===2&&by('position').textContent.includes('01:00:14:08'));
by('nextLive').onclick();check(cursor===2);
by('restore').onclick();check(rows[2].state==='Restored');
check(by('reviewBar').hidden&&by('position').hidden&&cursor===-1);
by('scene').selectedIndex=1;by('scene').onchange();queue();check(rows.length===2);
by('live').checked=true;by('run').onclick();tick();tick();check(phase==='done'&&index===2);
check(!by('reviewBar').hidden&&cursor===-1);
by('nextLive').onclick();check(cursor===0&&by('position').textContent.includes('Warm'));
by('prevLive').onclick();check(cursor===1&&by('position').textContent.includes('Bright'));
by('nextLive').onclick();check(cursor===0);
by('shots').onclick({target:{dataset:{jump:'1'}}});check(cursor===1);
by('shots').ondblclick({target:{closest:s=>s==='button'?null:{dataset:{row:'0'}}}});
check(cursor===0&&by('position').textContent.includes('1 of 2')&&rows.every(r=>r.state==='Live'));
by('restore').onclick();tick();check(rows.every(r=>r.state==='Restored'));by('reset').onclick();
check(cursor===-1&&by('reviewBar').hidden&&by('position').hidden);
// Re-read an expanded queue. Row 1 changes position after adding an earlier shot.
by('scene').selectedIndex=0;by('scene').onchange();queue();
const arrival=rows[0];toggle(0);by('live').checked=true;by('whole').checked=true;by('whole').onchange();
by('run').onclick();check(phase==='ready'&&by('message').textContent.includes('Add Shots'));
by('addShots').onclick();
check(!by('live').checked&&whole&&by('whole').disabled&&rows.indexOf(arrival)===1&&arrival.state==='Excluded');
check(rows[3].sample==='01:00:14:08'&&rows[4].sample===null&&rows[4].why==='Fully covered');
const n=rows.length,unique=new Set(rows.map(r=>r.track+r.tc));
check(n===unique.size&&n>=13&&rows.filter(r=>r.state==='Ready').length>=10);
by('addShots').onclick();check(rows.length===n&&arrival.state==='Excluded');
const pick=input=>{by('numbers').value=input;by('only').onclick()};
const states=()=>rows.map(r=>r.state).join(',');
const prior=states();
for(const bad of ['','1,','0','99','1-999999999','3','3-2','1, a','1,,2']){
 pick(bad);check(states()===prior&&by('message').className==='error');
}
pick('1, 4-8,4, 5-7');check(by('run').textContent==='Match 5 shots'&&rows[4].state==='Protected');
pick('1');check(by('run').textContent==='Match 1 shot'&&by('numbers').value==='');
by('numbers').value='4';by('live').checked=true;by('run').onclick();check(phase==='ready'&&by('pickRows').open);
by('numbers').value='';by('all').onclick();check(by('run').disabled);
by('all').onclick();check(by('run').textContent==='Match 12 shots');
by('run').onclick();check(phase==='busy'&&targets.length===12);by('addShots').onclick();by('restore').onclick();
check(phase==='busy');for(let i=0;i<12;i++)tick();
check(phase==='done'&&index===12&&liveList().length===12&&rows.filter(r=>r.state==='Protected').length===3);
check(by('shots').innerHTML.includes('>Copied</span>'));jump(1);jump(1);check(by('count').textContent.includes('11 unvisited'));
by('unvisited').onclick();check(cursor===3);
for(let j=0;j<10;j++)by('unvisited').onclick();
check(cursor===0&&by('unvisited').disabled&&by('count').textContent.includes('All visited'));
by('unvisited').onclick();check(cursor===0);by('restore').onclick();
check(phase==='restoring'&&by('reset').disabled&&by('scene').disabled&&!by('stop').hidden);
tick();tick();tick();by('stop').onclick();
check(phase==='pausedRestore'&&index===4&&liveList().length===8&&!by('restore').hidden&&by('message').textContent.includes('continue'));
check(by('count').textContent.includes('4 restored')&&by('count').textContent.includes('8 to review'));
by('restore').onclick();check(targets.length===8);for(let i=1;i<8;i++)tick();
check(phase==='restored'&&rows.filter(r=>r.state==='Restored').length===12&&rows.every(r=>!r.visited));
by('scene').selectedIndex=2;by('scene').onchange();queue();
check(by('scope').textContent.includes('Ungrouped')&&rows.every(r=>r.track==='V1'));
by('reset').onclick();by('addHero').onclick();by('whole').checked=true;by('addShots').onclick();
check(whole&&rows.some(r=>r.track==='V2')&&rows.length===14&&selectedRows()===12);
// The picker can include additional rows without replacing the selection.
by('reset').onclick();by('scene').selectedIndex=0;queue();
check(!by('pickRows').hidden&&!by('pickRows').open);
by('pickRows').open=true;
const include=input=>{by('numbers').value=input;by('include').onclick()};
const selectedNames=()=>rows.filter(r=>r.state==='Ready').map(r=>r.name).join(',');
const startSelection=selectedNames();
pick('1,3,3');check(selectedNames()==='Arrival,Platform');
include('1,2, 3, 3-5,5,5');
check(selectedNames()==='Arrival,Platform,Departure'&&by('message').textContent.includes('1 added'));
check(by('message').textContent.includes('Skipped 2 protected'));
include('1,1,3');check(by('message').textContent.includes('Already selected')&&selectedRows()===3);
const unchanged=states();
for(const bad of ['','1,','0','7','1-999999999','2,4','3-2','1, a','1,,2']){
 include(bad);check(states()===unchanged&&by('message').className==='error');
}
by('numbers').value='6';by('live').checked=true;by('whole').checked=true;
let refusedHide=false;by('choose').onclick({preventDefault:()=>refusedHide=true});check(refusedHide);
by('pickRows').open=false;by('addShots').onclick();
check(!by('live').checked&&!whole&&states()===unchanged&&by('numbers').value==='6'&&by('pickRows').open);
by('live').checked=true;by('run').onclick();check(phase==='ready'&&states()===unchanged&&by('message').textContent.includes('Include'));
by('numbers').value='';by('addShots').onclick();
check(whole&&rows.length===15&&!by('live').checked&&selectedNames()==='Arrival,Platform,Departure');
check(by('message').textContent.includes('8 new exclusions'));
by('live').checked=true;include('1,4-7');check(!by('live').checked&&selectedRows()===5&&by('numbers').value==='');
const saved=states();by('addShots').onclick();check(states()===saved&&by('message').textContent.includes('0 newly selected'));
// Remove and reintroduce a selected target. It must return excluded.
const expanded=currentScene().shots.concat(otherShots),withoutArrival=expanded.filter(x=>x[0]!=='Arrival');
fillQueue(withoutArrival);check(selectedRows()===4);
fillQueue(expanded.concat(expanded));check(rows.length===15&&rows[1].state==='Excluded'&&selectedRows()===4);
include('2');check(states()===saved);
by('live').checked=true;by('run').onclick();for(let i=0;i<5;i++)tick();
check(phase==='done'&&liveList().length===5&&by('pickRows').hidden);
by('unvisited').onclick();check(cursor===0);
by('restore').onclick();for(let i=1;i<5;i++)tick();check(rows.filter(r=>r.state==='Restored').length===5&&rows[4].state==='Protected');
// Fresh queues resume their normal scope, without a leftover selection filter.
by('reset').onclick();queue();check(selectedNames()===startSelection&&!onlyMode);
by('whole').checked=true;by('addShots').onclick();check(selectedRows()===12);
by('addShots').onclick();check(selectedRows()===12&&by('message').textContent.includes('0 newly selected'));
// Even without a numbered selection, returning targets need positive confirmation.
fillQueue(withoutArrival);fillQueue(expanded);check(!onlyMode&&rows[1].state==='Excluded');
by('all').onclick();check(onlyMode&&selectedRows()===0);
by('all').onclick();check(!onlyMode&&selectedRows()===12);
// A changed sample at the same timeline midpoint requires fresh opt-in.
const changedSample=expanded.map(s=>s[0]==='Platform'?[...s.slice(0,4),'01:00:14:20']:s);
fillQueue(changedSample);check(rows[3].sample==='01:00:14:20'&&rows[3].state==='Excluded'&&selectedRows()===11);
fillQueue(changedSample);check(rows[3].state==='Excluded'&&rows[4].state==='Protected');
check(rowHTML(3).includes('Sample moved'));toggle(3);check(!rowHTML(3).includes('Sample moved'));toggle(3);check(rowHTML(3).includes('Your choice'));
include('4,5');check(selectedRows()===12&&rows[4].sample===null&&rows[4].state==='Protected');
// Number validation scales with the actual queue rather than a fixed item count.
const bulk=Array.from({length:1024},(_,i)=>['Extra '+i,'V1',String(i).padStart(4,'0')]);
fillQueue(bulk);pick('1-1000, 200-800, 1000');include('1001-1024');
check(selectedRows()===1024&&by('run').textContent==='Match 1024 shots');
// Fixed-node practice never moves an effect to an empty or different slot.
by('reset').onclick();check(by('nodeChoice').hidden);
by('scene').selectedIndex=3;by('scene').onchange();queue();
check(!by('nodeChoice').hidden&&slot()===1&&queuedSlot===1&&selectedRows()===4&&rows.length===7);
check(rowHTML(0).includes('Node 01')&&rowHTML(2).includes('Needs HeroMatch')&&rowHTML(3).includes('Needs HeroMatch')&&rowHTML(5).includes('Effect on 02'));
check(by('nodeNote').textContent.includes('02 and 03 stay unchanged'));
const node=n=>{by('targetNode').selectedIndex=n-1;by('targetNode').onchange()};
const originalStates=states();by('live').checked=true;node(3);
check(!by('live').checked&&by('run').disabled&&states()===originalStates);
by('live').checked=true;by('run').onclick();check(phase==='ready'&&by('message').textContent.includes('Add Shots'));
by('addShots').onclick();check(queuedSlot===3&&selectedRows()===0&&rows.every(r=>r.state==='Protected'));
node(2);by('addShots').onclick();check(rows[5].state==='Excluded'&&selectedRows()===0);
toggle(5);check(selectedRows()===1&&rowHTML(5).includes('Node 02'));
by('reset').onclick();queue();check(slot()===1);
by('whole').checked=true;by('addShots').onclick();check(selectedRows()===12);
by('live').checked=true;by('run').onclick();check(phase==='busy'&&by('nodeChoice').hidden&&by('targetNode').disabled);
for(let i=0;i<12;i++)tick();
check(phase==='done'&&liveList().length===12&&rows.filter(r=>r.state==='Protected').length===4);
by('restore').onclick();for(let i=1;i<12;i++)tick();
check(phase==='restored'&&rows.filter(r=>r.state==='Restored').length===12);
by('scene').selectedIndex=0;by('scene').onchange();queue();check(by('nodeChoice').hidden&&slot()===0&&selectedRows()===4);
'PASS preview selection, live confirmation, stop, restore, group change and reset'
"""
subprocess.run(["/usr/bin/osascript","-l","JavaScript","-"],input=before+src+after,text=True,check=True)
print("PASS preview hero, queue expansion, ranges, 12-shot review and complete-frame gating")
print("PASS preview numbered Include, pending edits, return exclusions and large selections")
print("PASS preview visible samples, covered rows and changed coverage")
print("PASS preview recovery pause and resume on twelve targets")
print("PASS preview fixed-node selection, protection, stale dropdown, 12 shots and restore")
