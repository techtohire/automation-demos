# GitLab + Ansible for Cisco IOS and NX-OS — brownfield adoption demo

The exact project files from the video **"Managing Cisco IOS and NX-OS
with GitLab and Ansible — One Commit, Routers and Switches"**:

- Video: https://youtu.be/mXa2tLE25I4
- Original project: `netops/cisco-configs` on a self-hosted GitLab CE instance

The story is *brownfield adoption*: five Cisco devices that were
configured by hand first are brought under Git control without
rebuilding them. Ansible imports their running configurations, that
import is committed as the adopted baseline, and from then on GitLab
is the source of truth — a change is edited on a branch, validated by
the pipeline in a merge request, and rolled out to all five devices
by the merge itself.

## The five devices

| Host | Device | OS family in Ansible |
|------|--------|----------------------|
| `r1` | Cisco IOSv router | `cisco.ios.ios` |
| `r2` | Cisco CSR1000v router | `cisco.ios.ios` (IOS XE) |
| `r3` | Cisco Catalyst 8000V router | `cisco.ios.ios` (IOS XE) |
| `sw1` | Cisco NX-OSv 9300 switch | `cisco.nxos.nxos` |
| `sw2` | Cisco NX-OSv 9300 switch | `cisco.nxos.nxos` |

In the lab the devices are reached through SSH relays, which is why
`inventory.ini` points every host at the same relay address
(192.168.122.1) on ports 2201-2205. In your own network you would
point the inventory at the devices directly.

> The Cisco images these devices run on come from a **Cisco Modeling
> Labs (CML) subscription**. They are not distributed with this
> repository — you need your own CML subscription to get the images.

## How the flow uses these files

1. **Configure by hand.** The five devices are set up the traditional
   way first (hostnames, interfaces, OSPF, SSH) — that hand-built
   state is the starting point.
2. **Import.** `import_configs.yml` runs `show running-config` on
   every device (`ios_command` / `nxos_command`) and saves the output
   to `configs/<host>.cfg`.
3. **Adopt.** That import is committed. The commit on `main` is the
   adopted baseline — Git now describes the network as it already
   exists. (The very first push is deliberately validate-only; see
   `.gitlab-ci.yml`.)
4. **Change on a branch.** The change itself lives in
   `group_vars/all.yml`: a login banner (`banner_motd`) and an SNMP
   location (`snmp_location`). Editing those two values on a branch
   and opening a merge request is the whole change process.
5. **Validate.** The pipeline's `validate` job syntax-checks
   `deploy_change.yml` and runs it with `--check` against the real
   devices — a dry run that changes nothing.
6. **Merge = deploy.** Merging to `main` runs the `deploy` job:
   `deploy_change.yml` applies the banner and SNMP location with
   `ios_config` / `nxos_config` (saving the running config only when
   a device actually changed), then `verify.yml` reads the banner and
   location back on each device and asserts they are really there.

## File by file

- **`inventory.ini`** — the device list. An `[ios]` group (r1, r2,
  r3) and an `[nxos]` group (sw1, sw2), the relay host/port for each
  device, the `network_cli` connection and OS type per group, the
  `netops` user, and enable-mode become. `r1` is pinned to
  `ansible_network_cli_ssh_type=paramiko` because the old IOSv SSH
  server only offers legacy key-exchange algorithms.
- **`ansible.cfg`** — project Ansible settings: host key checking off
  (a throwaway lab), retry files off, and 60-second connect/command
  timeouts for slow virtual devices.
- **`group_vars/all.yml`** — variables for every host. Two jobs: the
  device password, which is *never* committed — it is read from the
  `CISCO_PASSWORD` environment variable locally and from the
  project's CI/CD variable of the same name in the pipeline — and
  the change being rolled out (`banner_motd`, `snmp_location`).
- **`import_configs.yml`** — the adoption playbook from step 2: one
  play for IOS/IOS XE, one for NX-OS, each reading the running config
  and writing it to `configs/<host>.cfg` on the controller.
- **`deploy_change.yml`** — the rollout playbook: sets the banner and
  the SNMP location from `group_vars` on both OS families, with
  `save_when: modified` so devices are only written when something
  actually changed.
- **`verify.yml`** — the proof playbook: asks each device for its
  banner and SNMP location and fails the pipeline if either is
  missing.
- **`.gitlab-ci.yml`** — the pipeline. `validate` runs on merge
  requests and branch pushes (syntax check + `--check` dry run);
  `deploy` runs only when a change merges into `main`, and is
  skipped for the very first push (the adoption baseline) by checking
  for an all-zero `CI_COMMIT_BEFORE_SHA`. Both jobs run in the
  `ansible-ci:c1` image.
- **`ci-image/Dockerfile`** — the recipe for that CI image:
  ansible-core 2.21.6 with the `cisco.ios`, `cisco.nxos` and
  `ansible.netcommon` collections, and paramiko 2.12 for the legacy
  IOS SSH algorithms.
- **`configs/r1.cfg`, `r2.cfg`, `r3.cfg`, `sw1.cfg`, `sw2.cfg`** —
  the adopted baselines: each device's running configuration
  exactly as `import_configs.yml` pulled it after the hand
  configuration. The banner and SNMP location from the merged change
  are applied by the deploy playbook; they are not back-edited into
  these baseline files.

## Redactions

This repository is public, so the published copies of the device
configs were scrubbed: enable-secret and username password hashes
(IOS type 9, NX-OS type 5), NX-OS SNMPv3 localized keys, and the
device certificate bodies were replaced with `REDACTED` or a removal
note. Everything else — structure, addressing, usernames — is as it
was in the lab. The device password itself was never in the project:
it comes from the `CISCO_PASSWORD` CI/CD variable, as described
above.

---

## Original project README (from the GitLab project, verbatim)

# cisco-configs

Ansible + GitLab source of truth for the five Cisco devices
in the lab: three routers (R1 IOS, R2 IOS XE, R3 IOS XE) and
two Nexus switches (SW1, SW2 NX-OS).

The devices were configured by hand first. Their running
configs were then imported with `import_configs.yml` and
committed under `configs/` - that commit is the adopted
baseline. From then on, changes are made here:

1. Edit `group_vars/all.yml` on a branch.
2. Open a merge request - the pipeline validates the change
   (syntax check + `--check` dry run against the devices).
3. Merge - the pipeline applies the change to every device
   and verifies it on the devices themselves.

The device password is never committed: it comes from the
`CISCO_PASSWORD` CI/CD variable (and from the same-named
environment variable when running the playbooks by hand).

The Cisco images the lab devices run on come from a Cisco
Modeling Labs (CML) subscription; they are not distributed
with this repository.
