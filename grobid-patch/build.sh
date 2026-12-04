#!/usr/bin/env bash
# Build our GROBID sidecar image: the stock GROBID image plus one patched class (Table.java here; see README.md),
# appended as a single small layer, so nothing in the 15 GB stock image is rebuilt or re-pushed after the first time.
#
# Usage: grobid-patch/build.sh <stock image, pinned by digest> <target image>
# Needs (Linux): crane, logged in to the target registry; JDK 21 (javac, jar) in $JAVA_HOME/bin or on PATH; GNU tar.
set -euo pipefail

BASE="$1"
TARGET="$2"
HERE="$(cd "$(dirname "$0")" && pwd)"
LIBDIR=opt/grobid/grobid-service/lib
JAR=grobid-core-0.9.1.jar
JBIN="${JAVA_HOME:+$JAVA_HOME/bin/}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "1. GROBID's jars, read from the stock image's final filesystem (streams the image, keeps only $LIBDIR)"
mkdir -p "$WORK/base"
crane export --platform linux/amd64 "$BASE" - | tar -x -p -C "$WORK/base" "$LIBDIR"
test -f "$WORK/base/$LIBDIR/$JAR"

echo "2. Compile the patched class against them, for the Java version the stock classes target, into a copy of $JAR"
mkdir -p "$WORK/orig" "$WORK/classes" "$WORK/layer/$LIBDIR"
(cd "$WORK/orig" && "${JBIN}jar" xf "$WORK/base/$LIBDIR/$JAR" org/grobid/core/data/Table.class)
MAJOR="$(od -An -t u1 -j 6 -N 2 "$WORK/orig/org/grobid/core/data/Table.class" | awk '{print $1 * 256 + $2}')"
RELEASE="$((MAJOR - 44))"
echo "stock Table.class: class file version $MAJOR (Java $RELEASE)"
"${JBIN}javac" -nowarn -proc:none --release "$RELEASE" -cp "$WORK/base/$LIBDIR/*" -d "$WORK/classes" "$HERE/Table.java"
cp -p "$WORK/base/$LIBDIR/$JAR" "$WORK/layer/$LIBDIR/$JAR"
(cd "$WORK/classes" && "${JBIN}jar" uf "$WORK/layer/$LIBDIR/$JAR" org/grobid/core/data/Table*.class)

echo "3. Checks: we compiled exactly the Table classes the jar already had, and the jar's entries are unchanged"
(cd "$WORK/classes" && find . -name '*.class' | sed 's|^\./||' | sort) > "$WORK/compiled.txt"
"${JBIN}jar" tf "$WORK/base/$LIBDIR/$JAR" | grep -E '^org/grobid/core/data/Table(\$[^/]*)?\.class$' | sort > "$WORK/original.txt"
diff "$WORK/original.txt" "$WORK/compiled.txt"
diff <("${JBIN}jar" tf "$WORK/base/$LIBDIR/$JAR" | sort) <("${JBIN}jar" tf "$WORK/layer/$LIBDIR/$JAR" | sort)
if cmp -s "$WORK/orig/org/grobid/core/data/Table.class" "$WORK/classes/org/grobid/core/data/Table.class"; then
  echo "compiled Table.class is identical to the stock one: the patch did not take" >&2
  exit 1
fi
cat "$WORK/compiled.txt"

echo "4. One layer holding only the jar (no directory entries, so the stock directories keep their metadata)"
MODE="$(stat -c %a "$WORK/base/$LIBDIR/$JAR")"
tar --owner=0 --group=0 --numeric-owner --mode="$MODE" -czf "$WORK/layer.tar.gz" -C "$WORK/layer" "$LIBDIR/$JAR"
tar -tvzf "$WORK/layer.tar.gz"
crane append --platform linux/amd64 -b "$BASE" -f "$WORK/layer.tar.gz" -t "$TARGET"
echo "pushed $TARGET"
