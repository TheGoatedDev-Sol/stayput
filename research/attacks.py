"""Attacks on the price check, using a constant-product pool. Dollar figures are illustrative."""
from math import sqrt
FEE=.015; TEAM=.01
S0,L0=50_000.,500e6           # opening SOL (in $) and tokens in the pool; the other 500M are held
OPEN=S0/L0; K=S0*L0
sol=lambda p:sqrt(K*p); tok=lambda p:sqrt(K/p)

def wash(q):
    """Same-day average mark. Real volume 1 at price 1, then a crash to q. The team wash-trades W at q
    to drag the day's average mark down until q is 50% of it. Returns (W, profit) per $1 of real volume."""
    W=max(0,(1-2*q)/q); return W, TEAM*(1+W)-FEE*W

def spike(q,minutes,rule):
    """Peak price (x mark) a spike must reach for a crashed coin at q to pass, or None if it can't."""
    f=minutes/1440
    if rule=="mean": return q+(.5-q)/f
    if rule=="median": return .5 if f>=.5 else None

def hold(q_mark,mark,sellers):
    """Hold the price at the line (50% of mark) while `sellers` (share of supply) sell into it,
    then unwind. Returns (capital needed, net cost). Prices are multiples of the opening price."""
    p0=q_mark*mark*OPEN; line=.5*mark*OPEN
    buy=sol(line)-sol(p0); got=tok(p0)-tok(line); extra=sellers*1e9
    paid=(buy+extra*line)*(1+FEE); T=tok(line)+got+extra
    back=(sol(line)-K/T)*(1-FEE)
    return paid,paid-back

if __name__=="__main__":
    print("1. Wash trading to lower a same-day average mark (per $100k of real volume)")
    for q in(.45,.4,.35,.3,.25,.2):
        W,p=wash(q); print(f"   crash to {q:.0%}: wash ${W*1e5:>9,.0f}  team profit ${p*1e5:>7,.0f}  {'ATTACK PAYS' if p>0 else 'loses'}")
    print("2. Short spike on a coin at 10% of its mark (peak needed, capital as multiple of pool SOL, round-trip fee)")
    for m in(5,30,60,180,719,720):
        k=spike(.1,m,"mean"); c=sqrt(k/.1)-1; md=spike(.1,m,"median")
        print(f"   {m:>4} min: mean rule peak {k:7.1f}x mark, capital {c:5.1f}x pool, fees {2*FEE*c:5.1%} of pool | median rule {'passes' if md else 'cannot pass at any price'}")
    print("3. Holding the price at the line for as long as the rule needs (coin peaked at 4x opening, all $7,000 of held fees at stake)")
    for q in(.4,.25,.1):
        for s in(0,.01,.02,.03,.05):
            c,n=hold(q,4,s); print(f"   price at {q:.0%} of mark, {s:.0%} of supply sells into it: capital ${c:>8,.0f}, net cost ${n:>7,.0f}  {'pays' if n<7000 else 'loses'}")
    print("4. Lowest possible price: every handed-out token sold back ->",f"{(L0/(2*L0))**2:.0%} of the opening price")
    print("5. On Meteora: each two-minute slot counts at its lowest recorded price. If a reading in every slot sees the normal")
    print("   price, spikes do nothing (proven). With NO honest reading at all, a cheater needs 360 slots.")
    print("   One trade held across a slot boundary, for about a block, covers two slots, so that is 180 round trips.")
    print("   Cost of faking one day, $7,000 at stake. The team gets 1.00 of every 1.50 in fees back if it wins:")
    n=180
    for q in(.1,.25,.4,.45,.49):
        cap=sol(2*OPEN)-sol(q*4*OPEN); full,net=2*FEE*cap*n,2*(FEE-TEAM)*cap*n
        print(f"   price at {q:.0%} of mark: ${full:>8,.0f} in fees, ${net:>7,.0f} after its own share  {'pays' if net<7000 else 'loses'} (after a strike it needs three days in a row)")
    print("   Cost of failing a healthy coin with one dip per two slots, per day (an honest recorder doesn't stop dips):")
    for q in(.55,.75,1):
        c=2*FEE*(sol(q*4*OPEN)-sol(2*OPEN))*n; print(f"   price at {q:.0%} of mark: ${c:>8,.0f}")
    print("6. Moving the mark. It is the second-highest slot since the last collection, about an hour (30 slots) earlier.")
    up=2*FEE*(sqrt(2.2)-1); down=2*FEE*(1-sqrt(.27))
    print(f"   Raising it so an honest team fails: one 2.2x spike across two slots where no reading contradicts it, {up:.2%} of the pool's SOL per hour")
    for h in(.05,.1,.25): print(f"      a holder due {h:.0%} of payouts profits if that hour's volume is above {(up/h-up*TEAM/FEE)/TEAM:.0f}x the pool")
    print(f"   Lowering it so a dishonest team passes: 29 slots, so 15 dips to 27%, {15*down:.0%} of the pool's SOL per hour, {15*down*(1-TEAM/FEE):.0%} after its own share")
    print(f"      only worth it if that hour's volume is above {15*down*(1-TEAM/FEE)/TEAM:.0f}x the pool")
    print(f"   Recording once a minute: {1440*5000/1e9:.4f} SOL per coin per day in base network fees")
