import json,urllib.request,urllib.error,time,os
rd=lambda f:[json.loads(l) for l in open(f) if l.endswith("}\n")]
FS={"r":("random_coins.jsonl","prices_random.json",60),"s":("surviving_coins.jsonl","prices_surviving.json",73)}
P={k:(json.load(open(v[1])) if os.path.exists(v[1]) else {}) for k,v in FS.items()}
gap=12.0;nx=time.time()+20;n429=0;t0=time.time();i=0
def one(s):
    global nx,n429
    b=min(int(time.time()),s["t"]+41*86400)
    u=f"https://api.geckoterminal.com/api/v2/networks/solana/pools/{s['pool']}/ohlcv/hour?aggregate=1&limit=1000&currency=token&token={s['mint']}&before_timestamp={b}"
    for a in range(5):
        time.sleep(max(0,nx-time.time()));nx=time.time()+gap
        try: return sorted(json.load(urllib.request.urlopen(urllib.request.Request(u,headers={"user-agent":"research-script","accept":"application/json"}),timeout=20))["data"]["attributes"]["ohlcv_list"])
        except urllib.error.HTTPError as e:
            if e.code in(400,404): return []
            if e.code==429:n429+=1;nx=time.time()+20
        except Exception: pass
while True:
    todo={k:[s for s in rd(v[0]) if s["mint"] not in P[k]] if len(P[k])<v[2] else [] for k,v in FS.items()}
    k="r" if (i%3==2 and todo["r"]) or not todo["s"] else "s"
    if not todo[k]: break
    s=todo[k][0];P[k][s["mint"]]=one(s);f=FS[k][1];json.dump(P[k],open(f+".tmp","w"));os.replace(f+".tmp",f);i+=1
print("random",len(P["r"]),"alive",len(P["s"]),"429s",n429,"secs",round(time.time()-t0))
