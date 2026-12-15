#!/usr/bin/env python3
"""Generate all per-node configs + console setup scripts for the ranet SD-WAN lab.

Outputs (under the project dir):
  configs/registry.json                 -- the shared registry (public key only)
  configs/nodes/<node>/*                -- reference copies of every config file
  hidden_files/node-scripts/<node>.sh   -- console scripts that install everything
                                           (these embed the org private key; never publish)
"""
import json, os, subprocess, sys

ROOT = os.path.expanduser("~/workspace/gns3-labs/ranet-sdwan")
ORG = "tth-sdwan"
PORT = 13000

PUBKEY = open(os.path.join(ROOT, "hidden_files/orgkey-pub.pem")).read().strip()
PRIVKEY = open(os.path.join(ROOT, "hidden_files/orgkey.pem")).read().strip()

# name -> (wanA, wanB, lan_cidr, lan_gw, loopback, lan_prefix)
EDGES = {
    "dc1-edge":       ("198.51.100.11", "203.0.113.11", "10.1.0.1/24",  "10.255.0.1", "10.1.0.0/24"),
    "dc2-edge":       ("198.51.100.12", "203.0.113.12", "10.2.0.1/24",  "10.255.0.2", "10.2.0.0/24"),
    "oregon-edge":    ("198.51.100.13", "203.0.113.13", "10.11.0.1/24", "10.255.0.11", "10.11.0.0/24"),
    "saopaulo-edge":  ("198.51.100.14", "203.0.113.14", "10.12.0.1/24", "10.255.0.12", "10.12.0.0/24"),
    "singapore-edge": ("198.51.100.15", "203.0.113.15", "10.13.0.1/24", "10.255.0.13", "10.13.0.0/24"),
    "sydney-edge":    ("198.51.100.16", "203.0.113.16", "10.14.0.1/24", "10.255.0.14", "10.14.0.0/24"),
}
DC_OF = {"dc1-edge": "10.1.0.10", "dc2-edge": "10.2.0.10"}
SERVICE_PREFIX = "10.100.0.0/24"
LITE = {"name": "rw-lite", "wanA": "198.51.100.17", "wanB": "203.0.113.17",
        "prefix": "10.66.0.5/32", "addr": "10.66.0.5"}

# one-way delay matrix in ms (WAN-A). WAN-B = value + 3.
D = {
    ("dc1-edge", "dc2-edge"): 40, ("dc1-edge", "oregon-edge"): 18,
    ("dc1-edge", "saopaulo-edge"): 55, ("dc1-edge", "singapore-edge"): 48,
    ("dc1-edge", "sydney-edge"): 78, ("dc2-edge", "oregon-edge"): 38,
    ("dc2-edge", "saopaulo-edge"): 92, ("dc2-edge", "singapore-edge"): 42,
    ("dc2-edge", "sydney-edge"): 105, ("oregon-edge", "saopaulo-edge"): 65,
    ("oregon-edge", "singapore-edge"): 85, ("oregon-edge", "sydney-edge"): 95,
    ("saopaulo-edge", "singapore-edge"): 100, ("saopaulo-edge", "sydney-edge"): 110,
    ("singapore-edge", "sydney-edge"): 45,
}
def delay(a, b):
    if a == b: return 1
    return D.get((a, b), D.get((b, a), 50))

MACS = {  # adapter0..2 base prefixes per node (from the GNS3 API)
    "wan-a": "0c:90:4b:b5:00:0", "wan-b": "0c:c7:44:2b:00:0",
    "dc1-edge": "0c:c8:7f:d5:00:0", "dc2-edge": "0c:f8:52:f6:00:0",
    "dc1-srv": "0c:a9:48:60:00:0", "dc2-srv": "0c:bd:e7:d6:00:0",
    "oregon-edge": "0c:e2:21:e1:00:0", "saopaulo-edge": "0c:9c:fe:66:00:0",
    "singapore-edge": "0c:91:bf:25:00:0", "sydney-edge": "0c:fe:c4:7f:00:0",
    "rw-lite": "0c:d8:3c:99:00:0",
    "oregon-host": "0c:68:58:fb:00:0", "saopaulo-host": "0c:be:ab:2b:00:0",
    "singapore-host": "0c:29:c9:f6:00:0", "sydney-host": "0c:d7:d0:06:00:0",
}
def mac(node, adapter):
    return MACS[node] + str(adapter)

