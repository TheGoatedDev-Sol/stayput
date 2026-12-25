"""Replays the output of `examples/random_runs.rs` with a separate, deliberately simple version of the rules:
one entry per second, no running totals. Shares no code with the Rust version. Exits with an error on any difference."""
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
    def __init__(s,open_,root):
        s.open=s.last=open_; s.zero=band(root); s.lastband=s.mark=24; s.today=0; s.sec=bytearray(86400*40); s.past=[]; s.fees=[]; s.platform=0
    def close(s,day):
        while s.today<day:
            t=s.sec[s.today*86400:(s.today+1)*86400]; n=0; b=255
            while b and (n:=n+t.count(b))<43200: b-=1
            s.past.append(b); s.today+=1
    def record(s,now,root):
        now=max(now,s.last); b=max(1,min(255,band(root)-s.zero+24)); low=min(b,s.lastband)
        a,z=max(s.last,now-120)-s.open,now-s.open
        a=max(a,s.today*86400)                                   # a day that was already closed stays closed
        if z>a: s.sec[a:z]=bytes([low])*(z-a)
        s.close(z//86400); s.last=now; s.lastband=b; s.mark=max(s.mark,b)
    def collect(s,amount):
        p=amount//6; s.platform+=p; s.fees.append([s.today,s.mark,amount-p]); s.mark=s.lastband
    def closedays(s,now):
        z=now-s.open; d=z//86400; s.close(d if z%86400>=600 else max(d-1,0))
runs=steps=decisions=0; c=None; settled={}
def expect(got,want,line):
    if got!=want: print(f"DIFFERENT after {steps} steps, run {runs}: {line.strip()[:150]}\n  simple version {got}\n  rust version   {want}"); sys.exit(1)
for line in sys.stdin:
    k,*f=line.split(); steps+=1
    if k=="S": runs+=1; c=Coin(*map(int,f)); settled={}
    elif k=="R": c.record(*map(int,f))
    elif k=="C": now,root,amount=map(int,f); c.record(now,root); c.collect(amount)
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
        expect([c.today,sum(a for *_,a in c.fees)-t-h,t,h,c.platform,c.mark],list(map(int,f)),line)
    elif k=="P": expect(c.past,list(map(int,f)),line)
    elif k=="D": decisions+=1; expect(verdict(int(f[1]),list(map(int,f[2:]))),f[0],line)
if not runs: print("no input"); sys.exit(1)
print(f"same result in {runs} random coins, {steps:,} steps and {decisions:,} decisions")
