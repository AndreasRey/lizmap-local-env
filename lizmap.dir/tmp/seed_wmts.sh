#!/bin/sh
# =======================================================================
# Generate or top-up Lizmap WMTS cache for every non-basemap layer
# CRS      : EPSG:2154
# Requires : Lizmap 3.9+, Redis cache backend
# -----------------------------------------------------------------------
set -e

# ---- defaults ---------------------------------------------------------
REPO=""
PROJ=""
CRS="EPSG:3857"
LIZROOT="/www"
SKIP="Orthophoto_IGN,OpenTopoMap,OpenStreetMap"

# ---- parse short flags ------------------------------------------------
while getopts "r:p:c:" opt; do
  case "$opt" in
    r) REPO="$OPTARG" ;;
    p) PROJ="$OPTARG" ;;
    c) CRS="$OPTARG" ;;
    *)
      echo "Usage: $0 -r REPO -p PROJ [-c CRS]"
      exit 1
      ;;
  esac
done

# ---- check required args ----------------------------------------------
if [ -z "$REPO" ] || [ -z "$PROJ" ]; then
  echo "❌ Error: both -r (repo) and -p (proj) are required."
  echo "Usage: $0 -r REPO -p PROJ [-c CRS]"
  exit 1
fi

CAP_FILE="/tmp/cap_${PROJ}.txt"

cd "$LIZROOT"

# 0) Export WMTS capabilities
php lizmap/console.php wmts:capabilities -v "$REPO" "$PROJ" > "$CAP_FILE"

# 1) Build min/max TileMatrix table per layer
table=$(awk '
    /^For "/ {
        gsub(/"/,"",$2); layer=$2; tm=$7;
        if(!(layer in min) || tm<min[layer]) min[layer]=tm;
        if(!(layer in max) || tm>max[layer]) max[layer]=tm;
    }
    END { for(l in min) print l":"min[l]":"max[l]; }
' "$CAP_FILE")

# 2) Seed each eligible layer
echo "$table" | while IFS=: read layer zmin zmax; do
    echo "$SKIP" | grep -q "\b$layer\b" && {
        echo "⏭️  Skipping basemap $layer"
        continue
    }
    echo "⏳  Seeding $layer  (TileMatrix $zmin–$zmax)…"
    php lizmap/console.php wmts:cache:seed -v \
        "$REPO" "$PROJ" "$layer" "$CRS" "$zmin" "$zmax"
done

echo "✅  All layers processed."
