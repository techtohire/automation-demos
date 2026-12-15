echo SETUP-START sydney-host
sudo -i
hostnamectl set-hostname sydney-host
mkdir -p /etc/ranet /etc/ranet-lite /etc/bird /usr/local/bin /etc/systemd/network
cat > /etc/systemd/network/10-lan.network <<'RANET_EOF'
[Match]
MACAddress=0c:d7:d0:06:00:00
[Network]
Address=10.14.0.10/24
Gateway=10.14.0.1
IPv6AcceptRA=false
[Link]
RequiredForOnline=no
RANET_EOF
systemctl restart systemd-networkd
#!sleep 3
ip -br addr
echo SETUP-DONE sydney-host
exit