# ---------------- registry ----------------
def registry():
    nodes = []
    for name, (a, b, *_rest) in EDGES.items():
        nodes.append({"common_name": name, "endpoints": [
            {"serial_number": "0", "address_family": "ip4", "address": a, "port": PORT},
            {"serial_number": "1", "address_family": "ip4", "address": b, "port": PORT}]})
    nodes.append({"common_name": LITE["name"], "endpoints": [
        {"serial_number": "0", "address_family": "ip4", "address": LITE["wanA"], "port": PORT},
        {"serial_number": "1", "address_family": "ip4", "address": LITE["wanB"], "port": PORT}]})
    return [{"public_key": PUBKEY, "organization": ORG, "nodes": nodes}]

def ranet_config(name):
    a, b = EDGES[name][0], EDGES[name][1]
    eps = []
    for serial, addr in (("0", a), ("1", b)):
        eps.append({"serial_number": serial, "address_family": "ip4", "address": addr,
                    "port": PORT, "updown": None, "fwmark": None})
    return {"organization": ORG, "common_name": name, "endpoints": eps,
            "experimental": {"iptfs": False, "trap": False}}

def bird_conf(name):
    _a, _b, _gw, lo, lan = EDGES[name]
    lines = [
        "# BIRD configuration for " + name,
        "log syslog all;",
        "router id " + lo + ";",
        "",
        "protocol device {",
        "  scan time 5;",
        "}",
        "",
        "# Only Babel-learned routes are installed into the kernel.",
        "# Connected/static routes stay inside BIRD for origination only,",
        "# so the shared service prefix can be announced without installing",
        "# an unreachable route into this node's own forwarding table.",
        "# (No IPv6 channel here: BIRD 2.17's kernel protocol rejects a second",
        "# channel of a different type in one instance, and no IPv6 routes are",
        "# learned anyway - IPv4 routes with IPv6 next hops ride the ipv4 channel.)",
        "protocol kernel {",
        "  ipv4 {",
        "    import none;",
        "    export filter { if source = RTS_BABEL then accept; else reject; };",
        "  };",
        "}",
        "",
        "# The site's LAN prefix, learned from the connected LAN interface.",
        "protocol direct {",
        "  ipv4;",
        '  interface "ens2";',
        "}",
        "",
        "# Prefixes this node originates itself.",
        "protocol static own {",
        "  ipv4;",
        "  route " + lo + "/32 unreachable;",
    ]
    if name in DC_OF:
        lines.append("  route " + SERVICE_PREFIX + " unreachable;  # shared application prefix (anycast)")
    lines += [
        "}",
        "",
        "# Babel over the ranet XFRM tunnels. Interface type 'tunnel' plus the",
        "# RTT options turn measured tunnel latency into the route metric:",
        "# cost grows linearly from rtt min to rtt max, up to rtt cost.",
        "# 'extended next hop' lets IPv4 routes ride an IPv6 link-local next",
        "# hop (RFC 9229), which is all an XFRM interface has.",
        "protocol babel {",
        "  ipv4 { export all; import all; };",
        "  ipv6 { export none; import none; };",
        '  interface "xfrm*" {',
        "    type tunnel;",
        "    rtt cost 512;",
        "    rtt min 10 ms;",
        "    rtt max 250 ms;",
        "    extended next hop on;",
        "  };",
        "}",
        "",
    ]
    return "\n".join(lines)

