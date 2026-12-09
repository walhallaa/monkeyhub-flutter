#!/usr/bin/env bash
# Copies this Mac's deploy keys into the repo's GitHub Actions secrets, so
# .github/workflows/release.yml can run deploy.sh on Blacksmith runners exactly
# as it runs here. Re-run whenever a key changes. Nothing is printed.
#
#   ./tool/ci_secrets.sh
set -euo pipefail
cd "$(dirname "$0")/.."
R="$(gh repo view --json nameWithOwner -q .nameWithOwner)"

kid=$(grep '^APP_STORE_CONNECT_KEY_ID=' .env.local | cut -d= -f2- | tr -d "\"' ")
p8="$HOME/.appstoreconnect/private_keys/TeamMuratCanKoc/AuthKey_$kid.p8"
play="$HOME/keystores/monkeyhub-play-key.json"
jks="$HOME/keystores/monkeyhub_upload.jks"
vm="$HOME/Documents/BelesMakinem/BelesAmpere.key"

for f in env.local .env.local backend/.env.local android/key.properties "$p8" "$play" "$jks" "$vm"; do
  [ -f "$f" ] || { echo "❌ missing $f"; exit 1; }
done

gh secret set ENV_LOCAL              -R "$R" < env.local
gh secret set DEPLOY_ENV_LOCAL       -R "$R" < .env.local
gh secret set BACKEND_ENV_LOCAL      -R "$R" < backend/.env.local
gh secret set ASC_P8                 -R "$R" < "$p8"
gh secret set PLAY_JSON              -R "$R" < "$play"
gh secret set ANDROID_KEY_PROPERTIES -R "$R" < android/key.properties
base64 -i "$jks" | gh secret set ANDROID_KEYSTORE_B64 -R "$R"
gh secret set VM_SSH_KEY             -R "$R" < "$vm"

echo "✅ secrets set on $R:"
gh secret list -R "$R" | cut -f1 | sed 's/^/   /'
