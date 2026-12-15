# Global SD-WAN with Open-Source ranet — Walkthrough

A complete, controller-less SD-WAN built from three open-source parts:
**ranet** (NickCao/ranet) turns a signed registry file into a full mesh of
IKEv2/IPsec tunnels programmed into strongSwan; **babeld** speaks Babel
(RFC 8966) with the RTT extension (RFC 9616) over those tunnels so every
route's metric *is* its measured latency; and **ranet-lite** joins as a
stub leaf for a remote worker. Six sites on two continents' worth of
simulated geography, two data centres sharing one anycast service prefix,
two diverse transports — and no controller, no SDN orchestrator, no
static routes anywhere.

Everything in this walkthrough was built and measured in a GNS3 lab
(21 nodes). Every output shown is real, captured from the running lab on
2026-12-15. The build is generated: one Python generator
(`gen_configs.py`) emits every node's complete configuration, so the
whole fabric reproduces from source.

---

## 1. The design in one page

### 1.1 Why this works without a controller

Traditional SD-WAN needs a controller because something has to know the
topology, distribute keys, and tell every box which tunnels to build.
ranet removes that job with one idea: **every node holds the same
`registry.json`** — the organisation's Ed25519 public key, every node's
name, and every node's underlay endpoints. From that single file, each
node independently derives *the same* full mesh:

- For every pair of endpoints it builds an IKEv2 connection in
  strongSwan (pubkey auth with the org key; your identity is an ASN.1 DN
  built from org + node name + endpoint serial).
- For every connection it computes a deterministic XFRM interface ID —
  the first 4 bytes of
  `SHA-256("ranet-xfrm-if-id-v1" ‖ local identity ‖ remote identity)` —
  so the tunnel lands on a named kernel interface (`xfrm<id>`) that a
  routing daemon can speak over. The ID is local to each node; it never
  crosses the wire.

Routing is then a real routing protocol, not controller programming:
Babel runs over the tunnel interfaces, and because Babel's metric here
is the RTT extension's smoothed latency, "which DC is nearer" and "which
transport is healthier" are *measured continuously*, not configured.

### 1.2 Sites and addressing

| Site | Edge | LAN | Notes |
|---|---|---|---|
| DC1 Virginia | `dc1-edge` | 10.1.0.0/24 | app server 10.1.0.10 |
| DC2 Frankfurt | `dc2-edge` | 10.2.0.0/24 | app server 10.2.0.10 |
| Oregon | `oregon-edge` | 10.11.0.0/24 | host 10.11.0.10 |
| São Paulo | `saopaulo-edge` | 10.12.0.0/24 | host 10.12.0.10 |
| Singapore | `singapore-edge` | 10.13.0.0/24 | host 10.13.0.10 |
| Sydney | `sydney-edge` | 10.14.0.0/24 | host 10.14.0.10 |
| Remote worker | `rw-lite` | originates 10.66.0.5/32 | ranet-lite leaf |

Underlay (documentation prefixes, TEST-NET): WAN-A "Internet"
198.51.100.0/24, WAN-B "MPLS" 203.0.113.0/24. Every edge registers both
endpoints on UDP port **13000**, so ranet builds the mesh **twice** —
with two IPv4 endpoints per node, every node pair gets 4 IKE
connections (A↔A, A↔B, B↔A, B↔B). Losing a whole transport still leaves
a full mesh.

Edge loopbacks are 10.255.0.0/24 (dc1 .1, dc2 .2, spokes .11–.14).

### 1.3 The anycast service prefix

Both DC edges originate **10.100.0.0/24** into Babel. The application
VIP **10.100.0.10** is held by *both* app servers (each on its own LAN).
Nothing anywhere declares a primary or a backup DC: a spoke's route to
10.100.0.0/24 is whichever copy Babel's RTT metric currently prefers.
Geography decides — and §5 shows it deciding, failing over, and changing
its mind when the latency changes.

### 1.4 Simulated geography

`tc netem` on each edge's WAN interfaces injects per-peer one-way delay
(u32 filter on destination IP → per-peer HTB class → netem qdisc).
WAN-B carries the same matrix +3 ms, so WAN-A is normally preferred.

