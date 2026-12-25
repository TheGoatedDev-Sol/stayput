"""Replays the output of `examples/random_runs.rs` with a separate, deliberately simple version of the rules:
every reading is kept, no running totals. Shares no code with the Rust version. Exits with an error on any difference."""
import sys
def band(root): return (root**16).bit_length()-1                 # 2^band <= root^16 < 2^(band+1)
def verdict(mark,days):
    strikes=run=0
    for d in days:
        if d and mark<=d+8:
            run+=1
            if strikes==0 or run==3: return "team"
        else:
            strikes+=1; run=0
            if strikes==5: return "holders"
    return "pending"
class Coin:
    """Keeps every reading of every slot, and works everything else out from them."""
    def __init__(s,open_,root):
        s.open=open_; s.zero=band(root); s.slots={}; s.now=s.today=0; s.past=[]; s.fees=[]; s.platform=0; s.last=24; s.done=-1; s.when=open_
    def period(s): return sorted((min(r) for x,r in s.slots.items() if x>s.done and (x<s.now or x//720<s.today)),reverse=True)
    def mark(s): p=s.period(); return p[1] if len(p)>1 else s.last   # the second-highest slot
    def due(s,now): return len(s.period())>=30 or now-s.when>=86400
    def close(s,day):
        while s.today<day:
            lows=sorted((min(r) for x,r in s.slots.items() if x//720==s.today),reverse=True)
            s.past.append(lows[359] if len(lows)>=360 else 0); s.today+=1      # the 360th best slot
    def record(s,now,root):
        x=max((now-s.open)//120,s.now,s.today*720); s.now=x; s.close(x//720)
        s.slots.setdefault(x,[]).append(max(1,min(255,band(root)-s.zero+24)))
        for old in [k for k in s.slots if k<=s.done and k//720<s.today]: del s.slots[old]
    def collect(s,now,amount):
        p=amount//6; s.platform+=p; s.last=s.mark(); s.when=max(s.when,now)
        if amount: s.fees.append([s.today,s.last,amount-p])                  # an empty fee has nothing to decide
        s.done=max([s.done]+[x for x in s.slots if x<s.now or x//720<s.today])
    def closedays(s,now):
        z=now-s.open; d=z//86400; s.close(d if z%86400>=600 else max(d-1,0))
runs=steps=decisions=0; c=None; settled={}
def expect(got,want,line):
    if got!=want: print(f"DIFFERENT after {steps} steps, run {runs}: {line.strip()[:150]}\n  simple version {got}\n  rust version   {want}"); sys.exit(1)
for line in sys.stdin:
    k,*f=line.split(); steps+=1
    if k=="S": runs+=1; c=Coin(*map(int,f)); settled={}
    elif k=="R": c.record(*map(int,f))
    elif k=="C": now,root,amount,ok=map(int,f); c.record(now,root); expect(c.due(now),ok==1,line); ok and c.collect(now,amount)
    elif k=="X": c.closedays(int(f[0]))
    elif k=="T":
        d=int(f[0])
        if d>=c.today: expect("-",f[1],line); continue
        done=True; marks={}
        for day,m,a in c.fees:
            if day==d: marks[m]=marks.get(m,0)+a
        for m,a in marks.items():
            for first,x in((1,a//2),(7,a-a//2)):
                v=verdict(m,c.past[d+first:d+first+13]); done&=v!="pending"
                if v!="pending": settled[d,m,first]=(v,x)
        expect(str(int(done)),f[1],line)
    elif k=="=":
        t=sum(x for v,x in settled.values() if v=="team"); h=sum(x for v,x in settled.values() if v=="holders")
        expect([c.today,sum(a for *_,a in c.fees)-t-h,t,h,c.platform,c.mark()],list(map(int,f)),line)
    elif k=="P": expect(c.past,list(map(int,f)),line)
    elif k=="D": decisions+=1; expect(verdict(int(f[1]),list(map(int,f[2:]))),f[0],line)
if not runs: print("no input"); sys.exit(1)
print(f"same result in {runs} random coins, {steps:,} steps and {decisions:,} decisions")