def babeld_conf(name):
    """babeld configuration for an edge (the post-pivot routing daemon).

    babeld 1.13 replaced BIRD 2.17 as the Babel speaker on 2026-12-14 after
    BIRD formed neighbors but never installed a route in the production mesh
    (see PROGRESS.md checkpoints 5-8). bird_conf() above is retained, and the
    generated BIRD configs stay under configs/nodes/*/etc/bird/, purely as the
    troubleshooting record.
    """
    _a, _b, _gw, lo, lan = EDGES[name]
    lines = [
        "# babeld configuration for " + name + " (generated by gen_configs.py)",
        "#",
        "# Babel (RFC 8966) over the ranet XFRM tunnels, spoken by babeld 1.13.",
        "# One interface line per tunnel; the interface name is xfrm<if_id> with",
        "# ranet's deterministic interface IDs (see ranet-ifaces.sh). The tunnels",
        "# carry no IPv4 address, so IPv4 prefixes are announced with IPv6",
        "# link-local next hops (v4-via-v6, RFC 9229). Timestamps are enabled by",
        "# default on tunnel-type interfaces; the RTT options (RFC 9616) turn",
        "# measured tunnel latency into cost: the penalty grows linearly from",
        "# rtt-min to rtt-max and is capped at max-rtt-penalty. This mirrors the",
        "# metric plan of the retired BIRD config (rtt cost 512, 10..250 ms).",
        "# hello-interval 4s => update-interval 16s (babeld default 4x hello),",
        "# matching the ranet-lite leaf's babel timers.",
        "",
    ]
    ids = allocate_all(name)
    for _k, ifid in sorted(ids.items(), key=lambda kv: kv[1]):
        lines.append(
            "interface xfrm%d type tunnel v4-via-v6 true rtt-min 10 "
            "rtt-max 250 max-rtt-penalty 512 hello-interval 4" % ifid)
    lines += [
        "",
        "# Origination. babeld redistributes kernel routes matching these",
        "# rules: the site LAN prefix (connected route on the LAN interface),",
        "# this node's loopback /32 (a local address), and - at the DCs only -",
        "# the shared service prefix, which is a connected route there via the",
        "# secondary address 10.100.0.1/24 on the LAN interface. (A bare static",
        "# route is NOT redistributed by babeld - verified in the workbench",
        "# A/B rig; that is why the DCs use the connected form.)",
        "redistribute ip " + lan + " allow",
        "redistribute ip " + lo + "/32 local allow",
    ]
    if name in DC_OF:
        lines.append("redistribute ip " + SERVICE_PREFIX + " allow  # shared application prefix (anycast)")
    lines += [
        "# babeld's default is to redistribute ALL local addresses; the",
        "# explicit guard below is what stops this node's underlay (WAN)",
        "# addresses being announced as /32s. Without it, peers install",
        "# those /32s as unreachable routes and xfrm bundle generation",
        "# for the tunnel endpoint fails (XfrmOutBundleGenError) - the",
        "# root cause of the 2026-12-14 mesh deadlock (see walkthrough).",
        "redistribute local deny",
        "redistribute deny",
        "",
    ]
    return "\n".join(lines)

def netfile(mac_addr, body_lines):
    return "[Match]\nMACAddress=" + mac_addr + "\n" + "\n".join(body_lines) + "\n"

def tc_script(name):
    a_ip, b_ip = EDGES[name][0], EDGES[name][1]
    out = ["#!/bin/bash"]
    out += IFACE_FN.rstrip("\n").split("\n")
    out += ["# Per-peer latency shaping for " + name + " (simulated geography).",
           "# htb root, one class per peer, netem delay on the class, u32 filter",
           "# on destination IP steers each peer's traffic into its class.",
           "shape() {",
           "  IFACE=$1; MATRIX=$2",
           "  tc qdisc del dev $IFACE root 2>/dev/null",
           "  tc qdisc add dev $IFACE root handle 1: htb default 99",
           "  tc class add dev $IFACE parent 1: classid 1:99 htb rate 1000mbit",
           "  tc qdisc add dev $IFACE parent 1:99 handle 99: netem delay 1ms",
           "  i=10",
           "  for pair in $MATRIX; do",
           "    DST=${pair%%:*}; DLY=${pair##*:}",
           "    tc class add dev $IFACE parent 1: classid 1:$i htb rate 1000mbit",
           "    tc qdisc add dev $IFACE parent 1:$i handle $i: netem delay ${DLY}ms",
           "    tc filter add dev $IFACE protocol ip parent 1:0 prio $i u32 match ip dst $DST/32 flowid 1:$i",
           "    i=$((i+1))",
           "  done",
           "}",
           ""]
    peers = [n for n in EDGES if n != name] + [LITE["name"]]
    def ipof(n, which):
        if n == LITE["name"]:
            return LITE["wanA"] if which == 0 else LITE["wanB"]
        return EDGES[n][which]
    ma = " ".join(f"{ipof(p, 0)}:{delay(name, p)}" for p in peers)
    mb = " ".join(f"{ipof(p, 1)}:{delay(name, p) + 3}" for p in peers)
    out.append(f'IF_A=$(iface_by_mac {mac(name, 0)})')
    out.append(f'IF_B=$(iface_by_mac {mac(name, 1)})')
    out.append(f'shape $IF_A "{ma}"')
    out.append(f'shape $IF_B "{mb}"')
    return "\n".join(out) + "\n"

