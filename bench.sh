#!/usr/bin/env bash
# bld-dl vs yt-dlp benchmark. Usage: ./bench.sh [runs]   Prints markdown rows: tool, median seconds, peak RSS MB.
RUNS=${1:-3}; BDL=${BDL:-./bld-dl}; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
HLS=https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/gear1/prog_index.m3u8
MP4=https://download.blender.org/durian/trailer/sintel_trailer-480p.mp4
row(){ # label, cmd...
  local label=$1; shift; local ts=() rss=0
  for i in $(seq $RUNS); do rm -f "$T"/out*
    /usr/bin/time -f "%e %M" -o "$T/t" "$@" >/dev/null 2>&1
    read -r s m < "$T/t"; ts+=("$s"); [ "$m" -gt "$rss" ] && rss=$m
  done
  med=$(printf '%s\n' "${ts[@]}" | sort -n | sed -n "$(( (RUNS+1)/2 ))p")
  printf '| %s | %s | %s |\n' "$label" "$med" "$((rss/1024))"
}
echo "### direct MP4 (4.4 MB)"; echo "| tool | median s | peak MB |"; echo "|---|---|---|"
row "curl" curl -sL -o "$T/out.mp4" $MP4
row "bld-dl" $BDL $MP4 -o "$T/out.mp4"
row "yt-dlp" yt-dlp -q --no-warnings -o "$T/out.mp4" $MP4
echo; echo "### HLS, 181 segments, 52 MB"; echo "| tool | median s | peak MB |"; echo "|---|---|---|"
echo "(skipping -j 1: 126 s per run)"

row "bld-dl -j 8 (default)" $BDL $HLS -o "$T/out.ts"
row "yt-dlp" yt-dlp -q --no-warnings -o "$T/out.mp4" $HLS
row "yt-dlp -N 16" yt-dlp -q --no-warnings -N 16 -o "$T/out.mp4" $HLS
