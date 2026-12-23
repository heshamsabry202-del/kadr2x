#!/bin/bash
# Kadr 2x (Mac): build the installer  →  mac/out/Kadr2x-Mac.pkg
# It holds the panel code + Mac programs (bin/) + models/ and sfx/ when present.
# Installs to /Library/Application Support/Adobe/CEP/extensions/Kadr2x (all users), allows unsigned
# panels, clears the download quarantine and makes the folder writable so the built-in updater works.
# Upload it to the GitHub release as an extra asset. Keep the name ending in .pkg (never .zip:
# the updater on older versions takes the first .zip of the release).
# Run:  bash mac/build-pkg.sh
set -euo pipefail
cd "$(dirname "$0")/.."
TOP="$PWD"; PANEL="$TOP/Kadr2x"; OUT="$TOP/mac/out"; STAGE="$TOP/mac/.pkg"
VER=$(sed -n 's/.*ExtensionBundleVersion="\([^"]*\)".*/\1/p' "$PANEL/CSXS/manifest.xml")
for f in bin/ffmpeg bin/whisper/whisper-cli bin/kadr-matte; do
  [ -e "$PANEL/$f" ] || { echo "missing $f → run mac/get-binaries.sh first"; exit 1; }
done
[ -f "$PANEL/models/modnet.onnx" ] || echo "WARNING: models/modnet.onnx missing (background removal will not work)"
[ -d "$PANEL/sfx" ] || echo "WARNING: sfx/ missing (no starter sound effects)"

rm -rf "$STAGE"; mkdir -p "$STAGE/root/Kadr2x" "$STAGE/scripts" "$OUT"
# only the panel's own files (never stray zips, notes or work files sitting in the folder)
for n in CSXS css fonts host img js library index.html bin models sfx; do
  [ -e "$PANEL/$n" ] && rsync -a --exclude '*.part' --exclude 'ggml-*.bin' --exclude '._*' "$PANEL/$n" "$STAGE/root/Kadr2x/"
done
echo '{ "feed": "https://api.github.com/repos/heshamsabry202-del/kadr2x/releases/latest" }' > "$STAGE/root/Kadr2x/update.json"
find "$STAGE/root" -name .DS_Store -delete

cat > "$STAGE/scripts/postinstall" <<'EOF'
#!/bin/bash
DST="/Library/Application Support/Adobe/CEP/extensions/Kadr2x"
xattr -dr com.apple.quarantine "$DST" 2>/dev/null
chmod -R a+rwX "$DST"
chmod 755 "$DST/bin/ffmpeg" "$DST/bin/whisper/whisper-cli" "$DST/bin/kadr-matte"
U=$(stat -f%Su /dev/console)
for v in 9 10 11 12 13; do
  [ -n "$U" ] && [ "$U" != root ] && sudo -u "$U" defaults write "com.adobe.CSXS.$v" PlayerDebugMode 1
done
# an old test copy in the user's own folder would show the panel twice
[ -n "$U" ] && rm -rf "/Users/$U/Library/Application Support/Adobe/CEP/extensions/Kadr2x" 2>/dev/null
exit 0
EOF
cat > "$STAGE/scripts/preinstall" <<'EOF'
#!/bin/bash
# keep the user's downloaded caption model and work files, replace the rest
DST="/Library/Application Support/Adobe/CEP/extensions/Kadr2x"
if [ -d "$DST" ]; then find "$DST" -mindepth 1 -maxdepth 1 ! -name models ! -name work ! -name update.json -exec rm -rf {} +; fi
exit 0
EOF
chmod 755 "$STAGE/scripts/"*

pkgbuild --root "$STAGE/root" --scripts "$STAGE/scripts" \
  --identifier com.barraelkadr.kadr2x --version "$VER" \
  --install-location "/Library/Application Support/Adobe/CEP/extensions" \
  "$STAGE/Kadr2x-core.pkg"
productbuild --package "$STAGE/Kadr2x-core.pkg" "$OUT/Kadr2x-Mac.pkg"
rm -rf "$STAGE"
echo "OK → $OUT/Kadr2x-Mac.pkg  (v$VER, $(du -h "$OUT/Kadr2x-Mac.pkg" | cut -f1))"
