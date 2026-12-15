sudo -i
cat > /usr/local/bin/ranet-ifaces.sh <<'RANET_EOF'
#!/bin/bash
# Create this node's ranet XFRM interfaces (deterministic if_ids,
# computed with ranet's own algorithm) and flag them multicast so
# BIRD's Babel will run on them. Idempotent.
ip link add xfrm88682024 type xfrm if_id 88682024 2>/dev/null
ip link set xfrm88682024 up multicast on
ip link add xfrm382413706 type xfrm if_id 382413706 2>/dev/null
ip link set xfrm382413706 up multicast on
ip link add xfrm780504585 type xfrm if_id 780504585 2>/dev/null
ip link set xfrm780504585 up multicast on
ip link add xfrm1441417047 type xfrm if_id 1441417047 2>/dev/null
ip link set xfrm1441417047 up multicast on
ip link add xfrm1699814388 type xfrm if_id 1699814388 2>/dev/null
ip link set xfrm1699814388 up multicast on
ip link add xfrm1942549883 type xfrm if_id 1942549883 2>/dev/null
ip link set xfrm1942549883 up multicast on
ip link add xfrm2032303520 type xfrm if_id 2032303520 2>/dev/null
ip link set xfrm2032303520 up multicast on
ip link add xfrm2089860218 type xfrm if_id 2089860218 2>/dev/null
ip link set xfrm2089860218 up multicast on
ip link add xfrm2115365928 type xfrm if_id 2115365928 2>/dev/null
ip link set xfrm2115365928 up multicast on
ip link add xfrm2176617584 type xfrm if_id 2176617584 2>/dev/null
ip link set xfrm2176617584 up multicast on
ip link add xfrm2194466357 type xfrm if_id 2194466357 2>/dev/null
ip link set xfrm2194466357 up multicast on
ip link add xfrm2389119260 type xfrm if_id 2389119260 2>/dev/null
ip link set xfrm2389119260 up multicast on
ip link add xfrm2519288765 type xfrm if_id 2519288765 2>/dev/null
ip link set xfrm2519288765 up multicast on
ip link add xfrm2923831674 type xfrm if_id 2923831674 2>/dev/null
ip link set xfrm2923831674 up multicast on
ip link add xfrm3053003570 type xfrm if_id 3053003570 2>/dev/null
ip link set xfrm3053003570 up multicast on
ip link add xfrm3231753813 type xfrm if_id 3231753813 2>/dev/null
ip link set xfrm3231753813 up multicast on
ip link add xfrm3287048426 type xfrm if_id 3287048426 2>/dev/null
ip link set xfrm3287048426 up multicast on
ip link add xfrm3532976862 type xfrm if_id 3532976862 2>/dev/null
ip link set xfrm3532976862 up multicast on
ip link add xfrm3603725733 type xfrm if_id 3603725733 2>/dev/null
ip link set xfrm3603725733 up multicast on
ip link add xfrm3607185518 type xfrm if_id 3607185518 2>/dev/null
ip link set xfrm3607185518 up multicast on
ip link add xfrm3649492232 type xfrm if_id 3649492232 2>/dev/null
ip link set xfrm3649492232 up multicast on
ip link add xfrm3743064528 type xfrm if_id 3743064528 2>/dev/null
ip link set xfrm3743064528 up multicast on
ip link add xfrm3972589883 type xfrm if_id 3972589883 2>/dev/null
ip link set xfrm3972589883 up multicast on
ip link add xfrm4048596471 type xfrm if_id 4048596471 2>/dev/null
ip link set xfrm4048596471 up multicast on
RANET_EOF
chmod 755 /usr/local/bin/ranet-ifaces.sh
cat > /etc/systemd/system/ranet-ifaces.service <<'RANET_EOF'
[Unit]
Description=Create ranet XFRM interfaces
After=systemd-networkd.service
Before=ranet.service strongswan.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/bin/ranet-ifaces.sh

[Install]
WantedBy=multi-user.target
RANET_EOF
cat > /etc/systemd/system/ranet.service <<'RANET_EOF'
[Unit]
Description=ranet SD-WAN mesh reconciler
After=strongswan.service systemd-networkd.service ranet-ifaces.service
Wants=strongswan.service ranet-ifaces.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/bin/ranet -c /etc/ranet/config.json -r /etc/ranet/registry.json -k /etc/ranet/key.pem up
ExecStop=/usr/local/bin/ranet -c /etc/ranet/config.json -r /etc/ranet/registry.json -k /etc/ranet/key.pem down

[Install]
WantedBy=multi-user.target
RANET_EOF
systemctl daemon-reload
systemctl enable ranet-ifaces.service
systemctl start ranet-ifaces.service
systemctl is-active ranet-ifaces.service
echo IFACES-INSTALLED
exit
