echo SETUP-START saopaulo-host
sudo -i
hostnamectl set-hostname saopaulo-host
mkdir -p /etc/ranet /etc/ranet-lite /etc/bird /usr/local/bin /etc/systemd/network
cat > /etc/systemd/network/10-lan.network <<'RANET_EOF'
[Match]
MACAddress=0c:be:ab:2b:00:00
[Network]
Address=10.12.0.10/24
Gateway=10.12.0.1
IPv6AcceptRA=false
[Link]
RequiredForOnline=no
RANET_EOF
systemctl restart systemd-networkd
#!sleep 3
ip -br addr
echo SETUP-DONE saopaulo-host
exit