IFACE_FN = """iface_by_mac() {
  for d in /sys/class/net/*; do
    [ "$(cat $d/address 2>/dev/null)" = "$1" ] && basename $d && return
  done
}
"""

# ---------------- identity + interface-id (mirrors ranet src/asn.rs + src/interface_id.rs) ----
import hashlib, struct

def _len(n):
    assert n < 128
    return bytes([n])

def _tlv(tag, content):
    return bytes([tag]) + _len(len(content)) + content

def encode_identity(org, cn, serial):
    def rdn(oid_bytes, val_tag, val):
        atv = _tlv(0x30, _tlv(0x06, oid_bytes) + _tlv(val_tag, val.encode()))
        return _tlv(0x31, atv)
    der = _tlv(0x30, rdn(b"\x55\x04\x0a", 0x0C, org) +
                      rdn(b"\x55\x04\x03", 0x0C, cn) +
                      rdn(b"\x55\x04\x05", 0x13, serial))
    return "asn1dn:#" + der.hex()

LAST_ID = 0xFFFFFFFF - 2

def _preferred(local_id, remote_id):
    h = hashlib.sha256()
    h.update(b"ranet-xfrm-if-id-v1\x00")
    for ident in (local_id, remote_id):
        b = ident.encode()
        h.update(struct.pack(">Q", len(b)))
        h.update(b)
    return struct.unpack(">I", h.digest()[:4])[0]

def allocate_all(node_name):
    """Return {conn_key: if_id} for every connection of a node, in ranet's canonical order."""
    allocated = {}
    result = {}
    def alloc(local_id, remote_id):
        pref = _preferred(local_id, remote_id)
        i = pref if 1 <= pref <= LAST_ID else 1
        while True:
            if i in allocated:
                if allocated[i] == (local_id, remote_id):
                    return i
                i = 1 if i == LAST_ID else i + 1
            else:
                allocated[i] = (local_id, remote_id)
                return i
    names = sorted(list(EDGES) + [LITE["name"]])
    for lser in ("0", "1"):
        lid = encode_identity(ORG, node_name, lser)
        for remote in names:
            if remote == node_name:
                continue
            for rser in ("0", "1"):
                rid = encode_identity(ORG, remote, rser)
                result[(lser, remote, rser)] = alloc(lid, rid)
    return result

# self-check against the test vectors in ranet's interface_id.rs
def _selfcheck():
    allocated = {}
    def alloc(l, r):
        pref = _preferred(l, r)
        i = pref if 1 <= pref <= LAST_ID else 1
        while True:
            if i in allocated:
                if allocated[i] == (l, r):
                    return i
                i = 1 if i == LAST_ID else i + 1
            else:
                allocated[i] = (l, r)
                return i
    assert alloc("local", "remote") == 579232153, alloc
    assert alloc("remote", "local") == 713725005
    print("if_id self-check OK")

