#!/usr/bin/env bash
# Runs ON THE INSTANCE as root at first boot (launch.sh passes it in through EC2 user-data).
# Expects this folder in /opt/code-box and the secrets in /etc/code-box.env.
# Output ends up in /var/log/cloud-init-output.log and in `aws ec2 get-console-output`.
set -euo pipefail

HOST=${HOST:?set HOST to the public hostname}
OPENCODE_VERSION=2.5.1
OPENCODE_SHA256=44fb9fb3de611c98ea42a1f5b5fc016952044f69afafd392b86f867b64291def   # linux-x64, from the GitHub release
SRC=/opt/code-box

if [ ! -f /swapfile ]; then
    fallocate -l 2G /swapfile
    chmod 600 /swapfile
    mkswap /swapfile >/dev/null
    swapon /swapfile
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

echo "== code-box: packages"
export DEBIAN_FRONTEND=noninteractive
apt-get -o DPkg::Lock::Timeout=300 update -q >/dev/null
apt-get -o DPkg::Lock::Timeout=300 install -y -q caddy git curl ripgrep python3-venv python3-pip build-essential >/dev/null
curl -fsSL https://deb.nodesource.com/setup_24.x | bash - >/dev/null
apt-get -o DPkg::Lock::Timeout=300 install -y -q nodejs >/dev/null

echo "== code-box: opencode $OPENCODE_VERSION"
T=$(mktemp -d)
curl -fsSL -o "$T/oc.tgz" "https://github.com/anomalyco/opencode/releases/download/v$OPENCODE_VERSION/opencode-linux-x64.tar.gz"
echo "$OPENCODE_SHA256  $T/oc.tgz" | sha256sum -c -
tar -xzf "$T/oc.tgz" -C "$T"
install -m 755 "$(find "$T" -type f -name opencode | head -1)" /usr/local/bin/opencode
rm -r "$T"

echo "== code-box: user dev + demo project"
# sudo without a password on purpose: the box is disposable and the agent may install packages
id -u dev >/dev/null 2>&1 || useradd --create-home --shell /bin/bash dev
echo 'dev ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/dev
chmod 440 /etc/sudoers.d/dev
P=/home/dev/projects/demo
install -d -o dev -g dev /home/dev/projects "$P" /home/dev/.config /home/dev/.config/opencode
install -o dev -g dev -m 644 "$SRC/opencode.json" /home/dev/.config/opencode/opencode.json
if [ ! -d "$P/.git" ]; then
    sudo -H -u dev git config --global user.name demo
    sudo -H -u dev git config --global user.email demo@localhost
    sudo -H -u dev git config --global init.defaultBranch main
    sudo -H -u dev git -C "$P" init -q
    sudo -H -u dev git -C "$P" commit -q --allow-empty -m "Empty project"
fi

echo "== code-box: services"
install -m 644 "$SRC/opencode.service" /etc/systemd/system/opencode.service
sed -e "s|{HOST}|$HOST|" "$SRC/Caddyfile" > /etc/caddy/Caddyfile
systemctl daemon-reload
systemctl enable opencode caddy
systemctl restart opencode caddy

echo "== code-box: first task (proves key + model, puts the demo project on the home screen)"
for _ in $(seq 1 30); do
    curl -s -o /dev/null http://127.0.0.1:4096/ && break
    sleep 1
done
set -a
. /etc/code-box.env
set +a
sudo -H -u dev --preserve-env=OPENCODE_PASSWORD env -C "$P" timeout 120 \
    opencode run --server http://127.0.0.1:4096 --title "Hello from the box" \
    "Create hello.py that prints a one-line greeting, run it, and report the output." </dev/null
echo "== code-box: READY"
