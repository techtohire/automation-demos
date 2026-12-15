echo SETUP-START dc2-srv
sudo -i
hostnamectl set-hostname dc2-srv
mkdir -p /etc/ranet /etc/ranet-lite /etc/bird /usr/local/bin /etc/systemd/network
cat > /etc/systemd/network/10-lan.network <<'RANET_EOF'
[Match]
MACAddress=0c:bd:e7:d6:00:00
[Network]
Address=10.2.0.10/24
Gateway=10.2.0.1
IPv6AcceptRA=false
[Link]
RequiredForOnline=no
RANET_EOF
cat > /etc/systemd/network/99-lo.network <<'RANET_EOF'
[Match]
Name=lo
[Network]
Address=10.100.0.10/32
RANET_EOF
systemctl restart systemd-networkd
#!sleep 3
ip -br addr
mkdir -p /srv/www
cat > /srv/www/index.html <<'RANET_EOF'
<!DOCTYPE html>
<html><head><title>DC2 Frankfurt</title></head>
<body><h1>DC2 Frankfurt</h1>
<p>This page is served by the application server in DC2 Frankfurt.</p>
<p>Service address: 10.100.0.10 (shared by both data centers)</p>
</body></html>
RANET_EOF
cat > /etc/systemd/system/appserver.service <<'RANET_EOF'
[Unit]
Description=Demo application server (python http.server)
After=network.target

[Service]
ExecStart=/usr/bin/python3 -m http.server 80 --directory /srv/www
Restart=always

[Install]
WantedBy=multi-user.target
RANET_EOF
systemctl daemon-reload
systemctl enable --now appserver.service
sleep 1; curl -s http://127.0.0.1/ | head -3
echo SETUP-DONE dc2-srv
exit
