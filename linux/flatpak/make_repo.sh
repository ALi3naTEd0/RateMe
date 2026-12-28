#!/bin/sh
# Turns a Flatpak bundle into a repository that Flatpak can install and update
# the app from. Usage: make_repo.sh <bundle> <folder of the website> <its URL>
#
# Signs with the only secret key of the GnuPG home.
set -eu

bundle=$1
site=$2
url=$3
id=com.ali3nated0.rateme
repo="$site/flatpak"

key=$(gpg --batch --list-secret-keys --with-colons | awk -F: '$1 == "fpr" { print $10; exit }')
test -n "$key" || { echo "There is no key to sign with" >&2; exit 1; }

mkdir -p "$repo"
ostree init --repo="$repo" --mode=archive-z2
flatpak build-import-bundle --no-update-summary --gpg-sign="$key" "$repo" "$bundle"
flatpak build-update-repo --gpg-sign="$key" --generate-static-deltas \
  --title="Rate Me!" --homepage="$url" "$repo"

cat > "$site/rateme.flatpakref" <<EOF
[Flatpak Ref]
Name=$id
Branch=master
Title=Rate Me!
IsRuntime=false
Url=$url/flatpak/
SuggestRemoteName=rateme
Homepage=$url/
RuntimeRepo=https://flathub.org/repo/flathub.flatpakrepo
GPGKey=$(gpg --batch --export "$key" | base64 -w0)
EOF
