sudo -i
cat > /usr/local/bin/ranet-ifaces.sh <<'RANET_EOF'
#!/bin/bash
# Create this node's ranet XFRM interfaces (deterministic if_ids,
# computed with ranet's own algorithm) and flag them multicast so
# BIRD's Babel will run on them. Idempotent.
ip link add xfrm37834571 type xfrm if_id 37834571 2>/dev/null
ip link set xfrm37834571 up multicast on
ip link add xfrm307684608 type xfrm if_id 307684608 2>/dev/null
ip link set xfrm307684608 up multicast on
ip link add xfrm687894230 type xfrm if_id 687894230 2>/dev/null
ip link set xfrm687894230 up multicast on
ip link add xfrm744079098 type xfrm if_id 744079098 2>/dev/null
ip link set xfrm744079098 up multicast on
ip link add xfrm1127329182 type xfrm if_id 1127329182 2>/dev/null
ip link set xfrm1127329182 up multicast on
ip link add xfrm1522728640 type xfrm if_id 1522728640 2>/dev/null
ip link set xfrm1522728640 up multicast on
ip link add xfrm1771468004 type xfrm if_id 1771468004 2>/dev/null
ip link set xfrm1771468004 up multicast on
ip link add xfrm2197580959 type xfrm if_id 2197580959 2>/dev/null
ip link set xfrm2197580959 up multicast on
ip link add xfrm2246182519 type xfrm if_id 2246182519 2>/dev/null
ip link set xfrm2246182519 up multicast on
ip link add xfrm2735915621 type xfrm if_id 2735915621 2>/dev/null
ip link set xfrm2735915621 up multicast on
ip link add xfrm2932420848 type xfrm if_id 2932420848 2>/dev/null
ip link set xfrm2932420848 up multicast on
ip link add xfrm3015076182 type xfrm if_id 3015076182 2>/dev/null
ip link set xfrm3015076182 up multicast on
ip link add xfrm3107148897 type xfrm if_id 3107148897 2>/dev/null
ip link set xfrm3107148897 up multicast on
ip link add xfrm3270013691 type xfrm if_id 3270013691 2>/dev/null
ip link set xfrm3270013691 up multicast on
ip link add xfrm3367890252 type xfrm if_id 3367890252 2>/dev/null
ip link set xfrm3367890252 up multicast on
ip link add xfrm3452474228 type xfrm if_id 3452474228 2>/dev/null
ip link set xfrm3452474228 up multicast on
ip link add xfrm3509020457 type xfrm if_id 3509020457 2>/dev/null
ip link set xfrm3509020457 up multicast on
ip link add xfrm3662542877 type xfrm if_id 3662542877 2>/dev/null
ip link set xfrm3662542877 up multicast on
ip link add xfrm3796210998 type xfrm if_id 3796210998 2>/dev/null
ip link set xfrm3796210998 up multicast on
ip link add xfrm3864359497 type xfrm if_id 3864359497 2>/dev/null
ip link set xfrm3864359497 up multicast on
ip link add xfrm3905211364 type xfrm if_id 3905211364 2>/dev/null
ip link set xfrm3905211364 up multicast on
ip link add xfrm3922074292 type xfrm if_id 3922074292 2>/dev/null
ip link set xfrm3922074292 up multicast on
ip link add xfrm3977275592 type xfrm if_id 3977275592 2>/dev/null
ip link set xfrm3977275592 up multicast on
ip link add xfrm4223019145 type xfrm if_id 4223019145 2>/dev/null
ip link set xfrm4223019145 up multicast on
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
