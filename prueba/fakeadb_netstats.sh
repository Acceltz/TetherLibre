#!/bin/bash
n=$(cat /tmp/fakeadb_n 2>/dev/null || echo 0)
case "$*" in
  *"list packages"*) printf 'package:com.google.android.gms uid:10101\npackage:com.ejemplo.videos uid:10100\npackage:android uid:1000\n';;
  *netstats*) echo $((n+1)) > /tmp/fakeadb_n; k=$((n*1000000))
cat <<X
  ident=[{type=-1, ratType=COMBINED, metered=false, defaultNetwork=false, oemManaged=OEM_NONE, subId=-1, transports={8}}] uid=-1 set=ALL tag=0x0
      st=1767225600 rb=999 rp=1 tb=999 tp=1 op=0
  ident=[{type=0, ratType=-2, subscriberId=oculto..., metered=true, defaultNetwork=true, oemManaged=OEM_NONE, subId=2, transports={0}}] uid=2000 set=DEFAULT tag=0x0
      st=1796170000 rb=$((5000000+k*3)) rp=1 tb=$((1000000+k)) tp=1 op=0
  ident=[{type=0, ratType=-2, subscriberId=oculto..., metered=true, defaultNetwork=true, oemManaged=OEM_NONE, subId=2, transports={0}}] uid=-5 set=DEFAULT tag=0x0
      st=1796170000 rb=$((2000000+k)) rp=1 tb=300000 tp=1 op=0
  ident=[{type=0, ratType=-2, subscriberId=oculto..., metered=true, defaultNetwork=true, oemManaged=OEM_NONE, subId=2, transports={0}}] uid=10100 set=FOREGROUND tag=0x0
      st=1796170000 rb=$((700000+k/2)) rp=1 tb=1000 tp=1 op=0
  ident=[{type=0, ratType=-2, subscriberId=oculto..., metered=true, defaultNetwork=true, oemManaged=OEM_NONE, subId=2, transports={0}}] uid=10100 set=FOREGROUND tag=0xffffff01
      st=1796170000 rb=99999999 rp=1 tb=1000 tp=1 op=0
  ident=[{type=0, ratType=-2, subscriberId=oculto..., metered=true, defaultNetwork=true, oemManaged=OEM_NONE, subId=2, transports={0}}] uid=99910324 set=DEFAULT tag=0x0
      st=1796170000 rb=$((10000+k/4)) rp=1 tb=0 tp=1 op=0
  ident=[{type=1, ratType=COMBINED, wifiNetworkKey="x", metered=false, defaultNetwork=true, oemManaged=OEM_NONE, subId=-1, transports={1}}] uid=10101 set=DEFAULT tag=0x0
      st=1796170000 rb=88888888 rp=1 tb=1000 tp=1 op=0
X
;;
esac