# ---------------- per-node file sets ----------------
def node_files(name):
    """Return {relpath: content} of config files for a node (no secrets except key.pem handled apart)."""
    files = {}
    if name in EDGES:
        a, b, gw, lo, lan = EDGES[name]
        files["etc/systemd/network/10-wana.network"] = netfile(
            mac(name, 0), ["[Network]", f"Address={a}/24", "IPv6AcceptRA=false", "[Link]", "RequiredForOnline=no"])
        files["etc/systemd/network/11-wanb.network"] = netfile(
            mac(name, 1), ["[Network]", f"Address={b}/24", "IPv6AcceptRA=false", "[Link]", "RequiredForOnline=no"])
        files["etc/systemd/network/12-lan.network"] = netfile(
            mac(name, 2), ["[Network]", f"Address={gw}", "IPv6AcceptRA=false", "[Link]", "RequiredForOnline=no"])
        if name in DC_OF:
            # The DC edge holds a secondary address inside the shared service
            # prefix on its LAN interface. That makes 10.100.0.0/24 a CONNECTED
            # route, which babeld redistributes (a bare static route is not
            # redistributed - workbench A/B, checkpoint 8). On the wire this
            # behaves like the scope-link route it replaces: the edge ARPs for
            # the VIP on the LAN and the app server answers (weak-host model).
            files["etc/systemd/network/12-lan.network"] = netfile(
                mac(name, 2), ["[Network]", f"Address={gw}", "Address=10.100.0.1/24",
                               "IPv6AcceptRA=false", "[Link]", "RequiredForOnline=no"])
        files["etc/systemd/network/99-lo.network"] = (
            "[Match]\nName=lo\n[Network]\nAddress=" + lo + "/32\n")
        files["etc/ranet/config.json"] = json.dumps(ranet_config(name), indent=2) + "\n"
        files["etc/strongswan.d/zz-ranet.conf"] = (
            "# ranet uses IKE port 13000 on every endpoint. Run charon in\n"
            "# single-socket NAT-T mode: port = 0 disables the separate plain\n"
            "# IKE socket, so the only charon socket is the NAT-T socket on\n"
            "# 13000 - and that is the socket charon registers UDP_ENCAP on.\n"
            "# Why this matters (proven in this lab, diag48-diag50, 2026-12-15):\n"
            "# with port = 13000 + port_nat_t = 13001, ESP-in-UDP addressed to\n"
            "# 13000 is delivered to charon's plain IKE socket and silently\n"
            "# discarded - it never reaches xfrm. charon installs each CHILD's\n"
            "# two directions with opposite port orientations, so every tunnel\n"
            "# then has exactly one decap-dead direction: Babel hellos cross,\n"
            "# IHUs never complete, txcost stays 65535 and no route is usable.\n"
            "# With the single encap-registered socket on 13000, ESP\n"
            "# decapsulates in both directions and IKE still lands on 13000.\n"
            "charon {\n"
            "    port = 0\n"
            "    port_nat_t = 13000\n"
            "}\n")
        files["etc/babeld.conf"] = babeld_conf(name)
        # babeld seqno persistence. babeld chooses a fresh seqno whenever it
        # starts with no state file; if that seqno is LOWER than the one
        # peers recorded in their feasibility distance, the node's routes
        # are infeasible mesh-wide until the FDs expire (observed live,
        # 2026-12-15: repeated fast restarts of dc1's babeld trapped its
        # prefixes on the DC2 copies for minutes at a time). -S makes
        # babeld save/restore router-id + seqno across restarts. Caveat
        # proven in this lab: the state file is written on graceful exit,
        # so a hard power cut (a GNS3 node stop) still loses it - a full
        # stop is nonetheless safe because peers expire the dead node's
        # source entries while it is down. The drop-in is belt-and-braces
        # for graceful restarts (package upgrades, systemctl restart).
        files["etc/systemd/system/babeld.service.d/10-seqno-state.conf"] = (
            "[Service]\n"
            "ExecStart=\n"
            "ExecStart=/usr/sbin/babeld -I '' -S /var/lib/babeld/babeld.state\n")
        files["usr/local/bin/tc-shape.sh"] = tc_script(name)
        files["etc/systemd/system/tc-shape.service"] = (
            "[Unit]\nDescription=Per-peer latency shaping (simulated geography)\n"
            "After=systemd-networkd.service\nWants=systemd-networkd.service\n\n"
            "[Service]\nType=oneshot\nRemainAfterExit=yes\nExecStart=/usr/local/bin/tc-shape.sh\n\n"
            "[Install]\nWantedBy=multi-user.target\n")
        files["etc/systemd/system/ranet.service"] = (
            "[Unit]\nDescription=ranet SD-WAN mesh reconciler\n"
            "After=strongswan.service systemd-networkd.service ranet-ifaces.service\n"
            "Wants=strongswan.service ranet-ifaces.service\n\n"
            "[Service]\nType=oneshot\nRemainAfterExit=yes\n"
            "ExecStart=/usr/local/bin/ranet -c /etc/ranet/config.json -r /etc/ranet/registry.json -k /etc/ranet/key.pem up\n"
            "ExecStop=/usr/local/bin/ranet -c /etc/ranet/config.json -r /etc/ranet/registry.json -k /etc/ranet/key.pem down\n\n"
            "[Install]\nWantedBy=multi-user.target\n")
        ids = allocate_all(name)
        ifs = ["#!/bin/bash",
               "# Create this node's ranet XFRM interfaces (deterministic if_ids,",
               "# computed with ranet's own algorithm) and flag them multicast so",
               "# the Babel daemon (babeld) will run on them. Idempotent."]
        for _k, ifid in sorted(ids.items(), key=lambda kv: kv[1]):
            ifs.append(f"ip link add xfrm{ifid} type xfrm if_id {ifid} 2>/dev/null")
            ifs.append(f"ip link set xfrm{ifid} up multicast on")
        files["usr/local/bin/ranet-ifaces.sh"] = "\n".join(ifs) + "\n"
        files["etc/systemd/system/ranet-ifaces.service"] = (
            "[Unit]\nDescription=Create ranet XFRM interfaces\n"
            "After=systemd-networkd.service\nBefore=ranet.service strongswan.service\n\n"
            "[Service]\nType=oneshot\nRemainAfterExit=yes\nExecStart=/usr/local/bin/ranet-ifaces.sh\n\n"
            "[Install]\nWantedBy=multi-user.target\n")
    return files

