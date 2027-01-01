#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

usage () {
    cat <<USAGE
usage: install.sh [steam_root] [install_root]

Builds and installs the 32-bit and 64-bit cat-steamtxtmode preload shims.
  steam_root    Steam client tree (default: \$CAT_STEAM_ROOT, else
                /dev/shm/catbot-shared-steam, /opt/catbot-shared-steam,
                or ~/.local/share/Steam, whichever exists)
  install_root  where lib64/ and libx64/ are installed
                (default: <steam_root>/cat-steamtxtmode)
USAGE
}

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
    usage
    exit 0
fi

steam_root="${1:-${CAT_STEAM_ROOT:-}}"
if [ -z "$steam_root" ]; then
    for candidate in /dev/shm/catbot-shared-steam /opt/catbot-shared-steam "$HOME/.local/share/Steam" "$HOME/.steam/steam"; do
        if [ -f "$candidate/steam.sh" ]; then
            steam_root="$candidate"
            break
        fi
    done
fi
steam_root="${steam_root:-/opt/catbot-shared-steam}"
install_root="${2:-$steam_root/cat-steamtxtmode}"

if [ ! -f "$steam_root/steam.sh" ]; then
    echo "install.sh: no steam.sh in $steam_root; pass the Steam tree as the first argument" >&2
    exit 1
fi

python3 - "$steam_root" <<'PY'
from pathlib import Path
import os
import re
import sys

root = Path(sys.argv[1])
manifest = root / 'package/steam_client_ubuntu12.manifest'
version = None
if manifest.exists():
    match = re.search(r'"version"\s+"([^"]+)"', manifest.read_text(errors='replace'))
    version = match.group(1) if match else None
print(f'Steam tree: {root} (build {version or "unknown"})')
expected = os.environ.get('CAT_STEAM_EXPECTED_VERSION', '')
if expected and version != expected:
    raise SystemExit(f'install.sh: Steam build is {version or "unknown"}, expected {expected}')

launcher = root / 'steam.sh'
text = launcher.read_text()

boundaries = [
    (
        'SteamRT3',
        r'(?m)^\t\t"\$STEAMROOT/steamrt64/steam" "\$@"$',
        '\t\tif [ -n "${CAT_STEAM_TXTMODE_PRELOAD-}" ]; then\n'
        '\t\t\tLD_PRELOAD="$CAT_STEAM_TXTMODE_PRELOAD" "$STEAMROOT/steamrt64/steam" "$@"\n'
        '\t\telse\n'
        '\t\t\t"$STEAMROOT/steamrt64/steam" "$@"\n'
        '\t\tfi',
        r'if \[ -n "\$\{CAT_STEAM_TXTMODE_PRELOAD-\}" \]; then\s*\n\s*LD_PRELOAD="\$CAT_STEAM_TXTMODE_PRELOAD" "\$STEAMROOT/steamrt64/steam"',
    ),
    (
        'legacy',
        r'(?m)^\t"\$STEAMROOT/\$STEAMEXEPATH" "\$@"$',
        '\tif [ -n "${CAT_STEAM_TXTMODE_PRELOAD-}" ]; then\n'
        '\t\tLD_PRELOAD="$CAT_STEAM_TXTMODE_PRELOAD" "$STEAMROOT/$STEAMEXEPATH" "$@"\n'
        '\telse\n'
        '\t\t"$STEAMROOT/$STEAMEXEPATH" "$@"\n'
        '\tfi',
        r'if \[ -n "\$\{CAT_STEAM_TXTMODE_PRELOAD-\}" \]; then\s*\n\s*LD_PRELOAD="\$CAT_STEAM_TXTMODE_PRELOAD" "\$STEAMROOT/\$STEAMEXEPATH"',
    ),
]

changed = False
found = False
for name, pattern, replacement, patched_pattern in boundaries:
    if re.search(patched_pattern, text):
        found = True
        continue
    matches = list(re.finditer(pattern, text))
    if not matches:
        if name == 'SteamRT3' and 'steamrt64/steam' in text:
            raise SystemExit('install.sh: SteamRT3 launch boundary was not found uniquely')
        continue
    if len(matches) != 1:
        raise SystemExit(f'install.sh: {name} Steam launch boundary was not found uniquely')
    match = matches[0]
    text = text[:match.start()] + replacement + text[match.end():]
    found = True
    changed = True

if not found:
    raise SystemExit('install.sh: no supported Steam launch boundary was found in steam.sh')

if changed:
    temporary = launcher.with_suffix('.sh.tmp')
    temporary.write_text(text)
    temporary.chmod(launcher.stat().st_mode)
    temporary.replace(launcher)
    print(f'Patched {launcher}')
else:
    print(f'{launcher} already has the preload launch boundaries')
PY

for arch in 32 64; do
    make -C "$script_dir" ARCH="$arch" all verify test
    if [ "$arch" = 32 ]; then directory=lib64; else directory=libx64; fi
    mkdir -p "$install_root/$directory"
    for binary in libcatsteamtxtmode.so catsteamtxtmode; do
        install -m 755 "$script_dir/bin/$directory/$binary" "$install_root/$directory/$binary.tmp"
        mv -f "$install_root/$directory/$binary.tmp" "$install_root/$directory/$binary"
    done
done
echo "Installed cat-steamtxtmode into $install_root/{lib64,libx64}"
