#!/bin/bash
# Build the shell: an unsigned iOS app package that contains no game content at all.
# Users pack their own game files into it (scripts/nxn_pack.py) and sideload the result -- no Xcode, no Mac, no paid developer account.
#   shell_build.sh            ios shell (devices)
# Output ($DM_ROOT/build/shell/):
#   nxnative-shell-build-input.zip   the shell (build input, not an installable .ipa: installed as is it reports the missing game and stops)
# It holds our own host program, the font stand-ins and the icon slot. It does NOT hold: the game program, shader libraries, the RomFS,
# or any table generated from game files. The check at the end enforces that.
#
# Unlike d2r-mobile's shell_build.sh this needs NO game files: nxnative's rewriter/shader tables are already plain resources under Gen/dm
# (ios/project.yml lists them as a resource folder) rather than compiled-in arrays, so the only compile-time game dependency was the
# module images in Gen/embed.S -- and those now come from the Guest library at run time (host/loader.c, DM_SHELL).
set -u
cd "$(dirname "$0")/.." || exit 1
IOS=$PWD; DM=$(cd .. && pwd)
t() { echo "[$(date +%T)] $*"; }; die() { t "FAIL: $*"; exit 1; }

# The neutral placeholder profile: modules / romfs marker / chain version are all resolved at run time in shell mode.
export GAME=0000000000000000
export LC_ALL=C
export DM_BUNDLE_ID=${DM_BUNDLE_ID:-org.nxnative.ns2ios}
export DM_DISPLAY_NAME=${DM_DISPLAY_NAME:-ns2ios}
export DM_APP_VERSION=${DM_APP_VERSION:-1.0}
export DM_APP_CATEGORY=public.app-category.action-games
export DM_TEAM_ID=${DM_TEAM_ID:-0000000000}
export DM_SHOW_FPS=NO
export DM_LANG=${DM_LANG:-en-US}
# Upstream's project.yml names the scheme "${DM_SCHEME_NAME}" and build_ipa.sh sets it from the game name; a shell has no game,
# so it supplies its own. Without it xcodegen writes the variable name literally and xcodebuild finds no such scheme.
export DM_SCHEME_NAME=${DM_SCHEME_NAME:-"ns2ios"}

ROOT=${DM_ROOT:-$HOME/dm-work}; O=$ROOT/build/shell; DD=$O/dd; A=$O/app
rm -rf "$O" && mkdir -p "$O" || die "cannot create $O"
[ -f "../games/$GAME/game.tsv" ] || die "placeholder profile ../games/$GAME/game.tsv is missing"

# The chain version this shell expects has to be this tree's. The packer computes the same value from the same sources before it
# builds a library; a header left over from an older tree makes the shell refuse every shader for the wrong version -- black screen,
# music only (2026-11-25: the header here had not been written since 11-10, and the base move changed the chain's tools).
python3 ../gfx/tools/dmsh_chain.py --header >/dev/null || die "could not write gfx/nvn/dmsh_chain.h"
t "chain version $(sed -n 's/^#define DMSH_CHAIN "\(.*\)"/\1/p' ../gfx/nvn/dmsh_chain.h)"

t "generate Gen/ (host source links, empty module assembly, placeholder tables)"
rm -rf Gen && mkdir -p Gen/dm/font Gen/Assets.xcassets || die "cannot create Gen"
python3 tools/gen_build.py ../host Gen > Gen/dm.xcconfig || die "gen_build.py (needs make + clang from Xcode)"
# No module images in the executable: the Guest library supplies them at run time.
echo '// Shell: the module images are not in the executable (dm/ios/tools/shell_build.sh); host/loader.c fetches them from Frameworks/Guest.framework.' > Gen/embed.S
# The packer overwrites Gen/dm (a resource folder) with the game's own tables; a placeholder keeps the folder non-empty.
: > Gen/dm/placeholder.tsv
# The shell's own app icon: a library app is not a game, so its home-screen icon is ours (dm/ios/tools/app-icon.png), the same
# single-size 1024x1024 shape build_ipa.sh writes for a single game. The packer never replaces it: it only adds DmGame frameworks.
printf '{"info":{"author":"xcode","version":1}}\n' > Gen/Assets.xcassets/Contents.json
if [ -f "$DM/ios/tools/app-icon.png" ]; then
  AI=Gen/Assets.xcassets/AppIcon.appiconset; mkdir -p "$AI" || die "mkdir $AI"
  cp "$DM/ios/tools/app-icon.png" "$AI/icon.png" || die "copy the app icon"
  printf '{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}\n' > "$AI/Contents.json"
  echo 'DM_APPICON = AppIcon' >> Gen/dm.xcconfig
  t "app icon: dm/ios/tools/app-icon.png"