def write_tree(name, files):
    base = os.path.join(ROOT, "configs", "nodes", name)
    for rel, content in files.items():
        p = os.path.join(base, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as f:
            f.write(content)

def heredoc(path, content, mode=None):
    lines = [f"cat > {path} <<'RANET_EOF'"]
    lines += content.rstrip("\n").split("\n")
    lines.append("RANET_EOF")
    if mode:
        lines.append(f"chmod {mode} {path}")
    return lines

SERVERS = {  # name -> (lan_ip, gateway, dc_label)
    "dc1-srv": ("10.1.0.10/24", "10.1.0.1", "DC1 Virginia"),
    "dc2-srv": ("10.2.0.10/24", "10.2.0.1", "DC2 Frankfurt"),
}
HOSTS = {  # name -> (lan_ip, gateway)
    "oregon-host": ("10.11.0.10/24", "10.11.0.1"),
    "saopaulo-host": ("10.12.0.10/24", "10.12.0.1"),
    "singapore-host": ("10.13.0.10/24", "10.13.0.1"),
    "sydney-host": ("10.14.0.10/24", "10.14.0.1"),
}

def base_net_lines(name):
    """Lines that write the node's systemd-networkd files (no restart here)."""
    L = []
    if name in ("wan-a", "wan-b"):
        addr = "198.51.100.1/24" if name == "wan-a" else "203.0.113.1/24"
        L += heredoc("/etc/systemd/network/10-br0.netdev",
                     "[NetDev]\nName=br0\nKind=bridge\n\n[Bridge]\nSTP=false\n")
        for ad in range(7):
            L += heredoc(f"/etc/systemd/network/2{ad}-brport.network",
                         netfile(mac(name, ad), ["[Network]", "Bridge=br0", "[Link]", "RequiredForOnline=no"]))
        L += heredoc("/etc/systemd/network/30-br0.network",
                     "[Match]\nName=br0\n[Network]\nAddress=" + addr + "\n[Link]\nRequiredForOnline=no\n")
    elif name in EDGES:
        for rel, content in node_files(name).items():
            if rel.startswith("etc/systemd/network/"):
                L += heredoc("/" + rel, content)
    elif name in SERVERS:
        ip, gw, _label = SERVERS[name]
        L += heredoc("/etc/systemd/network/10-lan.network",
                     netfile(mac(name, 0), ["[Network]", f"Address={ip}", f"Gateway={gw}",
                                            "IPv6AcceptRA=false", "[Link]", "RequiredForOnline=no"]))
        L += heredoc("/etc/systemd/network/99-lo.network",
                     "[Match]\nName=lo\n[Network]\nAddress=10.100.0.10/32\n")
    elif name in HOSTS:
        ip, gw = HOSTS[name]
        L += heredoc("/etc/systemd/network/10-lan.network",
                     netfile(mac(name, 0), ["[Network]", f"Address={ip}", f"Gateway={gw}",
                                            "IPv6AcceptRA=false", "[Link]", "RequiredForOnline=no"]))
    elif name == LITE["name"]:
        L += heredoc("/etc/systemd/network/10-wana.network",
                     netfile(mac(name, 0), ["[Network]", f"Address={LITE['wanA']}/24",
                                            "IPv6AcceptRA=false", "[Link]", "RequiredForOnline=no"]))
        L += heredoc("/etc/systemd/network/11-wanb.network",
                     netfile(mac(name, 1), ["[Network]", f"Address={LITE['wanB']}/24",
                                            "IPv6AcceptRA=false", "[Link]", "RequiredForOnline=no"]))
    return L

def full_script(name):
    L = [f"echo SETUP-START {name}", "sudo -i", f"hostnamectl set-hostname {name}",
         "mkdir -p /etc/ranet /etc/ranet-lite /etc/bird /usr/local/bin /etc/systemd/network"]
    L += base_net_lines(name)
    L += ["systemctl restart systemd-networkd", "#!sleep 3", "ip -br addr"]
    if name in EDGES:
        files = node_files(name)
        for rel, content in files.items():
            if rel.startswith("etc/systemd/network/"):
                continue
            mode = "755" if rel.endswith(".sh") else None
            L += heredoc("/" + rel, content, mode)
        L += heredoc("/etc/ranet/registry.json", json.dumps(registry(), indent=2) + "\n")
        L += heredoc("/etc/ranet/key.pem", PRIVKEY + "\n", "600")
        # pre-create this node's XFRM interfaces with ranet's deterministic IDs
        ids = allocate_all(name)
        L.append("# pre-create xfrm interfaces (ids computed with ranet's own algorithm)")
        for (lser, remote, rser), ifid in sorted(ids.items(), key=lambda kv: kv[1]):
            L.append(f"ip link add xfrm{ifid} type xfrm if_id {ifid} 2>/dev/null; ip link set xfrm{ifid} up")
        L += ["systemctl daemon-reload",
              "systemctl enable tc-shape.service ranet.service ranet-ifaces.service",
              "systemctl start tc-shape.service",
              "systemctl restart babeld.service",
              "sleep 2; systemctl is-active babeld.service",
              "systemctl is-active strongswan.service babeld.service",
              "tc qdisc show dev $(iface_by_mac " + mac(name, 0) + " 2>/dev/null || echo lo) | head -3"]
    if name in SERVERS:
        _ip, _gw, label = SERVERS[name]
        html = ("<!DOCTYPE html>\n<html><head><title>" + label + "</title></head>\n"
                "<body><h1>" + label + "</h1>\n"
                "<p>This page is served by the application server in " + label + ".</p>\n"
                "<p>Service address: 10.100.0.10 (shared by both data centers)</p>\n"
                "</body></html>\n")
        L += ["mkdir -p /srv/www"]
        L += heredoc("/srv/www/index.html", html)
        L += heredoc("/etc/systemd/system/appserver.service",
                     "[Unit]\nDescription=Demo application server (python http.server)\nAfter=network.target\n\n"
                     "[Service]\nExecStart=/usr/bin/python3 -m http.server 80 --directory /srv/www\nRestart=always\n\n"
                     "[Install]\nWantedBy=multi-user.target\n")
        L += ["systemctl daemon-reload", "systemctl enable --now appserver.service",
              "sleep 1; curl -s http://127.0.0.1/ | head -3"]
    if name == LITE["name"]:
        # ranet-lite leaf install (Phase E of the build, folded back into
        # the generator so the demo reproduces end to end):
        # - ranet-lite is SELF-CONTAINED (own IKEv2 initiator, userspace
        #   ESP, embedded Babel): it binds UDP :13000 itself, so charon
        #   must be stopped and disabled on the leaf, or the daemon
        #   crash-loops on "address already in use".
        # - It never manages its TUN address/routes: ranet-lite-net.sh
        #   (the unit's ExecStartPost) assigns 10.66.0.5/32 and the
        #   10.0.0.0/8 mesh route once the TUN appears.
        L += ["mkdir -p /etc/ranet-lite"]
        L += heredoc("/etc/ranet-lite/config.yaml", lite_config())
        L += heredoc("/etc/ranet-lite/registry.json", json.dumps(registry(), indent=2) + "\n")
        L += heredoc("/etc/ranet-lite/key.pem", PRIVKEY + "\n", "600")
        L += heredoc("/usr/local/bin/ranet-lite-net.sh",
                     "#!/bin/bash\n"
                     "for i in $(seq 1 30); do ip link show ranet0 >/dev/null 2>&1 && break; sleep 1; done\n"
                     "ip addr add " + LITE["prefix"] + " dev ranet0 2>/dev/null\n"
                     "ip link set ranet0 up\n"
                     "ip route add 10.0.0.0/8 dev ranet0 2>/dev/null\n"
                     "exit 0\n", "755")
        L += heredoc("/etc/systemd/system/ranet-lite.service",
                     "[Unit]\nDescription=ranet-lite leaf client (rw-lite)\n"
                     "After=network-online.target\nWants=network-online.target\n\n"
                     "[Service]\nExecStart=/usr/local/bin/ranet-lite -config /etc/ranet-lite/config.yaml\n"
                     "ExecStartPost=/usr/local/bin/ranet-lite-net.sh\n"
                     "Restart=on-failure\nRestartSec=5\n\n"
                     "[Install]\nWantedBy=multi-user.target\n")
        L += ["systemctl disable --now strongswan.service",
              "systemctl daemon-reload",
              "systemctl enable --now ranet-lite.service",
              "sleep 3; systemctl is-active ranet-lite.service"]
    L += [f"echo SETUP-DONE {name}", "exit"]
    return L


def lite_config():
    """ranet-lite config.yaml content (see the endpoint note inline)."""
    return (
        "organization: " + ORG + "\n"
        "common_name: " + LITE["name"] + "\n"
        "port: " + str(PORT) + "\n"
        # NOTE: exactly ONE local endpoint. ranet-lite binds one wildcard
        # UDP :port transport per local endpoint, so listing both registry
        # endpoints makes the second bind fail with "address already in
        # use" and the daemon crash-loops (found in Phase E, 2026-12-15).
        # The leaf is single-homed on WAN-A (serial 0) and dials both DCs
        # from there; the registry still carries both of its endpoints.
        "endpoints:\n"
        "  - serial_number: \"0\"\n"
        "    address_family: ip4\n"
        "private_key: /etc/ranet-lite/key.pem\n"
        "registry: /etc/ranet-lite/registry.json\n"
        "originate:\n"
        "  - \"" + LITE["prefix"] + "\"\n"
        # A fixed TUN name, so the external address/route helper
        # (ranet-lite-net.sh, run as the unit's ExecStartPost) can find
        # the device deterministically. ranet-lite never manages the
        # TUN's addresses or routes itself (upstream design).
        "tun: ranet0\n"
        "peers:\n"
        "  - common_name: dc1-edge\n"
        "  - common_name: dc2-edge\n"
        "babel:\n"
        "  hello_interval: 4s\n"
        "  update_interval: 16s\n")


def main():
    _selfcheck()
    reg = registry()
    with open(os.path.join(ROOT, "configs", "registry.json"), "w") as f:
        f.write(json.dumps(reg, indent=2) + "\n")
    all_names = list(EDGES) + ["wan-a", "wan-b"] + list(SERVERS) + list(HOSTS) + [LITE["name"]]
    for name in all_names:
        if name in EDGES:
            write_tree(name, node_files(name))
        script = full_script(name)
        out = os.path.join(ROOT, "hidden_files", "node-scripts", name + ".sh")
        with open(out, "w") as f:
            f.write("\n".join(script) + "\n")
        print("generated", name, len(script), "lines")
    # lite node's ranet-lite config (reference copy; the same content is
    # installed on the node by full_script's lite branch)
    lite_dir = os.path.join(ROOT, "configs", "nodes", LITE["name"])
    os.makedirs(lite_dir, exist_ok=True)
    lite_cfg = lite_config()
    with open(os.path.join(lite_dir, "config.yaml"), "w") as f:
        f.write(lite_cfg)
    print("registry + lite config written")

if __name__ == "__main__":
    main()