| Pair | ms | Pair | ms |
|---|---|---|---|
| DC1–DC2 | 40 | DC2–Oregon | 38 |
| DC1–Oregon | 18 | DC2–SãoPaulo | 92 |
| DC1–SãoPaulo | 55 | DC2–Singapore | 42 |
| DC1–Singapore | 48 | DC2–Sydney | 105 |
| DC1–Sydney | 78 | DC–leaf | ~50 |

Measured underlay RTTs in the finished lab matched this matrix ×2
within a few ms on every pair we sampled (e.g. Oregon→DC1 38.7 ms,
Oregon→DC2 79.0 ms; Singapore→DC1 99.3, →DC2 86.6).

Expected baseline preference: Oregon, São Paulo, Sydney → DC1;
Singapore → DC2 (42 < 48 ms). §4 verifies exactly that.

---

## 2. The golden image

One Debian 13 (trixie) QEMU image, cloned for every node:

- **strongSwan 6.2.x built from source** — Debian 13's packaged
  strongSwan is below ranet's ≥ 6.2.0 floor. Built with the VICI plugin
  (ranet drives charon over the VICI socket).
- **ranet** (Rust) and **ranet-lite** (Go) built from source,
  `/usr/local/bin`.
- **babeld 1.13.1** (the reference Babel implementation) — see §7.2 for
  why the edges run babeld and not BIRD.
- iperf3, curl, tcpdump, iproute2 for verification.

Nothing site-specific is baked in. Per-node identity is applied by the
generated setup script for that node (next section).

---

## 3. Configuration, file by file

`gen_configs.py` emits, per node, a setup script that writes every file
below. We walk dc1-edge's set; the other edges differ only in names,
addresses and the delay matrix.

### 3.1 `registry.json` — the whole topology in one file

```json
[ { "public_key": "-----BEGIN PUBLIC KEY-----\nMCowBQYDK2VwAyEA…\n-----END PUBLIC KEY-----",
    "organization": "tth-sdwan",
    "nodes": [
      { "common_name": "dc1-edge",
        "endpoints": [
          { "serial_number": "0", "address_family": "ip4",
            "address": "198.51.100.11", "port": 13000 },
          { "serial_number": "1", "address_family": "ip4",
            "address": "203.0.113.11", "port": 13000 } ] },
      … dc2-edge, oregon-edge, saopaulo-edge, singapore-edge,
        sydney-edge, rw-lite …
    ] } ]
```

Key points:

- The trust unit is the **organisation**, not the node: one Ed25519
  keypair per org. Every node holds the *same* private key
  (`/etc/ranet/key.pem`, PKCS8 PEM, mode 0600) and proves membership by
  signing; the IKE identity DN (org, common_name, serial) says which
  node/endpoint it claims to be.
- Adding a site = adding its endpoints here and re-running `ranet up`
  everywhere. Removing one = deleting it; its tunnels die with its
  registry entry.
- The copy published with this walkthrough uses a **synthetic** key.
  The real org private key never leaves the lab nodes.

### 3.2 `/etc/ranet/config.json` — who am I

```json
{ "organization": "tth-sdwan",
  "common_name": "dc1-edge",
  "endpoints": [
    { "serial_number": "0", "address_family": "ip4",
      "address": "198.51.100.11", "port": 13000,
      "updown": null, "fwmark": null },
    { "serial_number": "1", "address_family": "ip4",
      "address": "203.0.113.11", "port": 13000,
      "updown": null, "fwmark": null } ],
  "experimental": { "iptfs": false, "trap": false } }
```

