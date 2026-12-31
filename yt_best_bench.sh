#!/usr/bin/env bash
# yt_best_bench.sh WORKDIR ID...: best quality. yt-dlp default (sequential video+audio, merge)
# vs yt-dlp -g (extract) + two bld-dl downloads in parallel + ffmpeg -c copy merge.
FF=${FFMPEG:-$HOME/.hermes/tools/ffmpeg-9.0.1-linux-x64/bin/ffmpeg}
W=$1; shift; mkdir -p "$W"; cd "$W" || exit 1
t(){ date +%s.%N; }
for v in "$@"; do
  U="https://www.youtube.com/watch?v=$v"; rm -f y.* v.bin a.bin h.mkv
  s=$(t); timeout 900 yt-dlp -q --no-warnings -o "y.%(ext)s" "$U"; yt=$(echo "$(t)-$s" | bc)
  yf=$(ls y.* 2>/dev/null | head -1)
  s=$(t); mapfile -t L < <(timeout 120 yt-dlp --no-warnings -f "bv*+ba" -g "$U"); x=$(t)
  bld-dl "${L[0]}" -o v.bin >/dev/null 2>&1 & p1=$!
  bld-dl "${L[1]}" -o a.bin >/dev/null 2>&1 & p2=$!
  wait $p1; r1=$?; wait $p2; r2=$?; d=$(t)
  "$FF" -v error -y -i v.bin -i a.bin -c copy -map 0:v -map 1:a h.mkv; m=$(t)
  dy=$("$FF" -i "$yf" 2>&1 | grep -o 'Duration: [0-9:.]*'); dh=$("$FF" -i h.mkv 2>&1 | grep -o 'Duration: [0-9:.]*')
  printf '%s ytdlp=%.1f file=%s size=%s | extract=%.1f bld2=%.1f rc=%s/%s merge=%.1f hybrid=%.1f size=%s | y[%s] h[%s]\n' \
    "$v" "$yt" "$yf" "$(stat -c%s "$yf")" "$(echo "$x-$s" | bc)" "$(echo "$d-$x" | bc)" "$r1" "$r2" \
    "$(echo "$m-$d" | bc)" "$(echo "$m-$s" | bc)" "$(stat -c%s h.mkv)" "$dy" "$dh"
done
rm -f y.* v.bin a.bin h.mkv
