echo SETUP-START rw-lite
sudo -i
hostnamectl set-hostname rw-lite
mkdir -p /etc/ranet /etc/ranet-lite /etc/bird /usr/local/bin /etc/systemd/network
cat > /etc/systemd/network/10-wana.network <<'RANET_EOF'
[Match]
MACAddress=0c:d8:3c:99:00:00
[Network]
Address=198.51.100.17/24
IPv6AcceptRA=false
[Link]
RequiredForOnline=no
RANET_EOF
cat > /etc/systemd/network/11-wanb.network <<'RANET_EOF'
[Match]
MACAddress=0c:d8:3c:99:00:01
[Network]
Address=203.0.113.17/24
IPv6AcceptRA=false
[Link]
RequiredForOnline=no
RANET_EOF
systemctl restart systemd-networkd
#!sleep 3
ip -br addr
mkdir -p /etc/ranet-lite
cat > /etc/ranet-lite/config.yaml <<'RANET_EOF'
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
RANET_EOF
cat > /etc/ranet-lite/registry.json <<'RANET_EOF'
[
  {
    "public_key": "-----BEGIN PUBLIC KEY-----\nMCowBQYDK2VwAyEAPvVSrphSo9j1yAO4CnmxNnRs2TMVro3pCMx2mBHIYdo=\n-----END PUBLIC KEY-----",
    "organization": "tth-sdwan",
    "nodes": [
      {
        "common_name": "dc1-edge",
        "endpoints": [
          {
            "serial_number": "0",
            "address_family": "ip4",
            "address": "198.51.100.11",
            "port": 13000
          },
          {
            "serial_number": "1",
            "address_family": "ip4",
            "address": "203.0.113.11",
            "port": 13000
          }
        ]
      },
      {
        "common_name": "dc2-edge",
        "endpoints": [
          {
            "serial_number": "0",
            "address_family": "ip4",
            "address": "198.51.100.12",
            "port": 13000
          },
          {
            "serial_number": "1",
            "address_family": "ip4",
            "address": "203.0.113.12",
            "port": 13000
          }
        ]
      },
      {
        "common_name": "oregon-edge",
        "endpoints": [
          {
            "serial_number": "0",
            "address_family": "ip4",
            "address": "198.51.100.13",
            "port": 13000
          },
          {
            "serial_number": "1",
            "address_family": "ip4",
            "address": "203.0.113.13",
            "port": 13000
          }
        ]
      },
      {
        "common_name": "saopaulo-edge",
        "endpoints": [
          {
            "serial_number": "0",
            "address_family": "ip4",
            "address": "198.51.100.14",
            "port": 13000
          },
          {
            "serial_number": "1",
            "address_family": "ip4",
            "address": "203.0.113.14",
            "port": 13000
          }
        ]
      },
      {
        "common_name": "singapore-edge",
        "endpoints": [
          {
            "serial_number": "0",
            "address_family": "ip4",
            "address": "198.51.100.15",
            "port": 13000
          },
          {
            "serial_number": "1",
            "address_family": "ip4",
            "address": "203.0.113.15",
            "port": 13000
          }
        ]
      },
      {
        "common_name": "sydney-edge",
        "endpoints": [
          {
            "serial_number": "0",
            "address_family": "ip4",
            "address": "198.51.100.16",
            "port": 13000
          },
          {
            "serial_number": "1",
            "address_family": "ip4",
            "address": "203.0.113.16",
            "port": 13000
          }
        ]
      },
      {
        "common_name": "rw-lite",
        "endpoints": [
          {
            "serial_number": "0",
            "address_family": "ip4",
            "address": "198.51.100.17",
            "port": 13000
          },
          {
            "serial_number": "1",
            "address_family": "ip4",
            "address": "203.0.113.17",
            "port": 13000
          }
        ]
      }
    ]
  }
]
RANET_EOF
cat > /etc/ranet-lite/key.pem <<'RANET_EOF'
-----BEGIN PRIVATE KEY-----
MC4CAQAwBQYDK2VwBCIEINMsjakdwlcVwgrvfKzMi5QiG6Mi2daoA+rinO63STC5
-----END PRIVATE KEY-----
RANET_EOF
chmod 600 /etc/ranet-lite/key.pem
cat > /usr/local/bin/ranet-lite-net.sh <<'RANET_EOF'
#!/bin/bash
for i in $(seq 1 30); do ip link show ranet0 >/dev/null 2>&1 && break; sleep 1; done
ip addr add 10.66.0.5/32 dev ranet0 2>/dev/null
ip link set ranet0 up
ip route add 10.0.0.0/8 dev ranet0 2>/dev/null
exit 0
RANET_EOF
chmod 755 /usr/local/bin/ranet-lite-net.sh
cat > /etc/systemd/system/ranet-lite.service <<'RANET_EOF'
[Unit]
Description=ranet-lite leaf client (rw-lite)
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/ranet-lite -config /etc/ranet-lite/config.yaml
ExecStartPost=/usr/local/bin/ranet-lite-net.sh
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
RANET_EOF
systemctl disable --now strongswan.service
systemctl daemon-reload
systemctl enable --now ranet-lite.service
sleep 3; systemctl is-active ranet-lite.service
echo SETUP-DONE rw-lite
exit