else
  echo 'DM_APPICON =' >> Gen/dm.xcconfig
  t "no app icon: the home-screen icon stays blank"
fi
# Shared-font stand-ins: ours, not game content (iOS lacks the macOS font path build_ipa.sh uses)
cp "${STD_FONT:-/System/Library/Fonts/Supplemental/Arial Unicode.ttf}" Gen/dm/font/standard.ttf || die "copy standard font (STD_FONT=a TTF)"
# The library's default background (Library.swift): shown behind every game that has no picture of its own.
cp "$DM/ios/tools/default-background.jpg" Gen/dm/default-background.jpg || die "copy the default background"
"${FONT_PY:-python3}" "$DM/tools/make_ext_font.py" Gen/dm/font/nintendo_ext.ttf > /dev/null || die "make_ext_font.py (pip install fonttools, or FONT_PY=python with fontTools)"
# -DDM_SHELL turns on: the Guest-library image header (loader.c), source-form shader compilation (nvn_mtl.m), the runtime chain
# version, the relaxed RomFS lookup and the first-launch shader page (dm_shader_prep.m). Appended to the generated xcconfig line.
python3 - Gen/dm.xcconfig <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read().split('\n')
for i, l in enumerate(s):
    if l.startswith('OTHER_CFLAGS = '):
        s[i] = l.replace('OTHER_CFLAGS = $(inherited) ', 'OTHER_CFLAGS = $(inherited) -DDM_SHELL ', 1); break
else:
    sys.exit('no OTHER_CFLAGS line in the generated xcconfig')
open(p, 'w', encoding='utf-8', newline='\n').write('\n'.join(s))
PY
grep -q -- '-DDM_SHELL' Gen/dm.xcconfig || die "could not add -DDM_SHELL to Gen/dm.xcconfig"
# keep xcodegen's output: when it silently skips a target (an info path it cannot write, say) the build fails later with
# "does not contain a scheme", which says nothing about the cause
if ! xcodegen generate > "$O/xcodegen.log" 2>&1; then tail -20 "$O/xcodegen.log"; die "xcodegen, log $O/xcodegen.log"; fi
[ -d DmIOS.xcodeproj ] || die "xcodegen produced no project (log $O/xcodegen.log)"
xcodebuild -list -project DmIOS.xcodeproj > "$O/xcodebuild-list.log" 2>&1 || true

t "xcodebuild (Release, unsigned, iPhone + iPad)"
mkdir -p "$O"
xcodebuild -project DmIOS.xcodeproj -scheme "$DM_SCHEME_NAME" -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$DD" \
  TARGETED_DEVICE_FAMILY='1,2' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= \
  DM_COPY_GAME_RESOURCES=NO DM_XCODE_OUTPUT_ROOT="$DD" SYMROOT="$DD/Build/Products" OBJROOT="$DD/Build/Intermediates.noindex" \
  build > "$O/build.log" 2>&1 \
  || { grep -E 'error:' "$O/build.log" | head -20
       # A link failure's reason is not an "error:" line: it is the symbol list under "Undefined symbols for architecture",
       # which the grep above never showed (2026-12-05: the shell job only said "linker command failed").
       grep -E -A20 'Undefined symbols for architecture' "$O/build.log" | head -60
       grep -E '^(ld|clang): ' "$O/build.log" | head -20
       die "xcodebuild, log $O/build.log"; }
