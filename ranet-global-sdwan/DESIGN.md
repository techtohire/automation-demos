# Global SD-WAN with Open-Source ranet — Design

**Project:** `ranet-global-sdwan` (GNS3 3.0.6, gns3-team VM on mydell1, 192.168.210.100)
**Date:** 2026-12-14
**Stack:** NickCao/ranet (programs strongSwan ≥ 6.2.0) for the full-mesh IPsec overlay,
Babel (RFC 8966 + RTT extension RFC 9616) spoken by **babeld 1.13** for routing over the
mesh, NickCao/ranet-lite as a stub leaf client, ranet3 covered as the successor design in
the walkthrough.

> **Implementation note (2026-12-14):** the original build used BIRD 2.17 as the Babel
> speaker. In the production mesh BIRD formed neighbors and exchanged well-formed updates
> but never installed a single route (learned prefixes stuck infeasible at metric 65535),
> while the identical binary + config worked in an isolated two-node rig. After the
> charon one-way-ESP bug was found and fixed, the defect persisted through synchronized
> restarts and reconfigures, so — by the user's decision — the edges were pivoted to
> babeld, the reference Babel implementation, with the same metric plan. BIRD remains in
> the walkthrough as a documented troubleshooting case. Full trail: PROGRESS.md
> checkpoints 5–8. Everywhere below, "the Babel daemon" means babeld.

## 1. Idea in one paragraph

There is no SD-WAN controller. Every edge node holds the same `registry.json` — the list of
every node in the organisation, its Ed25519 public key, and its underlay endpoints. From that
one file, ranet derives the full IPsec mesh: for every pair of nodes it computes a deterministic
XFRM interface ID (SHA-256 of the two endpoint identities) and programs strongSwan to build the
IKEv2/IPsec connection. Routing is not static: BIRD runs Babel over the XFRM interfaces, and
Babel's RTT extension turns measured tunnel latency into the route metric, so every site
continuously picks its lowest-latency path — and re-picks it automatically when a path fails
or degrades. That is the whole SD-WAN: a signed registry, a mesh of IPsec tunnels, and a
latency-aware routing protocol.

## 2. Sites

| Site | Edge node | Role | LAN prefix | LAN host |
|---|---|---|---|---|
| DC1 Virginia (US East) | `dc1-edge` | Primary DC | 10.1.0.0/24 | app server 10.1.0.10 |
| DC2 Frankfurt (EU) | `dc2-edge` | Secondary DC | 10.2.0.0/24 | app server 10.2.0.10 |
| Oregon (US West) | `oregon-edge` | Spoke | 10.11.0.0/24 | VPCS 10.11.0.10 |
| São Paulo (BR) | `saopaulo-edge` | Spoke | 10.12.0.0/24 | VPCS 10.12.0.10 |
| Singapore (APAC) | `singapore-edge` | Spoke | 10.13.0.0/24 | VPCS 10.13.0.10 |
| Sydney (AU) | `sydney-edge` | Spoke | 10.14.0.0/24 | VPCS 10.14.0.10 |
| Remote worker | `rw-lite` | ranet-lite leaf (stub, never transit) | originates 10.66.0.5/32 | — |

Each site: edge (QEMU Debian 13, 1 vCPU / 768 MB) + unmanaged Ethernet switch + LAN host.
DCs add one small app server (QEMU Debian 13, 512 MB) serving a page that names its DC, so a
failover is visible in the output of a single `curl`.
Underlay: two transport routers, `wan-a` ("Internet") and `wan-b` ("MPLS"), same golden image,
forwarding only, with the per-peer latency matrix applied by `tc` on the edges (see §5).

## 3. Underlay addressing

Documentation prefixes (TEST-NET) are used as the "public" underlay — safe for a published demo.

**WAN-A "Internet" — 198.51.100.0/24** (router `wan-a` = .1)

