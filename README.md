# automation-demos

The actual project files from my network automation videos —
published so you can read along, reuse them, and try the same
workflows in your own lab.

## GitLab + Ansible: Cisco IOS and NX-OS

Five hand-configured Cisco devices — an IOSv router, a CSR1000v, a
Catalyst 8000V, and two NX-OSv 9300 switches — are adopted into
GitLab as the source of truth: Ansible imports their running
configs as the baseline, a banner + SNMP location change is made on
a branch, the merge-request pipeline validates it with a dry run,
and the merge itself deploys it to all five devices and verifies it
on the devices.

- **Files:** [gitlab-ansible-cisco-ios-nxos](gitlab-ansible-cisco-ios-nxos/)
- **Video:** [Managing Cisco IOS and NX-OS with GitLab and Ansible — One Commit, Routers and Switches](https://youtu.be/mXa2tLE25I4)

The Cisco device images come from a Cisco Modeling Labs (CML)
subscription and are not included — you need your own CML
subscription to run the same devices.

## Global SD-WAN with open-source ranet

A controller-less SD-WAN in GNS3: ranet turns one signed
`registry.json` into a full IKEv2/IPsec mesh in strongSwan, babeld
routes over the tunnels with Babel's RTT extension (metric =
measured latency), and ranet-lite joins as a stub leaf. Six sites,
two data centres sharing one anycast service prefix, two transports,
and three measured failovers (DC failure, transport loss, latency
shift) — plus a troubleshooting section covering every real defect
the build hit.

- **Files:** [ranet-global-sdwan](ranet-global-sdwan/)
- **Start with:** [the walkthrough](ranet-global-sdwan/WALKTHROUGH.md)

The org keypair in the demo folder is synthetic, generated for
publication; the real lab key was never published.
