#!/bin/sh
# Copies the app to an Ubuntu Touch phone over SSH, builds the .click there and installs it.
#   PHONE=phablet@10.15.19.82 PORT=8022 ./scripts/deploy-to-phone.sh
# Needs SSH access (USB rescue mode or developer mode) and passwordless sudo on the phone.
set -e
PHONE=${PHONE:?set PHONE=user@host}
PORT=${PORT:-22}
SSH="ssh -p $PORT"
cd "$(dirname "$0")/.."
$SSH "$PHONE" 'rm -rf ~/pcwatch-app ~/pcwatch.mojito_*.click; mkdir -p ~/pcwatch-app'
scp -P "$PORT" -r app/* "$PHONE:pcwatch-app/"
$SSH "$PHONE" 'cd ~ && chmod +x pcwatch-app/pcwatch.sh && click build pcwatch-app && echo | sudo -S click install --allow-unauthenticated --user=$(id -un) pcwatch.mojito_*_all.click'
mkdir -p dist
scp -P "$PORT" "$PHONE:pcwatch.mojito_*_all.click" dist/ || true
echo "Installed. Launch PC Watch from the app launcher."