| Node | WAN-A IP | WAN-B IP (203.0.113.0/24) |
|---|---|---|
| dc1-edge | 198.51.100.11 | 203.0.113.11 |
| dc2-edge | 198.51.100.12 | 203.0.113.12 |
| oregon-edge | 198.51.100.13 | 203.0.113.13 |
| saopaulo-edge | 198.51.100.14 | 203.0.113.14 |
| singapore-edge | 198.51.100.15 | 203.0.113.15 |
| sydney-edge | 198.51.100.16 | 203.0.113.16 |

Every edge registers **two endpoints** in the registry: serial `0` = its WAN-A address,
serial `1` = its WAN-B address, both on UDP port **13000**. ranet therefore builds the mesh
twice — once per transport — and losing a whole transport still leaves a full mesh.

Edge interfaces: `eth0` = WAN-A, `eth1` = WAN-B, `eth2` = site LAN.
Edge loopbacks (Babel router-id anchor / management): 10.255.0.0/24 —
dc1 .1, dc2 .2, oregon .11, saopaulo .12, singapore .13, sydney .14.

## 4. Overlay / service addressing

| Prefix | Originated by | Meaning |
|---|---|---|
| 10.1.0.0/24 | dc1-edge | DC1 LAN |
| 10.2.0.0/24 | dc2-edge | DC2 LAN |
| 10.11.0.0/24 … 10.14.0.0/24 | each spoke edge | Spoke LANs |
| **10.100.0.0/24** | **BOTH dc1-edge and dc2-edge** | Shared application prefix (anycast-style) |
| 10.66.0.5/32 | rw-lite (ranet-lite) | Remote-worker leaf |

The application VIP is **10.100.0.10**. Each DC's app server holds 10.100.0.10 on loopback in
addition to its LAN address, and its DC edge originates 10.100.0.0/24 into Babel. A spoke's
route to 10.100.0.0/24 is therefore a pure Babel decision: lowest RTT wins. Nothing anywhere
configures "primary" or "backup" — preference is measured, not declared.

## 5. Latency matrix (simulated geography)

One-way delay (ms) injected with `tc netem` on each edge's WAN interfaces, classified per peer
IP (u32 filter → per-peer netem qdisc). WAN-B carries the same matrix +3 ms, so WAN-A is
normally preferred and WAN-B is the diverse backup path. Symmetric matrix:

| Pair | ms | Pair | ms |
|---|---|---|---|
| DC1–DC2 | 40 | DC2–Oregon | 38 |
| DC1–Oregon | 18 | DC2–SãoPaulo | 92 |
| DC1–SãoPaulo | 55 | DC2–Singapore | 42 |
| DC1–Singapore | 48 | DC2–Sydney | 105 |
| DC1–Sydney | 78 | | |

Resulting DC preference: Oregon → DC1, São Paulo → DC1, Sydney → DC1, **Singapore → DC2**
(42 < 48 ms). Two DCs are genuinely in use at baseline — this is load-sharing by geography,
not active/standby.

## 6. Control plane details

- **Identity (verified from the ranet source, src/asn.rs, src/registry.rs, src/lib.rs):**
  ranet's trust unit is the *organisation*, not the node. The registry holds **one Ed25519
  public key per organisation**, and every node in the org holds the **same** private key
  (PKCS8 PEM). A node is distinguished by its IKE identity — an ASN.1 DN built from
  (organisation, common_name, endpoint serial number), sent as `asn1dn:#<hex>`. Holding the
  org key proves membership; the DN says which node/endpoint you claim to be. (Mechanically
  you *could* make every node its own one-node organisation with its own key — the demo
  follows the canonical single-org model the README documents.)
- **Pairing:** connections are created for every local endpoint × remote endpoint pair with
  the same address family (serial numbers do *not* have to match). With two IPv4 endpoints
  per node, every node pair gets **4 IKE connections** (A↔A, A↔B, B↔A, B↔B) — the mesh
  survives losing either transport, and cross-transport paths form too.
- **Organisation:** `tth-sdwan` in every node's local ranet config and in the registry.
- **ranet → strongSwan:** ranet renders connections from (local config × registry) and loads
  them over the VICI socket. Each connection: IKEv2, pubkey auth, forced UDP encapsulation,
  traffic selectors 0.0.0.0/0 + ::/0 both ways (route-based), DPD delay 10 s with restart
  action, infinite keying tries, replay window 4096. Connection names are 4-char hashes of
  the two endpoint identities. `ranet up` loads + initiates everything and exits (it is a
  reconciler, not a daemon); `ranet down` unloads.
