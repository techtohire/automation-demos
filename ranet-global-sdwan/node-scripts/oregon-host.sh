echo SETUP-START oregon-host
sudo -i
hostnamectl set-hostname oregon-host
mkdir -p /etc/ranet /etc/ranet-lite /etc/bird /usr/local/bin /etc/systemd/network
cat > /etc/systemd/network/10-lan.network <<'RANET_EOF'
[Match]
MACAddress=0c:68:58:fb:00:00
[Network]
Address=10.11.0.10/24
Gateway=10.11.0.1
IPv6AcceptRA=false
[Link]
RequiredForOnline=no
RANET_EOF
systemctl restart systemd-networkd
#!sleep 3
ip -br addr
echo SETUP-DONE oregon-host
exit
