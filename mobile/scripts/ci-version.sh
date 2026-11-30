# Wird von den Build-Jobs mit „. mobile/scripts/ci-version.sh“ eingelesen (POSIX-sh, läuft unter Linux und macOS).
# Tag vX.Y.Z → KW_VERSION_NAME=X.Y.Z, KW_VERSION_CODE=X*10000+Y*100+Z. Ohne Tag: Entwicklungsversion mit Code 1.
if [ -n "$CI_COMMIT_TAG" ]; then
  if ! printf '%s' "$CI_COMMIT_TAG" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+$'; then
    echo "Tag '$CI_COMMIT_TAG' hat nicht das Format vX.Y.Z (z. B. v1.2.3)."; exit 1
  fi
  _v=${CI_COMMIT_TAG#v}; MA=${_v%%.*}; _r=${_v#*.}; MI=${_r%%.*}; PA=${_r#*.}
  if [ "$MI" -gt 99 ] || [ "$PA" -gt 99 ] || [ "$MA" -gt 2000 ]; then
    echo "Minor und Patch dürfen höchstens 99 sein, Major höchstens 2000."; exit 1
  fi
  KW_VERSION_NAME="$MA.$MI.$PA"
  KW_VERSION_CODE=$(( MA * 10000 + MI * 100 + PA ))
  # Tag und mobile/version.properties müssen übereinstimmen (F-Droid baut aus der Datei)
  _vf="${CI_PROJECT_DIR:-.}/mobile/version.properties"
  if [ -f "$_vf" ]; then
    _fn=$(sed -n 's/^versionName=//p' "$_vf" | tr -d '\r'); _fc=$(sed -n 's/^versionCode=//p' "$_vf" | tr -d '\r')
    if [ "$_fn" != "$KW_VERSION_NAME" ] || [ "$_fc" != "$KW_VERSION_CODE" ]; then
      echo "mobile/version.properties ($_fn/$_fc) passt nicht zum Tag $CI_COMMIT_TAG ($KW_VERSION_NAME/$KW_VERSION_CODE)."
      echo "Releases mit mobile/scripts/release.sh $KW_VERSION_NAME anlegen."; exit 1
    fi
  fi
else
  KW_VERSION_NAME="0.0.0-dev.${CI_COMMIT_SHORT_SHA:-local}"
  KW_VERSION_CODE=1
fi
export KW_VERSION_NAME KW_VERSION_CODE
echo "versionName=$KW_VERSION_NAME versionCode=$KW_VERSION_CODE"
