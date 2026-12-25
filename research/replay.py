import json,time,sys,statistics as st
W="So11111111111111111111111111111111111111112"
def load(meta,pr):
    P=json.load(open(pr));T=[];sk={"unfetched":0,"error":0,"no trades":0,"not SOL pair":0,"short":0}
    for l in open(meta):
        s=json.loads(l)
        if s["mint"] not in P: sk["unfetched"]+=1;continue
        c=P[s["mint"]]
        if c is None: sk["error"]+=1;continue
        if not c: sk["no trades"]+=1;continue
        if W not in s["quote"]: sk["not SOL pair"]+=1;continue
        h0=min(s["t"]//3600*3600,int(c[0][0]));ND=int(min(time.time()-h0,40*86400)//86400)
        if ND<20: sk["short"]+=1;continue
        H={}
        for x in c: H.setdefault(int(x[0])//3600*3600,x)
        px=[];vo=[];p=c[0][1]
        for h in range(ND*24):
            x=H.get(h0+h*3600)
            if x: m=sum(x[1:5])/4;v=x[5];p=x[4]
            else: m=p;v=0
            px.append(m);vo.append(v)
        tw=[sum(px[d*24:d*24+24])/24 for d in range(ND)];V=[sum(vo[d*24:d*24+24]) for d in range(ND)]
        vw=[sum(a*b for a,b in zip(px[d*24:d*24+24],vo[d*24:d*24+24]))/V[d] if V[d]>0 else tw[d] for d in range(ND)]
        cr=None
        for h in range(len(px)-48):
            if min(px[h+1:h+25])<.2*px[h] and max(px[h+24:h+24*8])<.5*px[h]: cr=h;break
        T.append(dict(m=s["mint"],n=s.get("name"),ND=ND,tw=tw,vw=vw,V=V,cr=cr,r=tw[-1]/vw[0]))
    return T,sk
def sim(t,k=.5,n=5,hold=14,split=.5,mark="vw",mode="mark",first=1):
    a=b=0
    for d in range(t["ND"]-18):
        f=t["V"][d]*.008
        for part,s in((1-split if hold else 1,first),(split if hold else 0,hold)):
            if not part: continue
            ok=any((t["tw"][q]>=t["tw"][q-1]) if mode=="yday" else t["tw"][q]>=k*t[mark][d] for q in range(d+s,min(d+s+n,t["ND"])))
            if ok:a+=f*part
            else:b+=f*part
    return a,b
def line(T,**a):
    z=[sim(t,**a) for t in T];z=[x for x in z if sum(x)>0]
    if not z:return "-"
    return f"{sum(x for x,_ in z)/sum(map(sum,z)):4.0%} of money, median coin {st.median(x/(x+y) for x,y in z):4.0%} (n={len(z)})"
V=[("PROPOSED 50/5d/14d half held",{}),("compare to yesterday",dict(mode="yday")),("no hold-back",dict(hold=0))]+[(f"cutoff {k:.0%}",dict(k=k)) for k in(.3,.4,.6,.7,.8)]+[(f"{n} strikes",dict(n=n)) for n in(1,2,3,4)]+[(f"hold {h}d",dict(hold=h)) for h in(3,7,10)]+[(f"held share {s:.0%}",dict(split=s)) for s in(.25,.75)]+[("time-avg mark",dict(mark="tw"))]
if __name__=="__main__":
    G={}
    for nm,m,p in(("random","random_coins.jsonl","prices_random.json"),("alive","surviving_coins.jsonl","prices_surviving.json")):
        try:T,sk=load(m,p)
        except FileNotFoundError:continue
        C=[t for t in T if t["cr"] is not None];O=[t for t in T if t["cr"] is None]
        print(f"\n## {nm}: {len(T)} coins, crashed {len(C)}, not crashed {len(O)}, skipped {sk}")
        if C:print(" crash hour median",st.median(t["cr"] for t in C),"| within 1h",sum(t["cr"]<=1 for t in C),"| within 24h",sum(t["cr"]<24 for t in C))
        print(" day0 share of volume",f"{sum(t['V'][0] for t in T)/sum(sum(t['V']) for t in T):.0%}","median total vol SOL",round(st.median(sum(t["V"]) for t in T)),"| ended >=50% of day-0 price:",sum(t["r"]>=.5 for t in T))
        for g,X in(("crashed",C),("not crashed",O),("ended >=50%",[t for t in T if t["r"]>=.5])):
            if X:
                print(f" -- {g} ({len(X)})")
                for l,a in V:print(f"   {l:30}{line(X,**a)}")
                h=[sim(t) for t in X];print("   median SOL team/holders",round(st.median(x for x,_ in h),2),round(st.median(y for _,y in h),2),"| pump.fun 0.30% creator pays more than this team share:",sum((x+y)*.3/.8>x for x,y in h),"of",len(h))
