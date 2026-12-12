#!/usr/bin/env bash
# Fetch the Losungen XML for a given year from losungen.de, and regenerate
# the Connect IQ resources. The previous year's archive is kept so the tail
# of the current year (today through Dec 31) stays bundled next to the new
# year; older archives are removed.
#
# Usage:
#   tools/update-losungen.sh           # defaults to next calendar year
#   tools/update-losungen.sh 2027      # explicit year

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

YEAR="${1:-$(($(TZ='Europe/Berlin' date '+%Y') + 1))}"
if [[ ! "$YEAR" =~ ^[0-9]{4}$ ]]; then
    echo "ERROR: invalid year '$YEAR'" >&2
    exit 1
fi

URL="https://www.losungen.de/fileadmin/media-losungen/download/Losung_${YEAR}_XML.zip"
OUT="Losung_${YEAR}_XML.zip"

echo "Fetching $URL"
curl -fSL --retry 4 --retry-delay 10 -o "$OUT" "$URL"
ls -lh "$OUT"

for f in Losung_*_XML.zip; do
    zip_year="${f#Losung_}"
    zip_year="${zip_year%%_XML.zip}"
    if [[ "$f" != "$OUT" && "$zip_year" =~ ^[0-9]{4}$ && "$zip_year" -lt $((YEAR - 1)) ]]; then
        echo "Removing outdated archive: $f"
        rm -- "$f"
    fi
done

rm -rf xml_extracted
unzip -o "$OUT" -d xml_extracted >/dev/null
for old_zip in Losung_*.zip; do
    [[ -f "$old_zip" && "$old_zip" != "$OUT" ]] && unzip -o "$old_zip" -d xml_extracted >/dev/null
done
python3 tools/convert.py --filter-past

echo
echo "Done. Updated resources:"
git status --short -- "$OUT" garmin/resources/strings/days.xml \
    garmin/source/LosungIndex.mc Losung_*_XML.zip 2>/dev/null || true
