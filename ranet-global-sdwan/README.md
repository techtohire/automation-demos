# Global SD-WAN with open-source ranet

A controller-less SD-WAN in a GNS3 lab: **ranet** turns one signed
`registry.json` into a full IKEv2/IPsec mesh in strongSwan, **babeld**
routes over the tunnels with Babel's RTT extension so every route's
metric is its measured latency, and **ranet-lite** joins as a stub
leaf. Six sites, two data centres sharing one anycast service prefix
(10.100.0.10), two transports, three proven failovers — no controller
anywhere.

- **[WALKTHROUGH.md](WALKTHROUGH.md)** — the full build: concepts,
  every config file line by line, real verification output, the three
  failover tests with convergence numbers, and a troubleshooting
  section covering every real defect the build hit (including the
  strongSwan ESP-in-UDP socket trap that silently made every tunnel
  one-way).
- **[DESIGN.md](DESIGN.md)** — the design document.
- **`gen_configs.py`** — the generator that emits every node's
  complete configuration (sites, latency matrix, org). It reads the
  org key from `hidden_files/orgkey.pem`.
- **`node-scripts/`** — the generated per-node setup scripts.
- **`configs/`** — the generated reference configs and the registry.

> **Keys:** the org keypair in this folder is **synthetic**, generated
> for publication so the demo is self-consistent and runnable. The
> real lab key was never published and exists only on the lab nodes.

Built and verified 2026-12-14/15 in GNS3 (21 nodes). Companion film:
"Global SD-WAN with Open-Source ranet" (Network Technician channel).
