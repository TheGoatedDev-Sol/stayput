"""Backtest of price-check designs on the same coins. Hourly data, so 24 readings a day instead of 288."""
import json,statistics as st
from replay import load
W="So11111111111111111111111111111111111111112"
def hourly(meta,pr,T):
    P=json.load(open(pr));t={s["mint"]:s["t"] for s in map(json.loads,open(meta))}
    for x in T:
        c=P[x["m"]];h0=min(t[x["m"]]//3600*3600,int(c[0][0]));H={}
        for r in c:H.setdefault(int(r[0])//3600*3600,r)
        px=[];v=[];p=c[0][1]
        for h in range(x["ND"]*24):
            r=H.get(h0+h*3600)
            if r: px.append(sum(r[1:5])/4);v.append(r[5]);p=r[4]
            else: px.append(p);v.append(0)
        x["px"]=px;x["v"]=v;x["med"]=[sorted(px[d*24:d*24+24])[12] for d in range(x["ND"])]
def bucket(prices,mark,comeback,n=5,k=.5):
    s=g=0
    for p in prices:
        if p>=k*mark:
            if s==0 or g>=comeback-1: return True
            g+=1
        else:
            s+=1;g=0
            if s>=n: return False
    return None
def sim(x,day,mark,comeback,hold=7):
    D=x["med"] if day=="median" else x["tw"];a=b=0
    for d in range(x["ND"]-18):
        parts=[(x["V"][d],x["vw"][d])] if mark=="day" else [(x["v"][h],x["px"][h]) for h in range(d*24,d*24+24) if x["v"][h]>0]
        for f,m in parts:
            for st_ in(1,hold):
                r=bucket(D[d+st_:],m,comeback)
                if r is None: continue
                if r:a+=f*.004
                else:b+=f*.004
    return a,b
if __name__=="__main__":
    R,_=load("random_coins.jsonl","prices_random.json");A,_=load("surviving_coins.jsonl","prices_surviving.json")
    hourly("random_coins.jsonl","prices_random.json",R);hourly("surviving_coins.jsonl","prices_surviving.json",A)
    G=[("held up",[t for t in A if t["cr"] is None]),("crashed",[t for t in A if t["cr"] is not None]),("random",R)]
    print(f"{'day price':10}{'mark':14}{'good days after a strike':26}"+"".join(f"{n+' '+str(len(g)):>14}" for n,g in G))
    for day in("mean","median"):
        for mark in("day","per fee"):
            for cb in(1,2,3):
                o=[]
                for _,g in G:
                    z=[sim(t,day,mark,cb) for t in g];o.append(sum(x for x,_ in z)/sum(map(sum,z)))
                print(f"{day:10}{mark:14}{cb:<26}"+"".join(f"{x:>14.0%}" for x in o))
    held=G[0][1];z=[sim(t,"median","per fee",3) for t in held]
    print("chosen design: held-up teams earning less than a 0.30% creator fee:",sum((a+b)*.375>a for a,b in z),"of",len(z))
