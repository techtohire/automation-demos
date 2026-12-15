echo SETUP-START singapore-host
sudo -i
hostnamectl set-hostname singapore-host
mkdir -p /etc/ranet /etc/ranet-lite /etc/bird /usr/local/bin /etc/systemd/network
cat > /etc/systemd/network/10-lan.network <<'RANET_EOF'
[Match]
MACAddress=0c:29:c9:f6:00:00
[Network]
Address=10.13.0.10/24
Gateway=10.13.0.1
IPv6AcceptRA=false
[Link]
RequiredForOnline=no
RANET_EOF
systemctl restart systemd-networkd
#!sleep 3
ip -br addr
echo SETUP-DONE singapore-host
exit