This node's own view: which registry entry is me, and which of my
addresses are endpoints. `ranet -c /etc/ranet/config.json
-r /etc/ranet/registry.json -k /etc/ranet/key.pem up` renders the cross
product (my endpoints × every peer's endpoints, same address family)
into strongSwan connections and loads them via VICI. Each connection:
IKEv2, pubkey auth, **forced UDP encapsulation**, traffic selectors
0.0.0.0/0 + ::/0 both ways (route-based, not policy-based), DPD 10 s
with restart action, replay window 4096. `ranet up` is a reconciler —
it loads, initiates, and exits; `ranet.service` is a oneshot that runs
it at boot.

### 3.3 `/etc/strongswan.d/zz-ranet.conf` — the file that cost us a day

```conf
# ranet uses IKE port 13000 on every endpoint. Run charon in
# single-socket NAT-T mode: port = 0 disables the separate plain
# IKE socket, so the only charon socket is the NAT-T socket on
# 13000 - and that is the socket charon registers UDP_ENCAP on.
# … (full explanation in §7.1)
charon {
    port = 0
    port_nat_t = 13000
}
```

Default strongSwan listens for IKE on 500 and NAT-T on 4500. This demo
standardises on 13000, and the naive port of that setting
(`port = 13000, port_nat_t = 13001`) silently breaks ESP in one
direction per tunnel — the single most instructive bug in the build.
The fix is to run charon with **one** socket: `port = 0` disables the
plain IKE socket, IKE itself lands on the NAT-T port (13000, matching
the registry), and that socket is the one with UDP encapsulation
registered, so ESP-in-UDP decapsulates in both directions. Full
diagnosis in §7.1.

### 3.4 Interface addressing — systemd-networkd

Per-MAC `.network` files (MACs are assigned deterministically per node
so the files are stable across clones):

```ini
# 10-wana.network / 11-wanb.network — same shape, WAN-B address
[Match]
MACAddress=0c:c8:7f:d5:00:00
[Network]
Address=198.51.100.11/24
IPv6AcceptRA=false
[Link]
RequiredForOnline=no

# 12-lan.network (dc1-edge)
[Match]
MACAddress=0c:c8:7f:d5:00:02
[Network]
Address=10.1.0.1/24
Address=10.100.0.1/24
IPv6AcceptRA=false
[Link]
RequiredForOnline=no

# 99-lo.network
[Match]
Name=lo
[Network]
Address=10.255.0.1/32
```

The second address on the DC edges' LAN file matters: holding
`10.100.0.1/24` makes 10.100.0.0/24 a **connected** route on the DC
edge — and connected is what babeld will redistribute (§3.6). The app
server itself holds the VIP:

```ini
# dc1-srv 99-lo.network
[Network]
Address=10.100.0.10/32
```

plus its LAN address 10.1.0.10/24, and serves a page naming its DC with
a tiny `python3 -m http.server` unit (`appserver.service`). That page
is the demo's ground truth: one `curl http://10.100.0.10/` tells you
which DC actually served you.

### 3.5 `ranet-ifaces.sh` — pre-creating the tunnel interfaces

```bash
#!/bin/bash
# Create this node's ranet XFRM interfaces (deterministic if_ids,
# computed with ranet's own algorithm) and flag them multicast so
# the Babel daemon (babeld) will run on them. Idempotent.
ip link add xfrm14021416 type xfrm if_id 14021416 2>/dev/null
ip link set xfrm14021416 up multicast on
… one pair of lines per tunnel (24 per edge: 5 peers × 4 endpoint
  pairs + 4 toward the leaf) …
```

The generator re-implements ranet's interface-ID algorithm (verified
against the ranet source) so the interfaces exist — named, up, and
multicast-flagged — before charon and babeld start
(`ranet-ifaces.service`, ordered before both). The multicast flag is
not decoration: Babel's hellos are multicast, and an XFRM interface
without it will not carry them.

### 3.6 `/etc/babeld.conf` — routing over the tunnels

```conf
# one line per tunnel interface (24 on dc1-edge)
interface xfrm14021416 type tunnel v4-via-v6 true rtt-min 10 rtt-max 250 max-rtt-penalty 512 hello-interval 4
…

redistribute ip 10.1.0.0/24 allow
redistribute ip 10.255.0.1/32 local allow
redistribute ip 10.100.0.0/24 allow  # shared application prefix (anycast)
redistribute local deny
redistribute deny
```

Line by line:

- `type tunnel` + `v4-via-v6 true`: the tunnels carry no IPv4 address;
  IPv4 prefixes are announced with IPv6 link-local next hops (RFC 9229).
- `rtt-min 10 rtt-max 250 max-rtt-penalty 512`: the RTT extension turns
  measured latency into cost — the penalty grows linearly between
  10 ms and 250 ms of smoothed RTT and caps at 512. Below 10 ms a
  neighbour costs the base 96; a 200 ms path costs ~96 + 400.
