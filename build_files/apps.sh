#!/usr/bin/env bash
# Claude (Desktop + Code) и Google Antigravity (приложение + CLI agy).
# Всё берётся из официальных источников и проверяется перед установкой.
# Версии — самые свежие на момент сборки; обновляются вместе с образом.
set -euxo pipefail

WORK="$(mktemp -d)"
export GNUPGHOME="$WORK/gnupg"; mkdir -m 700 "$GNUPGHOME"

# Ключ подписи Anthropic (один и тот же для Claude Code и Claude Desktop).
ANTHROPIC_FPR="31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE"

# Распаковка .deb без dpkg: ar-архив, нужен только data.tar.*
deb_extract() {  # deb_extract <file.deb> <dest>
  python3 - "$1" "$2" <<'EOF'
import sys, tarfile, io
data = open(sys.argv[1], 'rb').read()
assert data[:8] == b'!<arch>\n', 'not an ar archive'
pos = 8
while pos < len(data):
    name = data[pos:pos+16].decode().strip().rstrip('/')
    size = int(data[pos+48:pos+58].decode().strip())
    body = data[pos+60:pos+60+size]
    if name.startswith('data.tar'):
        with tarfile.open(fileobj=io.BytesIO(body)) as t:
            t.extractall(sys.argv[2], filter='fully_trusted')
        break
    pos += 60 + size + (size % 2)
else:
    sys.exit('data.tar not found')
EOF
}

# ============================================================================
# Claude Code — официальный dnf-репозиторий Anthropic
# ============================================================================
curl -fsSL -o "$WORK/claude.asc" https://downloads.claude.ai/keys/claude-code.asc
gpg --show-keys --with-colons "$WORK/claude.asc" | grep -q "^fpr:::::::::${ANTHROPIC_FPR}:" \
  || { echo "Ключ Anthropic не совпал с ожидаемым отпечатком"; exit 1; }
rpm --import "$WORK/claude.asc"
cat > /etc/yum.repos.d/_claude-code.repo <<EOF
[claude-code]
name=Claude Code
baseurl=https://downloads.claude.ai/claude-code/rpm/stable
enabled=1
gpgcheck=1
gpgkey=file://$WORK/claude.asc
EOF
dnf -y install claude-code
rm -f /etc/yum.repos.d/_claude-code.repo

# ============================================================================
# Claude Desktop — официальный apt-репозиторий Anthropic (только .deb),
# проверка: подпись InRelease -> SHA256 списка пакетов -> SHA256 .deb
# ============================================================================
dnf -y install \
  gtk3 libnotify nss xdg-utils at-spi2-core libdrm mesa-libgbm libxcb libsecret \
  glib2 libXtst libuuid pipewire-libs xdg-desktop-portal alsa-lib \
  libayatana-appindicator-gtk3 bubblewrap socat openssh-clients \
  qemu-system-x86-core edk2-ovmf virtiofsd python3
# gnome-keyring здесь не нужен: в KDE пароли хранит KWallet, а два хранилища конфликтуют.

CD_REPO=https://downloads.claude.ai/claude-desktop/apt/stable
curl -fsSL -o "$WORK/cd.asc" https://downloads.claude.ai/claude-desktop/key.asc
gpg --show-keys --with-colons "$WORK/cd.asc" | grep -q "^fpr:::::::::${ANTHROPIC_FPR}:" \
  || { echo "Ключ Claude Desktop не совпал с ожидаемым отпечатком"; exit 1; }
gpg --dearmor -o "$WORK/cd.gpg" "$WORK/cd.asc"
curl -fsSL -o "$WORK/InRelease" "$CD_REPO/dists/stable/InRelease"
gpgv --keyring "$WORK/cd.gpg" --output "$WORK/Release" "$WORK/InRelease"