APP=$DD/Build/Products/Release-iphoneos/DmIOS.app; [ -d "$APP" ] || APP=$(grep -o '/[^ ]*/Release-iphoneos/DmIOS\.app' "$O/build.log" | tail -1)
[ -n "$APP" ] && [ -d "$APP" ] || die "no built app"
cp -R "$APP" "$A" || die "copy the app"; A=$O/app

# What must not be in the shell. The packer writes all of these into the app it produces.
for p in romfs msl aoc Frameworks; do [ -e "$A/$p" ] && die "the shell must not carry $p/"; done
rm -rf "$A/_CodeSignature" "$A/embedded.mobileprovision"
# The app's own executable is the host, and it is now the biggest thing in the package (every backend, the shader
# rewriter and the save sync are linked into one binary). Strip its local symbols before it is signed: the debug
# symbols of a Release build are several MB, they never reach a player, and the strip below happens on an unsigned
# copy (the ad hoc signature comes after it, and would be invalidated by any change to the binary).
EXE="$A/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$A/Info.plist" 2>/dev/null)"
[ -f "$EXE" ] || die "no executable at $EXE (CFBundleExecutable from Info.plist)"
strip -x "$EXE" > "$O/strip.log" 2>&1 || { cat "$O/strip.log"; die "strip -x $EXE"; }
t "executable: $(( $(stat -f %z "$EXE") / 1024 )) KB after strip"
# Which build this is. host/main.c logs Info.plist's DMCommit at boot, and before this stamp every shell's log said "build:
# commit not recorded" -- a crash in a player's log could not be traced to a release at all. Upstream's build_ipa.sh writes
# the same key for a game build, from the checkout it builds in; a shell is a CI checkout of this fork rebased on one
# upstream commit, so the stamp carries both (and nothing else: no tag, which does not exist until the release).
COMMIT=${GITHUB_SHA:-}
if [ -n "$COMMIT" ]; then
  COMMIT=$(printf '%s' "$COMMIT" | cut -c1-12)   # CI: the fork's commit, exact
else
  COMMIT=$(git -C "$DM/.." rev-parse HEAD 2>/dev/null || true)
  if [ -n "$COMMIT" ]; then COMMIT=$(printf '%s' "$COMMIT" | cut -c1-12)
    [ -z "$(git -C "$DM/.." status --porcelain --untracked-files=no 2>/dev/null)" ] || COMMIT="$COMMIT+dirty"
  else COMMIT=local; t "WARNING: no GITHUB_SHA and no git here: the shell will log its commit as 'local'"; fi
fi
# The upstream this fork sits on: .shell-base.txt in a fork checkout; in CI the tree is the upstream checkout itself, whose
# HEAD is that commit (.shell-base.txt lives in the fork checkout, not in the tree being built).
BASE=$(cut -c1-8 "$DM/../.shell-base.txt" 2>/dev/null || true)
[ -n "$BASE" ] || BASE=$(git -C "$DM/.." rev-parse HEAD 2>/dev/null | cut -c1-8)
[ -n "$BASE" ] || BASE=nobase
STAMP="$COMMIT+base-$BASE"
/usr/libexec/PlistBuddy -c "Delete :DMCommit" "$A/Info.plist" > /dev/null 2>&1 || true
/usr/libexec/PlistBuddy -c "Add :DMCommit string $STAMP" "$A/Info.plist" > /dev/null \
  || die "DMCommit into $A/Info.plist: the log's 'build: commit ...' line would say 'not recorded' and the build could not be traced"
t "source: $STAMP"
# The memory limit is part of the package, not of the phone: iOS gives an app without com.apple.developer.kernel.increased-
# memory-limit about 3,375 MB, which the bigger games fill (Tears of the Kingdom was killed entering the overworld with 33 MB
# of headroom left). An unsigned binary has no signature for an install tool to read entitlements from, so put one there: sign
# the app ad hoc with the entitlement and ship the signature. Tools that preserve entitlements carry it to the device; the
# others fall back to today's behaviour, and the log line at boot says which one happened.
ENT=$DM/ios/DmIOS.entitlements
[ -f "$ENT" ] || die "no $ENT"
codesign --force --sign - --timestamp=none --entitlements "$ENT" "$A" > "$O/sign.log" 2>&1 \
  || { cat "$O/sign.log"; die "ad-hoc sign with $ENT (codesign)"; }
