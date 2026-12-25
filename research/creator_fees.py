"""What teams would earn here compared with pump.fun's creator fee, on the coins that held up.
Pump.fun rates after graduation, by market cap in SOL, from https://pump.fun/docs/fees (updated 7 December 2026)."""
from replay import load
from price_check import hourly,bucket
TIERS=[(420,.30),(1470,.95),(2460,.90),(3440,.85),(4420,.80),(9820,.75),(14740,.70),(19650,.65),(24560,.60),(29470,.55),
 (34380,.50),(39300,.45),(44210,.40),(49120,.35),(54030,.30),(58940,.275),(63860,.25),(68770,.225),(73681,.20),(78590,.175),
 (83500,.15),(88400,.125),(93330,.10),(98240,.075),(float("inf"),.05)]
def rate(cap): return next(r for top,r in TIERS if cap<top)
def coin(x,hold=7):
    """(share of our team fee paid, by volume; volume; pump.fun creator fee in % x volume)"""
    paid=vol=pump=0
    for h in range((x["ND"]-18)*24):
        v,p=x["v"][h],x["px"][h]
        if v<=0: continue
        rs=[bucket(x["med"][h//24+s:],p,3) for s in(1,hold)]
        if None in rs: continue
        paid+=v*sum(rs)/2; vol+=v; pump+=v*rate(p*1e9)
    return paid,vol,pump
if __name__=="__main__":
    A,_=load("surviving_coins.jsonl","prices_surviving.json"); hourly("surviving_coins.jsonl","prices_surviving.json",A)
    held=[t for t in A if t["cr"] is None]
    # prices are in SOL and every pump.fun coin has 1 billion tokens
    z=[c for c in map(coin,held) if c[1]>0]; P,V,U=map(sum,zip(*z)); s=sorted(u/v for _,v,u in z)
    print(f"{len(z)} coins that held up. Pump.fun creator fee: {U/V:.2f}% of volume pooled, {s[len(s)//2]:.2f}% for the median coin")
    for team in(.8,.9,1.0,1.1,1.2):
        print(f"   team fee {team:.2f}%: pays {team*P/V:.2f}% of volume pooled; the team earns more here on {sum(team*p>u for p,_,u in z)} of {len(z)} coins")