- **XFRM interface IDs** are *local* to each node: first 4 bytes of
  SHA-256("ranet-xfrm-if-id-v1" ‖ length-prefixed local identity ‖ length-prefixed remote
  identity), linear-probed on collision. The two ends of a tunnel use different local IDs —
  the ID never crosses the wire; it only binds the SA to a local XFRM interface, which is
  what BIRD then routes over.
- **Babel routing:** babeld 1.13 on every edge (see the implementation note above; BIRD 2
  was the original speaker). Babel runs on the XFRM interfaces (IPv6 link-local peering,
  `v4-via-v6` so IPv4 prefixes ride an IPv6 next hop — RFC 9229), with the RTT extension
  enabled so metric = smoothed tunnel RTT. Edges redistribute their connected LAN prefix
  (+ the shared prefix at the DCs, originated via a secondary address in the prefix on the
  DC edge's LAN interface — babeld does not redistribute bare static routes) into Babel.
  LAN interfaces are passive stubs: the prefix is originated, the LAN itself runs no Babel.
- **ranet-lite leaf:** `rw-lite` is a small Debian node running the ranet-lite binary. It dials
  dc1-edge and dc2-edge as its two peers, originates only 10.66.0.5/32, and — by design —
  never re-advertises anything it learns. It reads the *same* registry.json as everyone else.

## 7. Node image (golden template)

One Debian 13 (trixie) image for every QEMU node, built once and cloned by GNS3:

- strongSwan **6.2.x built from source** (Debian 13 packages 5.9/6.0-era strongSwan is below
  ranet's ≥ 6.2.0 floor — verify at build time; the source build is a walkthrough step),
  with the vici plugin enabled.
- BIRD 2 from the Debian archive (RTT-extension support verified at runtime).
- `ranet` binary built from source (Rust) and installed to /usr/local/bin.
- `ranet-lite` binary built from source (Go ≥ 1.26) and installed to /usr/local/bin.
- iperf3, curl, tcpdump, tc (iproute2) for verification.

Per-node identity (hostname, IPs, keys, registry, BIRD config) is applied on each clone's
console after first boot — nothing site-specific is baked into the image.

## 8. Failover tests (Stage 3)

1. **DC1 edge failure** — stop `dc1-edge`. Continuous ping + repeated `curl 10.100.0.10` from
   Oregon and Sydney hosts: count lost pings, watch Babel withdraw DC1's copy of
   10.100.0.0/24 and the service answer switch to the DC2 page.
2. **Transport loss** — disconnect Oregon's WAN-A link. Its mesh re-forms over the WAN-B
   endpoint (DPD + re-initiation); SAs on serial-1 endpoints take over; reachability holds.
3. **Latency shift, no failure** — raise Oregon→DC1 one-way delay from 18 ms to 120 ms with
   tc. Babel's RTT metric for the DC1 path climbs past the DC2 path and the spoke re-homes
   to DC2 on metrics alone. Restore 18 ms and watch it come back.
4. **Full restore** — restart DC1, reconnect WAN-A, re-run the complete baseline verification.

## 9. Deliverables

- This design + `WALKTHROUGH.md` (concepts → build → verification → failover → troubleshooting,
  every config file shown and explained, real captured outputs).
- GNS3 project `ranet-global-sdwan` on the gns3-team server.
- Demo files published to `ccaiccie/automation-demos` (configs + registry with **synthetic**
  keys only; private keys referenced by path, never published).
- Narrated film package (MP4 + SRT + description + thumbnail) on mydell1 Downloads.
  **Not uploaded** — the user uploads his films himself.

## 10. Safety / house rules observed

- The pre-existing `dual-isp-gp-lab-v2` project and its running nodes are not touched.
- Nothing on mydell1 is killed; headroom is checked before nodes start.
- GNS3 credentials stay inside the gns3-team guest; they appear in no file or report.