curl -fsSL -o "$WORK/Packages" "$CD_REPO/dists/stable/main/binary-amd64/Packages"
pkgs_sha="$(awk '/^SHA256:/{f=1;next} /^[A-Za-z]/{f=0} f && $3=="main/binary-amd64/Packages"{print $1}' "$WORK/Release")"
echo "${pkgs_sha}  $WORK/Packages" | sha256sum -c -

read -r CD_VER CD_FILE CD_SHA < <(python3 - "$WORK/Packages" <<'EOF'
import re, sys
blocks = open(sys.argv[1]).read().strip().split('\n\n')
get = lambda b, k: re.search(rf'^{k}: (.*)$', b, re.M).group(1)
b = max(blocks, key=lambda b: tuple(int(x) for x in re.findall(r'\d+', get(b, 'Version'))))
print(get(b, 'Version'), get(b, 'Filename'), get(b, 'SHA256'))
EOF
)
curl -fsSL -o "$WORK/claude-desktop.deb" "$CD_REPO/$CD_FILE"
echo "${CD_SHA}  $WORK/claude-desktop.deb" | sha256sum -c -
deb_extract "$WORK/claude-desktop.deb" /
chmod 4755 /usr/lib/claude-desktop/chrome-sandbox
install -Dm644 /usr/lib/claude-desktop/resources/linux-mime/com.anthropic.Claude.xml \
  /usr/share/mime/packages/com.anthropic.Claude.xml
[ -x /usr/lib/claude-desktop/resources/bin/ccd ] && ln -sf ../lib/claude-desktop/resources/bin/ccd /usr/bin/ccd || true
echo "Claude Desktop ${CD_VER}"

# ============================================================================
# Antigravity — официальная лента релизов Google (приложение 2.x)
# /opt на Atomic — это /var/opt и не обновляется с образом, поэтому /usr/lib.
# ============================================================================
read -r AG_VER AG_ID < <(curl -fsSL https://antigravity-hub-auto-updater-974169037036.us-central1.run.app/releases \
  | python3 -c 'import sys,json; r=json.load(sys.stdin)[0]; print(r["version"], r["execution_id"])')
curl -fsSL -o "$WORK/antigravity.tar.gz" \
  "https://storage.googleapis.com/antigravity-public/antigravity-hub/${AG_VER}-${AG_ID}/linux-x64/Antigravity.tar.gz"
mkdir -p /usr/lib/antigravity
tar -xzf "$WORK/antigravity.tar.gz" -C /usr/lib/antigravity --strip-components=1 --no-same-owner
chmod 4755 /usr/lib/antigravity/chrome-sandbox
ln -sf ../lib/antigravity/antigravity /usr/bin/antigravity

# Иконка — из самого приложения (resources/app.asar -> icon.png)
python3 - /usr/lib/antigravity/resources/app.asar /usr/share/icons/hicolor/512x512/apps/antigravity.png <<'EOF'
import sys, json, struct, os
f = open(sys.argv[1], 'rb')
f.seek(4); hs = struct.unpack('<I', f.read(4))[0]
f.seek(12); n = struct.unpack('<I', f.read(4))[0]; h = json.loads(f.read(n))
e = h['files']['icon.png']
f.seek(8 + hs + int(e['offset'])); data = f.read(e['size'])
os.makedirs(os.path.dirname(sys.argv[2]), exist_ok=True)
open(sys.argv[2], 'wb').write(data)
EOF
cat > /usr/share/applications/antigravity.desktop <<'EOF'
[Desktop Entry]
Name=Antigravity
GenericName=Agentic Platform
Comment=Google Antigravity
Exec=/usr/bin/antigravity %U
Icon=antigravity
Type=Application
StartupWMClass=Antigravity
Categories=Development;Utility;
EOF
echo "Antigravity ${AG_VER}"

# ============================================================================
# Antigravity CLI (agy) — официальный манифест Google с SHA-512
# Самообновление выключено: /usr только для чтения, обновляется образ.
# ============================================================================
read -r AGY_VER AGY_URL AGY_SHA < <(curl -fsSL https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json \
  | python3 -c 'import sys,json; m=json.load(sys.stdin); print(m["version"], m["url"], m["sha512"])')
