sudo -i
cat > /usr/local/bin/ranet-ifaces.sh <<'RANET_EOF'
#!/bin/bash
# Create this node's ranet XFRM interfaces (deterministic if_ids,
# computed with ranet's own algorithm) and flag them multicast so
# BIRD's Babel will run on them. Idempotent.
ip link add xfrm114346551 type xfrm if_id 114346551 2>/dev/null
ip link set xfrm114346551 up multicast on
ip link add xfrm337476239 type xfrm if_id 337476239 2>/dev/null
ip link set xfrm337476239 up multicast on
ip link add xfrm389950087 type xfrm if_id 389950087 2>/dev/null
ip link set xfrm389950087 up multicast on
ip link add xfrm416498706 type xfrm if_id 416498706 2>/dev/null
ip link set xfrm416498706 up multicast on
ip link add xfrm498302517 type xfrm if_id 498302517 2>/dev/null
ip link set xfrm498302517 up multicast on
ip link add xfrm771449226 type xfrm if_id 771449226 2>/dev/null
ip link set xfrm771449226 up multicast on
ip link add xfrm804074656 type xfrm if_id 804074656 2>/dev/null
ip link set xfrm804074656 up multicast on
ip link add xfrm902815793 type xfrm if_id 902815793 2>/dev/null
ip link set xfrm902815793 up multicast on
ip link add xfrm1046009324 type xfrm if_id 1046009324 2>/dev/null
ip link set xfrm1046009324 up multicast on
ip link add xfrm1060896849 type xfrm if_id 1060896849 2>/dev/null
ip link set xfrm1060896849 up multicast on
ip link add xfrm1593957198 type xfrm if_id 1593957198 2>/dev/null
ip link set xfrm1593957198 up multicast on
ip link add xfrm1694433041 type xfrm if_id 1694433041 2>/dev/null
ip link set xfrm1694433041 up multicast on
ip link add xfrm2134864446 type xfrm if_id 2134864446 2>/dev/null
ip link set xfrm2134864446 up multicast on
ip link add xfrm2213857977 type xfrm if_id 2213857977 2>/dev/null
ip link set xfrm2213857977 up multicast on
ip link add xfrm2280874399 type xfrm if_id 2280874399 2>/dev/null
ip link set xfrm2280874399 up multicast on
ip link add xfrm2344485650 type xfrm if_id 2344485650 2>/dev/null
ip link set xfrm2344485650 up multicast on
ip link add xfrm2468481122 type xfrm if_id 2468481122 2>/dev/null
ip link set xfrm2468481122 up multicast on
ip link add xfrm2562227934 type xfrm if_id 2562227934 2>/dev/null
ip link set xfrm2562227934 up multicast on
ip link add xfrm2695723492 type xfrm if_id 2695723492 2>/dev/null
ip link set xfrm2695723492 up multicast on
ip link add xfrm3116777980 type xfrm if_id 3116777980 2>/dev/null
ip link set xfrm3116777980 up multicast on
ip link add xfrm3270994182 type xfrm if_id 3270994182 2>/dev/null
ip link set xfrm3270994182 up multicast on
ip link add xfrm3443113471 type xfrm if_id 3443113471 2>/dev/null
ip link set xfrm3443113471 up multicast on
ip link add xfrm3713975842 type xfrm if_id 3713975842 2>/dev/null
ip link set xfrm3713975842 up multicast on
ip link add xfrm4037371967 type xfrm if_id 4037371967 2>/dev/null
ip link set xfrm4037371967 up multicast on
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
