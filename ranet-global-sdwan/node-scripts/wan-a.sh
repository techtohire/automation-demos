echo SETUP-START wan-a
sudo -i
hostnamectl set-hostname wan-a
mkdir -p /etc/ranet /etc/ranet-lite /etc/bird /usr/local/bin /etc/systemd/network
cat > /etc/systemd/network/10-br0.netdev <<'RANET_EOF'
[NetDev]
Name=br0
Kind=bridge

[Bridge]
STP=false
RANET_EOF
cat > /etc/systemd/network/20-brport.network <<'RANET_EOF'
[Match]
MACAddress=0c:90:4b:b5:00:00
[Network]
Bridge=br0
[Link]
RequiredForOnline=no
RANET_EOF
cat > /etc/systemd/network/21-brport.network <<'RANET_EOF'
[Match]
MACAddress=0c:90:4b:b5:00:01
[Network]
Bridge=br0
[Link]
RequiredForOnline=no
RANET_EOF
cat > /etc/systemd/network/22-brport.network <<'RANET_EOF'
[Match]
MACAddress=0c:90:4b:b5:00:02
[Network]
Bridge=br0
[Link]
RequiredForOnline=no
RANET_EOF
cat > /etc/systemd/network/23-brport.network <<'RANET_EOF'
[Match]
MACAddress=0c:90:4b:b5:00:03
[Network]
Bridge=br0
[Link]
RequiredForOnline=no
RANET_EOF
cat > /etc/systemd/network/24-brport.network <<'RANET_EOF'
[Match]
MACAddress=0c:90:4b:b5:00:04
[Network]
Bridge=br0
[Link]
RequiredForOnline=no
RANET_EOF
cat > /etc/systemd/network/25-brport.network <<'RANET_EOF'
[Match]
MACAddress=0c:90:4b:b5:00:05
[Network]
Bridge=br0
[Link]
RequiredForOnline=no
RANET_EOF
cat > /etc/systemd/network/26-brport.network <<'RANET_EOF'
[Match]
MACAddress=0c:90:4b:b5:00:06
[Network]
Bridge=br0
[Link]
RequiredForOnline=no
RANET_EOF
cat > /etc/systemd/network/30-br0.network <<'RANET_EOF'
[Match]
Name=br0
[Network]
Address=198.51.100.1/24
[Link]
RequiredForOnline=no
RANET_EOF
systemctl restart systemd-networkd
#!sleep 3
ip -br addr
echo SETUP-DONE wan-a
exit