- `hello-interval 4` → updates every 16 s (babeld's 4× default).
- Origination is an explicit allow-list: the site LAN, the loopback
  /32, and — at the DCs only — the shared service prefix. Then the two
  lines that once deadlocked the whole mesh (§7.3):
  `redistribute local deny` **before** the final `redistribute deny`.
  babeld's default behaviour redistributes *all* local addresses —
  including the WAN underlay addresses — and announcing those as /32s
  poisons XFRM policy generation on every peer. The explicit guard is
  load-bearing, not tidiness.

### 3.7 `tc-shape.sh` — simulated geography

```bash
shape() {
  IFACE=$1; MATRIX=$2
  tc qdisc del dev $IFACE root 2>/dev/null
  tc qdisc add dev $IFACE root handle 1: htb default 99
  tc class add dev $IFACE parent 1: classid 1:99 htb rate 1000mbit
  tc qdisc add dev $IFACE parent 1:99 handle 99: netem delay 1ms
  i=10
  for pair in $MATRIX; do
    DST=${pair%%:*}; DLY=${pair##*:}
    tc class add dev $IFACE parent 1: classid 1:$i htb rate 1000mbit
    tc qdisc add dev $IFACE parent 1:$i handle $i: netem delay ${DLY}ms
    tc filter add dev $IFACE protocol ip parent 1:0 prio $i u32 \
        match ip dst $DST/32 flowid 1:$i
    i=$((i+1))
  done
}
# oregon-edge's matrices:
shape $IF_A "198.51.100.11:18 198.51.100.12:38 198.51.100.14:65 198.51.100.15:85 198.51.100.16:95 198.51.100.17:50"
shape $IF_B "203.0.113.11:21 203.0.113.12:41 203.0.113.14:68 203.0.113.15:88 203.0.113.16:98 203.0.113.17:53"
```

One HTB class + netem child per peer, a u32 filter steering by
destination IP. Runs at boot from `tc-shape.service`. Note the class
indices are positional (dc1 is always class 10 on every edge) — §5's
T3 test reaches in and changes exactly that class's delay.

### 3.8 The leaf: `rw-lite`

`/etc/ranet-lite/config.yaml`:

```yaml
organization: tth-sdwan
common_name: rw-lite
port: 13000
endpoints:
  - serial_number: "0"
    address_family: ip4
private_key: /etc/ranet-lite/key.pem
registry: /etc/ranet-lite/registry.json
originate:
  - "10.66.0.5/32"
tun: ranet0
peers:
  - common_name: dc1-edge
  - common_name: dc2-edge
babel:
  hello_interval: 4s
  update_interval: 16s
```

ranet-lite is a *different kind* of node: a self-contained IKEv2
initiator with userspace ESP and an embedded Babel speaker — no
charon, no kernel XFRM (see §7.5). It dials the two DCs (whose ranet
connections act as responders), announces only its own /32, and never
re-advertises anything it learns — a true stub. It creates a TUN
device (`ranet0`) but, by upstream design, **never manages the TUN's
address or routes**; a companion helper does that:

```ini
# ranet-lite.service (excerpt)
[Service]
ExecStart=/usr/local/bin/ranet-lite -config /etc/ranet-lite/config.yaml
ExecStartPost=/usr/local/bin/ranet-lite-net.sh
```

```bash
# ranet-lite-net.sh
for i in $(seq 1 30); do ip link show ranet0 >/dev/null 2>&1 && break; sleep 1; done
ip addr add 10.66.0.5/32 dev ranet0 2>/dev/null
ip link set ranet0 up
ip route add 10.0.0.0/8 dev ranet0 2>/dev/null
```

strongSwan is **disabled** on the leaf — §7.5 explains why it must be.

---

## 4. Baseline verification (the finished fabric)

Final verification pass over the running lab, 2026-12-15. Every edge:

- **IKE:** 20 ESTABLISHED SAs per spoke edge (5 peers × 4 endpoint
  pairs), 21 per DC edge (the leaf's connections included).
- **Babel neighbours:** every tunnel neighbour at `reach ffff`,
  `rxcost 96`, **`txcost 96`** — the two-way cost is symmetric and
  minimal; the RTT column carries the geography (dc1 sees 37–299 ms
  across its tunnels, matching the delay matrix).
- **Routes:** 11–12 `proto babel` routes per edge, **zero
  `unreachable`** — every site LAN, every loopback, the leaf, and the
  service prefix, all installed as usable routes with IPv6 link-local
  next hops on the right XFRM interfaces.

The service check from every spoke **host** (not just the edges):

```text
oregon-host:    ping 10.100.0.10  4/4, 0% loss — curl: DC1 Virginia
saopaulo-host:  ping 10.100.0.10  4/4, 0% loss — curl: DC1 Virginia
singapore-host: ping 10.100.0.10  4/4, 0% loss — curl: DC2 Frankfurt
sydney-host:    ping 10.100.0.10  4/4, 0% loss — curl: DC1 Virginia
```

Near-DC preference is exactly the design's: Oregon, São Paulo and
Sydney are served by Virginia; Singapore by Frankfurt. A spoke edge's
own route tells the same story, e.g. Singapore:

```text
10.100.0.0/24 via inet6 fe80::dcfb:aaba:2256:1f3 dev xfrm3972589883 proto babel onlink
# (the same next hop as its 10.2.0.0/24 route — DC2)
```

And the leaf, both directions:

```text
# on rw-lite (ranet-lite's own log):
babel route installed  route=10.100.0.0/24 peer=tth-sdwan/dc2-edge/0@0 metric=96
babel route installed  route=10.1.0.0/24  peer=tth-sdwan/dc1-edge/0@0 metric=96
ping 10.100.0.10: 4/4 — curl: DC2 Frankfurt
# on every edge:
10.66.0.5 via inet6 fe80::… dev xfrm… proto babel onlink
ping 10.66.0.5: 0% packet loss (RTT 55–215 ms by geography)
```

---

## 5. Failover proofs

All three tests ran against the live baseline with continuous,
timestamped measurement on Oregon (1 s ICMP to the VIP + a curl every
5 s recording *which DC answered*).

### T1 — DC1 edge failure

`dc1-edge` stopped at 14:51:29 UTC.

- Oregon's curls answer **DC1 Virginia** until 14:51:31, then fail.
- First **DC2 Frankfurt** answer at 14:52:59 — **≈90 s** from node stop
  to service restored on the surviving DC.
- Continuous ping over the window: **87 lost** of 330 (all inside the
  window); post-convergence RTT ~80 ms via DC2.
- Mid-outage Babel state on Oregon is exactly right: `10.1.0.0/24`
  and `10.255.0.1` withdrawn (unreachable), `10.100.0.0/24` and the
  leaf both re-homed via DC2.
- Restore: dc1 restarted at 14:55:30; its LAN route was back on Oregon
  within ~30 s, and the full baseline (21 SAs at dc1, txcost 96
  everywhere, Oregon's VIP preference back to **DC1 Virginia**) was
  re-verified at 14:57:43.

The ~90 s is Babel's neighbour/route expiry doing its work — hellos
every 4 s, and the dead node's routes age out on the standard timers.
Nobody reconfigures anything; the anycast prefix simply has one
originator left, and it wins by default.

### T2 — Transport loss (Oregon's WAN-A link deleted)

With a proven baseline first (5 consecutive VIP answers), Oregon's
WAN-A link was deleted from the topology at 15:21:04 UTC and restored
at 15:24:49.

- Continuous ping, 420 sent: **409 received (97.4%)**. The *only*
  reply gap in the whole run is **12.3 s** (15:21:03→15:21:15) — the
  cost of the A-transport tunnels dying and Babel re-homing every
  prefix onto the WAN-B tunnels.
- Mid-outage state: Oregon holds exactly 5 Babel neighbours (the
  WAN-B set, all txcost 96) and a **complete** route table; the VIP
  answers throughout via DC1-over-B.
- The restore is **hitless** at ping granularity: no reply gap at all
  when the link returns and the A tunnels re-form.

### T3 — Latency shift, no failure

Oregon→DC1 one-way delay raised 18 ms → 120 ms (`tc qdisc change` on
the dc1 class of both WAN interfaces; the change and its restore are
asserted in the log: `netem 10: … delay 18ms → delay 120ms → delay
18ms`).

- First **DC2** answer **37 s** after the change; Oregon stays on DC2
  for the whole shifted window (its 10.100.0.0/24 next hop is DC2's
  neighbour in the mid-test dump).
- Delay restored at +361 s; first **DC1** answer **89 s** later, as
  the smoothed RTT estimate decays back.
- Continuous ping across the entire test: **660/660, 0% loss.** This
  is the purest SD-WAN property in the demo: nothing failed, nothing
  was reconfigured by hand — the metric moved, so the traffic moved.

---

## 6. Where this maps in ranet3

ranet3 (Yifei Sun's RANet3, forked from ranet + ranet-lite) is the
successor toolkit: a single mesh stack with **userspace IPsec**
everywhere, latency-aware Babel routing, **source-specific routes
(SADR)**, and **segment routing**. The mapping from this demo:

| This demo | ranet3 |
|---|---|
| ranet (Rust reconciler) → charon/VICI → kernel XFRM interfaces | Userspace ESP data plane in the toolkit itself — the charon layer (and with it, this walkthrough's §7.1 socket trap) disappears |
| ranet-lite leaf (userspace ESP, TUN, embedded Babel) | The leaf design *is* ranet3's ancestor — it began as a fork of ranet-lite; the TUN + SADR model generalises to every node |
| babeld on kernel XFRM interfaces, v4-via-v6 | Embedded Babel with source-specific routing as a first-class citizen (the leaf already does SADR internally here) |
| tc-netem latency matrix + RTT metric | Latency-aware Babel remains the steering mechanism; segment routing adds explicit path pinning for the cases metrics alone can't express |
| registry.json + org key | Same trust bootstrap concept: one signed registry, org key, per-node identities |

The honest summary: this lab is the *kernel-XFRM generation* of the
design, built from the parts that are stable today; ranet3 collapses
the two data planes (kernel for edges, userspace for the leaf) into
one userspace stack and adds SADR/segment routing on top. Everything
operational you learn here — registry hygiene, anycast-by-metric,
seqno discipline (§7.4) — carries over unchanged.

---

## 7. Troubleshooting — every real defect this build hit

This section is the reason the walkthrough exists. Each entry is a
defect that actually happened, with the evidence that convicted it.

### 7.1 ESP arrives but never decapsulates: charon's two sockets

**Symptom.** The full IPsec mesh is ESTABLISHED, Babel neighbours form
on every tunnel (`rxcost 96`, `reach ffff`) and route announcements
flow — yet no route is usable: neighbour `txcost` is pinned at 65535,
pinging a neighbour's link-local across any tunnel loses 100%, and
Babel installs every route as `unreachable`.

**What it looked like.** A routing problem. It was a *socket* problem.

**The mechanism.** strongSwan registers UDP encapsulation
(`UDP_ENCAP`) **only on its NAT-T socket**. With
`port = 13000, port_nat_t = 13001`, charon holds two sockets: a plain
UDP socket on 13000 (IKE) and the encap-registered socket on 13001.
charon installs each CHILD SA pair with opposite port orientations —
one direction's ESP is addressed to the peer's 13000, the other
direction's to its 13001. ESP-in-UDP addressed to **13000 is delivered
to the plain IKE socket's receive queue and silently discarded** — it
never reaches XFRM: no decapsulation, no error counters, nothing in
`xfrm_stat`. ESP addressed to 13001 decapsulates normally.

So *every* tunnel has exactly one live direction and one dead one.
Babel hellos are multicast: they cross on whichever orientation is
live, neighbours form, updates flow, routes are learned — but Babel's
IHU is **unicast**, and the IHU (or its reply) always needs the dead
direction. IHUs never complete → txcost 65535 → every route
infeasible. One-way ESP had been "verified fixed" earlier in the build
by observing multicast updates crossing — a false positive that cost
hours; only a *unicast* test tells the truth here.

**The proof** (three captures, one rig):

1. Synchronised capture on both DC edges: a unicast echo request
   enters dc1's XFRM interface, leaves as ESP-in-UDP
   `198.51.100.11:13001 → 198.51.100.12:13000`, **arrives at dc2's
   NIC**, and is never decapsulated (dc2's inner capture: nothing;
   error counters: zero — the packet died in the socket, below XFRM).
2. A netns rig replicating the receiver's socket layout (plain socket
   on 13000 + encap socket on 13001, identical SAs): the plain
   socket's log shows the ESP datagrams themselves landing in it —
   SPI headers in cleartext (`first4 00001001`), pings 100% lost.
3. Same rig, ESP addressed to 13001: pings pass. Same rig, receiver
   holding **only** an encap socket on 13000: pings pass.

**The cure.** Run charon in single-socket NAT-T mode (§3.3):
`port = 0`, `port_nat_t = 13000`. IKE still lands on 13000 (the
registry port), and the only socket is the encap-registered one, so
ESP decapsulates in both directions. Applied via the generator and
rolled to all six edges (restart strongSwan, re-run `ranet up`):
within one settle cycle every neighbour showed `txcost 96` with real
RTTs and routes installed usable. **Lesson:** with forced UDP
encapsulation, "which port is the ESP addressed to" and "which socket
owns that port" are the same question — and a plain UDP socket on
that port is a silent black hole, not an error.

### 7.2 BIRD formed neighbours but never installed a route

The build originally ran BIRD 2.17 as the Babel speaker (the design's
first choice). In the full mesh, BIRD formed neighbours and exchanged
well-formed updates but installed **zero** routes — everything stuck
infeasible at metric 65535 — while the identical BIRD binary and
config worked in an isolated two-node rig. That symptom had *two*
stacked causes, which is why it resisted single fixes:

1. **§7.1's one-way ESP.** BIRD's IHUs died in the same socket as
   babeld's later did. No unicast → no feasible routes, in any Babel
   implementation. This was the root cause all along.
2. **§7.3's /32 poison**, which independently broke tunnel policy
   generation (below) and blackholed the dc1↔dc2 underlay pair.

After both were understood, the edges were pivoted to **babeld** (the
reference implementation) at the user's decision, keeping the same
metric plan — partly for a second implementation's diagnostics
(babeld's `SIGUSR1` state dumps are superb: neighbour costs, per-source
route feasibility, seqnos, all in the journal), and partly because by
then babeld was the stack with a working proof. BIRD remains in the
generated configs as a documented alternative; nothing about the
design depends on the choice. **Lesson:** when two implementations
show the *same* impossible symptom, stop debugging implementations —
the shared layer underneath (here: ESP delivery) is lying to both.

### 7.3 The /32 poison: `redistribute local deny`

**Symptom.** After babeld first came up, the mesh *deadlocked*:
`XfrmOutBundleGenError` climbing, and the dc1↔dc2 underlay pair —
the two busiest endpoints — blackholed completely on both transports.

**Cause.** babeld redistributes **all local addresses** by default.
Every edge therefore announced its WAN underlay addresses as /32s.
Peers installed those /32s pointing *into the tunnels* — and since
the tunnel endpoints themselves are reached via those very addresses,
XFRM bundle generation for the tunnels ate itself: the route to the
tunnel endpoint led through the tunnel.

**Cure** (generator, verified on all six edges): an explicit guard in
`babeld.conf` —

```conf
redistribute local deny
redistribute deny
```

after the allow-list, and a flush of the installed proto-babel routes
plus a babeld restart to clear the poisoned state. **Lesson:** a
redistribute default is a loaded gun in any overlay: the underlay's
own addresses must never be learnable *through* the overlay.

### 7.4 The seqno trap: fast restarts make a node's routes infeasible

**Symptom.** After the fabric was fully working, the anycast
preference was *wrong* in a peculiar way: every spoke chose DC2 for
10.100.0.0/24 — even Oregon, whose DC1 path measures 38.7 ms RTT
against DC2's 79.0. babeld's route dump showed DC1's copy was
**cheaper at every spoke** (Oregon: metric 188 via DC1 vs 244 via
DC2) yet nowhere installed.

**Cause.** Babel feasibility is tracked per originator as a
(seqno, metric) distance. babeld starts with a fresh seqno when it
has no state file — and a *lower* seqno than peers have recorded
makes every route from that originator infeasible until the recorded
distance expires. dc1's babeld had been restarted repeatedly during
diagnostics (its seqno went 42257 → 22992 across two of our
reboots); each spoke dutifully kept DC1's prefixes at arm's length
and installed DC2's feasible copies instead. Singapore masked the
problem — DC2 is its correct answer anyway.

**Cures, in order of preference.**

1. **Don't churn the originator.** In steady state this never fires;
   it bit us because the diagnostic channel rebooted dc1 a dozen
   times. A full *stop* is actually safe: while the node is down,
   peers expire its source entries, so it returns with a clean slate
   (T1's restore proved this).
2. **Restart babeld on the receivers.** Clearing their source tables
   re-learns the originator's current seqno immediately — this is
   what un-stuck the lab (afterwards all four spokes matched the
   design's preferences).
3. **Persist the seqno** with babeld's `-S state-file` (a drop-in is
   in the generated config). Proven caveat: the file is written on
   graceful exit, so it protects `systemctl restart` and upgrades,
   **not** hard power cuts.

**Lesson:** in Babel, a restart is not a neutral event. Treat a
speaker's seqno like a boot counter that must never go backwards.

### 7.5 ranet-lite: three findings from the leaf

1. **It is not a charon client.** ranet-lite implements IKEv2 itself
   and binds UDP :13000 in-process. First bring-up crash-looped with
   `listen udp4 :13000: bind: address already in use` because charon
   (from the shared golden image) already held the port. On the leaf,
   strongSwan is stopped and disabled; ranet-lite owns the port and
   does userspace ESP to a TUN device — no kernel XFRM at all.
2. **One local endpoint only.** The generated config initially listed
   both of the leaf's registry endpoints; ranet-lite binds one
   wildcard transport *per endpoint*, so the second bind always
   failed with the same error. The leaf is single-homed on WAN-A
   (serial 0) and dials both DCs from there; the registry still
   carries both endpoints.
3. **TUN addressing is your job.** ranet-lite creates the TUN but
   never assigns its address or routes (upstream design). The
   `ExecStartPost` helper in §3.8 assigns 10.66.0.5/32 and the mesh
   route; without it the leaf has tunnels and routes in its SADR
   table but the kernel has no way to hand it a packet.

### 7.6 Smaller lessons worth the ink

- **`libb2`:** babeld's Debian package needs `libb2.so.1` (BLAKE2);
  `dpkg -i` doesn't resolve dependencies, so a hand-staged .deb
  install left babeld dead on all six edges until `libb2-1` was
  staged and installed the same way. Verify a daemon *runs*, not
  just that its package installed.
- **Static routes are not redistributed.** babeld redistributes
  *connected* and *local* routes per its rules; a bare static route
  to the service prefix was silently never announced (proven in an
  A/B rig). That's why the DC edges hold `10.100.0.1/24` as a
  secondary LAN address — the connected form is what makes the
  anycast prefix originate.
- **Multicast is not a data-plane proof.** §7.1's bug let multicast
  Babel traffic cross while unicast died. Every "the tunnel works"
  check in this walkthrough is a unicast check (ping, curl) for a
  reason.
- **`tc` shows u32 matches in hex.** `198.51.100.11` appears in
  `tc filter show` as `match c633640b/ffffffff at 16`. A T3 script
  that grepped for the dotted quad found no class and changed
  nothing — caught because the test asserted the qdisc delay before
  and after. Assert your changes inside the evidence.

---

## 8. Reproduce it / operate it

- **Regenerate everything:** `python3 configs/scripts/gen_configs.py`
  rewrites every node's setup script and the reference configs from
  the design constants (sites, matrix, org). Diff before you deploy —
  the generator is the source of truth.
- **Add a site:** add its endpoints to the registry in the generator,
  regenerate, run the new node's setup script on its console, re-run
  `ranet up` on the existing edges (they pick the new peer up from
  the registry), done. No controller to update because there isn't
  one.
- **Change the geography:** edit the delay matrix in the generator,
  regenerate, re-run `tc-shape.sh` on the affected edges. Babel
  re-measures and traffic migrates on metrics alone (T3).
- **Retire a DC:** stop originating the service prefix there
  (remove the `redistribute … 10.100.0.0/24 allow` line and the LAN
  secondary address) — spokes converge on the remaining originator
  exactly as in T1, minus the failure.
- **Files in the published demo:** `gen_configs.py`, the generated
  node scripts and configs (with a **synthetic** org key substituted),
  the registry, this walkthrough, and the design document. The real
  org private key exists only on the lab nodes.

---

*Lab: GNS3 project `ranet-global-sdwan` (gns3-team VM), 21 nodes.
Build and verification: 2026-12-14/15. All measurements in §§4–5 are
from the evidence captures of the running lab.*