curl -fsSL -o "$WORK/agy.tar.gz" "$AGY_URL"
echo "${AGY_SHA}  $WORK/agy.tar.gz" | sha512sum -c -
tar -xzf "$WORK/agy.tar.gz" -C "$WORK" antigravity
install -Dm755 "$WORK/antigravity" /usr/bin/agy
echo "agy ${AGY_VER}"

# ============================================================================
# Google Chrome — официальный RPM-репозиторий Google, браузер по умолчанию
# Chrome ставится в /opt, а на Atomic /opt = /var/opt и с образом не обновляется,
# поэтому переносим его в /usr/lib/google и ставим ссылку через tmpfiles.d.
# ============================================================================
GOOGLE_FPR="EB4C1BFD4F042F6DDDCCEC917721F63BD38B4796"
curl -fsSL -o "$WORK/google.pub" https://dl.google.com/linux/linux_signing_key.pub
gpg --show-keys --with-colons "$WORK/google.pub" | grep -q "^fpr:::::::::${GOOGLE_FPR}:" \
  || { echo "Ключ Google не совпал с ожидаемым отпечатком"; exit 1; }
rpm --import "$WORK/google.pub"
cat > /etc/yum.repos.d/_google-chrome.repo <<EOF
[google-chrome]
name=Google Chrome
baseurl=https://dl.google.com/linux/chrome/rpm/stable/x86_64
enabled=1
gpgcheck=1
gpgkey=file://$WORK/google.pub
EOF
mkdir -p /var/opt
dnf -y install google-chrome-stable
rm -f /etc/yum.repos.d/_google-chrome.repo /etc/yum.repos.d/google-chrome.repo
mv /var/opt/google /usr/lib/google
echo 'L /var/opt/google - - - - /usr/lib/google' > /usr/lib/tmpfiles.d/google-chrome.conf
test -x /usr/lib/google/chrome/chrome

# Браузер по умолчанию для всех новых пользователей. В Kinoite его задаёт
# kde-mimeapps.list из kde-settings (там сейчас Firefox), правим именно эти файлы.
python3 - <<'EOF'
import configparser, os
TYPES = ["text/html", "application/xhtml+xml", "x-scheme-handler/http",
         "x-scheme-handler/https", "x-scheme-handler/about", "x-scheme-handler/unknown"]
files = [f for f in ("/usr/share/kde-settings/kde-profile/default/xdg/kde-mimeapps.list",
                     "/usr/share/applications/kde-mimeapps.list") if os.path.exists(f)]
assert files, "kde-mimeapps.list не найден — база Kinoite изменилась?"
for f in files:
    c = configparser.ConfigParser(interpolation=None, delimiters=("=",), strict=False)
    c.optionxform = str
    c.read(f)
    if not c.has_section("Default Applications"):
        c.add_section("Default Applications")
    for t in TYPES:
        c.set("Default Applications", t, "google-chrome.desktop;")
    with open(f, "w") as fh:
        c.write(fh, space_around_delimiters=False)
    print("default browser ->", f)
EOF
grep -q '^x-scheme-handler/https=google-chrome.desktop' /usr/share/kde-settings/kde-profile/default/xdg/kde-mimeapps.list

# Chrome вместо Firefox на панели задач Plasma (если Firefox там закреплён)
for js in /usr/share/plasma/look-and-feel/*/contents/layouts/org.kde.plasma.desktop-layout.js; do
  if [ -f "$js" ]; then
    sed -i 's/applications:org\.mozilla\.firefox\.desktop/applications:google-chrome.desktop/g' "$js"
  fi
done
echo "Google Chrome $(rpm -q --qf '%{VERSION}' google-chrome-stable)"

# Обновляем кэши
update-mime-database /usr/share/mime
gtk-update-icon-cache -qf /usr/share/icons/hicolor || true
update-desktop-database -q /usr/share/applications || true

rm -rf "$WORK"
