sudo -i
cat > /usr/local/bin/ranet-ifaces.sh <<'RANET_EOF'
#!/bin/bash
# Create this node's ranet XFRM interfaces (deterministic if_ids,
# computed with ranet's own algorithm) and flag them multicast so
# BIRD's Babel will run on them. Idempotent.
ip link add xfrm76778285 type xfrm if_id 76778285 2>/dev/null
ip link set xfrm76778285 up multicast on
ip link add xfrm153363161 type xfrm if_id 153363161 2>/dev/null
ip link set xfrm153363161 up multicast on
ip link add xfrm292287856 type xfrm if_id 292287856 2>/dev/null
ip link set xfrm292287856 up multicast on
ip link add xfrm650250734 type xfrm if_id 650250734 2>/dev/null
ip link set xfrm650250734 up multicast on
ip link add xfrm1018621266 type xfrm if_id 1018621266 2>/dev/null
ip link set xfrm1018621266 up multicast on
ip link add xfrm1318332917 type xfrm if_id 1318332917 2>/dev/null
ip link set xfrm1318332917 up multicast on
ip link add xfrm1341062988 type xfrm if_id 1341062988 2>/dev/null
ip link set xfrm1341062988 up multicast on
ip link add xfrm1380716662 type xfrm if_id 1380716662 2>/dev/null
ip link set xfrm1380716662 up multicast on
ip link add xfrm1391248427 type xfrm if_id 1391248427 2>/dev/null
ip link set xfrm1391248427 up multicast on
ip link add xfrm1750024496 type xfrm if_id 1750024496 2>/dev/null
ip link set xfrm1750024496 up multicast on
ip link add xfrm2152587668 type xfrm if_id 2152587668 2>/dev/null
ip link set xfrm2152587668 up multicast on
ip link add xfrm2219640888 type xfrm if_id 2219640888 2>/dev/null
ip link set xfrm2219640888 up multicast on
ip link add xfrm2238400097 type xfrm if_id 2238400097 2>/dev/null
ip link set xfrm2238400097 up multicast on
ip link add xfrm2476371902 type xfrm if_id 2476371902 2>/dev/null
ip link set xfrm2476371902 up multicast on
ip link add xfrm2519748827 type xfrm if_id 2519748827 2>/dev/null
ip link set xfrm2519748827 up multicast on
ip link add xfrm2860227077 type xfrm if_id 2860227077 2>/dev/null
ip link set xfrm2860227077 up multicast on
ip link add xfrm2968586510 type xfrm if_id 2968586510 2>/dev/null
ip link set xfrm2968586510 up multicast on
ip link add xfrm2982417442 type xfrm if_id 2982417442 2>/dev/null
ip link set xfrm2982417442 up multicast on
ip link add xfrm3355359577 type xfrm if_id 3355359577 2>/dev/null
ip link set xfrm3355359577 up multicast on
ip link add xfrm3390026214 type xfrm if_id 3390026214 2>/dev/null
ip link set xfrm3390026214 up multicast on
ip link add xfrm3576785602 type xfrm if_id 3576785602 2>/dev/null
ip link set xfrm3576785602 up multicast on
ip link add xfrm3756418603 type xfrm if_id 3756418603 2>/dev/null
ip link set xfrm3756418603 up multicast on
ip link add xfrm3893752293 type xfrm if_id 3893752293 2>/dev/null
ip link set xfrm3893752293 up multicast on
ip link add xfrm4290111426 type xfrm if_id 4290111426 2>/dev/null
ip link set xfrm4290111426 up multicast on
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
