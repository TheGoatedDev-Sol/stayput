from replay import *
import random
R,s1=load("random_coins.jsonl","prices_random.json");A,s2=load("surviving_coins.jsonl","prices_surviving.json")
print("random",len(R),"crashed",sum(t["cr"] is not None for t in R),s1);print("alive",len(A),s2)
C=[t for t in A if t["cr"] is not None];O=[t for t in A if t["cr"] is None]
print("crashed",len(C),"by crash day",sorted(t["cr"]//24 for t in C),"| held up",len(O),"| recovered later to >=50% among crashed",sum(t["r"]>=.5 for t in C))
def pooled(T,**a):
    z=[sim(t,**a) for t in T];return sum(x for x,_ in z)/sum(map(sum,z))
def mean(T,**a):
    z=[sim(t,**a) for t in T];z=[x/(x+y) for x,y in z if x+y];return sum(z)/len(z)
print("cfg                 held-up pooled/mean  crashed pooled/mean  random pooled")
for h in(3,5,7,10,14):
  for k in(.4,.5,.6):
    a=dict(hold=h,k=k);print(f"hold {h:2} cutoff {k:.0%}   {pooled(O,**a):4.0%}/{mean(O,**a):4.0%}   {pooled(C,**a):4.0%}/{mean(C,**a):4.0%}   {pooled(R,**a):4.0%}")
for n in(1,2,3,5):
    a=dict(hold=7,n=n);print(f"hold 7 strikes {n}   {pooled(O,**a):4.0%}/{mean(O,**a):4.0%}   {pooled(C,**a):4.0%}/{mean(C,**a):4.0%}   {pooled(R,**a):4.0%}")
a=dict(mode="yday");print("vs yesterday",f"{pooled(O,**a):.0%} {pooled(C,**a):.0%} {pooled(R,**a):.0%}")
rg=random.Random(5)
for nm,T in(("held-up",O),("crashed",C)):
    d=sorted(pooled(S,hold=7)-pooled(S,hold=14) for S in([rg.choice(T) for _ in T] for _ in range(1000)));print(nm,"7d minus 14d, 95% range",f"{d[25]:+.0%} to {d[974]:+.0%}")
    for h in(7,14):
        d=sorted(pooled(S,hold=h) for S in([rg.choice(T) for _ in T] for _ in range(1000)));print("  hold",h,f"{d[25]:.0%} to {d[974]:.0%}")
z=[sim(t,hold=7) for t in O];print("held-up teams earning less than 0.30% creator fee at 7d:",sum((x+y)*.375>x for x,y in z),"of",len(z))
z=[sim(t,hold=7) for t in C];print("crashed: same",sum((x+y)*.375>x for x,y in z),"of",len(z))
