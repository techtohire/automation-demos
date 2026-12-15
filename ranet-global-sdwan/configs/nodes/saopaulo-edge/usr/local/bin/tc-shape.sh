#!/bin/bash
iface_by_mac() {
  for d in /sys/class/net/*; do
    [ "$(cat $d/address 2>/dev/null)" = "$1" ] && basename $d && return
  done
}
# Per-peer latency shaping for saopaulo-edge (simulated geography).
# htb root, one class per peer, netem delay on the class, u32 filter
# on destination IP steers each peer's traffic into its class.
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
    tc filter add dev $IFACE protocol ip parent 1:0 prio $i u32 match ip dst $DST/32 flowid 1:$i
    i=$((i+1))
  done
}

IF_A=$(iface_by_mac 0c:9c:fe:66:00:00)
IF_B=$(iface_by_mac 0c:9c:fe:66:00:01)
shape $IF_A "198.51.100.11:55 198.51.100.12:92 198.51.100.13:65 198.51.100.15:100 198.51.100.16:110 198.51.100.17:50"
shape $IF_B "203.0.113.11:58 203.0.113.12:95 203.0.113.13:68 203.0.113.15:103 203.0.113.16:113 203.0.113.17:53"
