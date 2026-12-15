sudo -i
cat > /usr/local/bin/ranet-ifaces.sh <<'RANET_EOF'
#!/bin/bash
# Create this node's ranet XFRM interfaces (deterministic if_ids,
# computed with ranet's own algorithm) and flag them multicast so
# BIRD's Babel will run on them. Idempotent.
ip link add xfrm14021416 type xfrm if_id 14021416 2>/dev/null
ip link set xfrm14021416 up multicast on
ip link add xfrm46805840 type xfrm if_id 46805840 2>/dev/null
ip link set xfrm46805840 up multicast on
ip link add xfrm168421184 type xfrm if_id 168421184 2>/dev/null
ip link set xfrm168421184 up multicast on
ip link add xfrm180163737 type xfrm if_id 180163737 2>/dev/null
ip link set xfrm180163737 up multicast on
ip link add xfrm188584152 type xfrm if_id 188584152 2>/dev/null
ip link set xfrm188584152 up multicast on
ip link add xfrm254642401 type xfrm if_id 254642401 2>/dev/null
ip link set xfrm254642401 up multicast on
ip link add xfrm328204237 type xfrm if_id 328204237 2>/dev/null
ip link set xfrm328204237 up multicast on
ip link add xfrm712450727 type xfrm if_id 712450727 2>/dev/null
ip link set xfrm712450727 up multicast on
ip link add xfrm901981277 type xfrm if_id 901981277 2>/dev/null
ip link set xfrm901981277 up multicast on
ip link add xfrm915586206 type xfrm if_id 915586206 2>/dev/null
ip link set xfrm915586206 up multicast on
ip link add xfrm1254455030 type xfrm if_id 1254455030 2>/dev/null
ip link set xfrm1254455030 up multicast on
ip link add xfrm1928271014 type xfrm if_id 1928271014 2>/dev/null
ip link set xfrm1928271014 up multicast on
ip link add xfrm2052003290 type xfrm if_id 2052003290 2>/dev/null
ip link set xfrm2052003290 up multicast on
ip link add xfrm2073267916 type xfrm if_id 2073267916 2>/dev/null
ip link set xfrm2073267916 up multicast on
ip link add xfrm2163028013 type xfrm if_id 2163028013 2>/dev/null
ip link set xfrm2163028013 up multicast on
ip link add xfrm2355888410 type xfrm if_id 2355888410 2>/dev/null
ip link set xfrm2355888410 up multicast on
ip link add xfrm2618348920 type xfrm if_id 2618348920 2>/dev/null
ip link set xfrm2618348920 up multicast on
ip link add xfrm2813204526 type xfrm if_id 2813204526 2>/dev/null
ip link set xfrm2813204526 up multicast on
ip link add xfrm3240782045 type xfrm if_id 3240782045 2>/dev/null
ip link set xfrm3240782045 up multicast on
ip link add xfrm3309457571 type xfrm if_id 3309457571 2>/dev/null
ip link set xfrm3309457571 up multicast on
ip link add xfrm3441036842 type xfrm if_id 3441036842 2>/dev/null
ip link set xfrm3441036842 up multicast on
ip link add xfrm3458950752 type xfrm if_id 3458950752 2>/dev/null
ip link set xfrm3458950752 up multicast on
ip link add xfrm3789356383 type xfrm if_id 3789356383 2>/dev/null
ip link set xfrm3789356383 up multicast on
ip link add xfrm3913879832 type xfrm if_id 3913879832 2>/dev/null
ip link set xfrm3913879832 up multicast on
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
