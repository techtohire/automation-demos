sudo -i
cat > /usr/local/bin/ranet-ifaces.sh <<'RANET_EOF'
#!/bin/bash
# Create this node's ranet XFRM interfaces (deterministic if_ids,
# computed with ranet's own algorithm) and flag them multicast so
# BIRD's Babel will run on them. Idempotent.
ip link add xfrm16420815 type xfrm if_id 16420815 2>/dev/null
ip link set xfrm16420815 up multicast on
ip link add xfrm121765793 type xfrm if_id 121765793 2>/dev/null
ip link set xfrm121765793 up multicast on
ip link add xfrm206349605 type xfrm if_id 206349605 2>/dev/null
ip link set xfrm206349605 up multicast on
ip link add xfrm1031561089 type xfrm if_id 1031561089 2>/dev/null
ip link set xfrm1031561089 up multicast on
ip link add xfrm1120248896 type xfrm if_id 1120248896 2>/dev/null
ip link set xfrm1120248896 up multicast on
ip link add xfrm1235043064 type xfrm if_id 1235043064 2>/dev/null
ip link set xfrm1235043064 up multicast on
ip link add xfrm1485521091 type xfrm if_id 1485521091 2>/dev/null
ip link set xfrm1485521091 up multicast on
ip link add xfrm1761964327 type xfrm if_id 1761964327 2>/dev/null
ip link set xfrm1761964327 up multicast on
ip link add xfrm1950934970 type xfrm if_id 1950934970 2>/dev/null
ip link set xfrm1950934970 up multicast on
ip link add xfrm2044862749 type xfrm if_id 2044862749 2>/dev/null
ip link set xfrm2044862749 up multicast on
ip link add xfrm2195567686 type xfrm if_id 2195567686 2>/dev/null
ip link set xfrm2195567686 up multicast on
ip link add xfrm2358966729 type xfrm if_id 2358966729 2>/dev/null
ip link set xfrm2358966729 up multicast on
ip link add xfrm2629499111 type xfrm if_id 2629499111 2>/dev/null
ip link set xfrm2629499111 up multicast on
ip link add xfrm2635116715 type xfrm if_id 2635116715 2>/dev/null
ip link set xfrm2635116715 up multicast on
ip link add xfrm2747547425 type xfrm if_id 2747547425 2>/dev/null
ip link set xfrm2747547425 up multicast on
ip link add xfrm2921566374 type xfrm if_id 2921566374 2>/dev/null
ip link set xfrm2921566374 up multicast on
ip link add xfrm3347044116 type xfrm if_id 3347044116 2>/dev/null
ip link set xfrm3347044116 up multicast on
ip link add xfrm3510372750 type xfrm if_id 3510372750 2>/dev/null
ip link set xfrm3510372750 up multicast on
ip link add xfrm3634766534 type xfrm if_id 3634766534 2>/dev/null
ip link set xfrm3634766534 up multicast on
ip link add xfrm3725073205 type xfrm if_id 3725073205 2>/dev/null
ip link set xfrm3725073205 up multicast on
ip link add xfrm3992809717 type xfrm if_id 3992809717 2>/dev/null
ip link set xfrm3992809717 up multicast on
ip link add xfrm4067979374 type xfrm if_id 4067979374 2>/dev/null
ip link set xfrm4067979374 up multicast on
ip link add xfrm4085762900 type xfrm if_id 4085762900 2>/dev/null
ip link set xfrm4085762900 up multicast on
ip link add xfrm4220970761 type xfrm if_id 4220970761 2>/dev/null
ip link set xfrm4220970761 up multicast on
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