codesign -d --entitlements :- "$A" 2>/dev/null | plutil -p - > "$O/entitlements.txt" 2>/dev/null || true
grep -q 'increased-memory-limit' "$O/entitlements.txt" \
  || { cat "$O/entitlements.txt" 2>/dev/null; die "the signed app does not carry increased-memory-limit"; }
t "entitlement: $(tr -d '\n' < "$O/entitlements.txt" | sed 's/  */ /g')"
n=$(otool -l "$A/DmIOS" | grep -c -E 'sectname __dm|segname __DM'); [ "$n" = 0 ] || die "the shell executable still has $n module image sections"
# dm/font is ours (the shared-font stand-ins: Arial Unicode alone is ~23 MB), so it is exempt from the size check; anything else big
# would be game content that slipped in (a shader library, the RomFS). The executable is the host itself, not game content: its
# size follows upstream's code (it passed 8 MB with the 2026-11-30 base), so it has its own ceiling -- high enough not to fire
# on a normal move, low enough that a backend linked in twice is still caught.
big=$(find "$A" -type f -size +8M -not -path '*/dm/font/*' -not -path "$EXE" | head -5); [ -z "$big" ] || die "the shell carries files larger than 8 MB outside dm/font: $big"
sz=$(stat -f %z "$EXE"); [ "$sz" -le $((16 * 1024 * 1024)) ] || die "the shell executable is $((sz / 1048576)) MB, over the 16 MB ceiling: something is linked in twice"
# What this shell can do, recorded for the packer. The packer writes call sites into the game's modules whose kind is
# dispatched in host/hle.c, and a shell built before a kind existed dies on the phone with "unknown gate kind <k>" the
# moment the module loads -- which is exactly what an old shell zip plus a new packer does. So list the kinds from the code
# that dispatches them, and refuse to ship a stamp that did not come out of that grep: a stamp that cannot be trusted is
# worse than no stamp, because the packer uses it to decide whether the package is safe to build.
GATES=$(grep -o 'strcmp(kind, "[a-z]*")' ../host/hle.c | sed 's/.*"\([a-z]*\)".*/\1/' | tr '\n' ' ' | sed 's/ *$//')
case " $GATES " in
  *" svc "*" spin "*) ;;
  *) die "could not read the gate kinds out of host/hle.c (got '$GATES'): the stamp would lie to the packer" ;;
esac
GUEST=0; grep -q 'dm_shell_modules' ../host/loader.c && GUEST=1
ENV=0; grep -q 'env.txt' Sources/main.m && ENV=1
[ "$GUEST" = 1 ] || die "host/loader.c has no dm_shell_modules: this tree is not the shell route"
[ "$ENV" = 1 ] || die "Sources/main.m does not read dm/env.txt: the packer's memory layout would be ignored"
printf 'KIND=ios\nSOURCE_SHA=%s\nCHAIN_PLACEHOLDER=%s\nGATES=%s\nGUEST=%s\nENV=%s\nMEM=1\n' \
  "${GITHUB_SHA:-local}" "$(sed -n 's/^#define DMSH_CHAIN "\(.*\)"/\1/p' ../games/$GAME/dmsh_chain.h)" "$GATES" "$GUEST" "$ENV" \
  > "$A/dm/shell_info.txt"
t "shell understands gates: $GATES"

( cd "$A" && find . -type f | sort | while read -r f; do printf '%s\t%s\n' "$(stat -f %z "$f")" "$f"; done ) > "$O/shell_files.tsv"
( cd "$O" && rm -rf Payload && mkdir Payload && cp -R app Payload/DmIOS.app && zip -qry nxnative-shell-build-input.zip Payload && rm -rf Payload ) || die "pack the shell"
t "shell: $O/nxnative-shell-build-input.zip ($(du -h "$O/nxnative-shell-build-input.zip" | cut -f1), $(wc -l < "$O/shell_files.tsv" | tr -d ' ') files)"
