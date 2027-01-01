#!/usr/bin/env bash
# bld-dl smoke test: needs network, curl, ffprobe. Usage: ./smoke.sh [path-to-bld-dl]
BDL=${1:-./bld-dl}; FFPROBE=${FFPROBE:-ffprobe}; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
ok(){ if [ "$2" = 0 ]; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
MP4=https://download.blender.org/durian/trailer/sintel_trailer-480p.mp4
HLS=https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/gear1/prog_index.m3u8
BASE=${HLS%/*}/

$BDL $MP4 -o "$T/a.mp4" 2>/dev/null; ok "direct mp4 runs" $?
curl -sL -o "$T/c.mp4" $MP4; cmp -s "$T/a.mp4" "$T/c.mp4"; ok "direct mp4 identical to curl" $?
$FFPROBE -v error -show_entries format=duration -of csv=p=0 "$T/a.mp4" | grep -q .; ok "direct mp4 probes" $?

s=$(date +%s.%N); $BDL $HLS -o "$T/h.ts" 2>/dev/null; ok "hls runs" $?; e=$(date +%s.%N)
echo "     hls time $(printf '%.1f' "$(echo "$e - $s" | bc)")s"
urls=$(curl -s $HLS | grep -v '^#' | sed "s|^|$BASE|" | tr '\n' ' ')
curl -s $urls > "$T/c.ts"; cmp -s "$T/h.ts" "$T/c.ts"; ok "hls identical to curl concat (order kept)" $?
$BDL $HLS -j 3 -o "$T/h3.ts" 2>/dev/null; cmp -s "$T/h.ts" "$T/h3.ts"; ok "hls -j 3 identical to -j 16" $?
dur=$($FFPROBE -v error -show_entries format=duration -of csv=p=0 "$T/h.ts"); awk "BEGIN{exit !($dur>1790 && $dur<1810)}"; ok "hls duration ~1800s ($dur)" $?

$BDL --list https://developer.mozilla.org/en-US/docs/Web/HTML/Element/video 2>/dev/null | grep -q '\.mp4'; ok "--list finds mp4 in page" $?
np(){ $BDL https://developer.mozilla.org/en-US/docs/Web/HTML/Element/video --no-page -o "$T/np" 2>/dev/null; [ $? = 3 ] && [ ! -e "$T/np" ]; }
np || np || np; ok "--no-page refuses a page that has media links (rc 3)" $?
# HLS resume: kill a run part-way, run again, result must equal an uninterrupted run
timeout 8 $BDL $HLS -j 2 -o "$T/r.ts" 2>/dev/null; [ -s "$T/r.ts.part.state" ] && [ ! -e "$T/r.ts" ]; ok "hls killed run keeps .part and state" $?
$BDL $HLS -j 2 -o "$T/r.ts" 2>&1 | grep -q 'resuming at segment'; ok "hls rerun resumes" $?
cmp -s "$T/h.ts" "$T/r.ts" && [ ! -e "$T/r.ts.part.state" ]; ok "hls resumed file identical, state removed" $?
printf '999 5 100\n' > "$T/s.ts.part.state"; $BDL $HLS -o "$T/s.ts" 2>/dev/null; cmp -s "$T/h.ts" "$T/s.ts"; ok "hls state for another playlist is ignored" $?
$BDL --version 2>/dev/null | grep -q '^bld-dl [0-9]'; ok "--version prints the version (rc 0)" $?
$BDL --help >/dev/null 2>&1; ok "--help exits 0" $?
$BDL $MP4 --bogus -o "$T/b" 2>/dev/null; [ $? = 2 ] && [ ! -e "$T/b" ]; ok "unknown option refused (rc 2), nothing downloaded" $?
$BDL http://example.com/ -o "$T/h1" 2>/dev/null; [ $? = 3 ]; ok "http:// accepted (rc 3, no media)" $?
$BDL ftp://example.com/a.mp4 2>/dev/null; [ $? = 2 ]; ok "other scheme refused (rc 2)" $?
$BDL https://example.com/a.mp4 -H nocolon 2>/dev/null; [ $? = 2 ]; ok "header without colon refused (rc 2)" $?
$BDL https://example.com/ -o "$T/x" 2>/dev/null; [ $? = 3 ]; ok "page without media (rc 3)" $?
$BDL https://example.com/nope.mp4 2>/dev/null; [ $? = 1 ]; ok "404 (rc 1)" $?
OGG=https://download.blender.org/peach/trailer/trailer_1080p.ogg
$BDL $OGG -o "$T/m.ogg" 2>/dev/null; curl -sL -o "$T/mc.ogg" $OGG; cmp -s "$T/m.ogg" "$T/mc.ogg" && [ ! -e "$T/m.ogg.part" ] && [ ! -e "$T/m.ogg.part.state" ]; ok "multi-chunk file identical to curl" $?
curl -s -r 0-10485759 -o "$T/r.ogg.part" $OGG; echo "27873937 10485760" > "$T/r.ogg.part.state"
$BDL $OGG -o "$T/r.ogg" 2>"$T/r.err"; grep -q resuming "$T/r.err" && cmp -s "$T/r.ogg" "$T/mc.ogg"; ok "resume from state file" $?
$BDL https://example.com/nope.mp4 -o "$T/nf.mp4" 2>/dev/null; [ ! -e "$T/nf.mp4" ] && [ ! -e "$T/nf.mp4.part" ]; ok "failure leaves no final file" $?
$BDL https://example.invalid/a.mp4 2>/dev/null; [ $? = 1 ]; ok "dns failure (rc 1)" $?
$BDL https://download.blender.org/durian/trailer/sintel_trailer-480p.mp4 -o /nonexistent/dir/x.mp4 2>/dev/null; [ $? = 1 ]; ok "unwritable output (rc 1)" $?
# dl wrapper: batch file with a comment, a good link and a bad link
DLD=$(cd "$(dirname "$BDL")" && pwd); DL=$DLD/dl
printf '# c\n\nhttps://download.blender.org/peach/trailer/trailer_400p.ogg\nhttps://download.blender.org/nonexist-zzz.mp4\n' > "$T/l.txt"
( cd "$T" && PATH="$DLD:$PATH" "$DL" -f l.txt >/dev/null 2>&1 ); [ $? = 1 ] && [ -s "$T/trailer_400p [trailer_400p].ogg" -o -s "$T/trailer_400p.ogg" ]; ok "dl -f: good link kept, bad link makes rc 1" $?
"$DL" -f "$T/none.txt" 2>/dev/null; [ $? = 2 ]; ok "dl -f missing file (rc 2)" $?
# dl watchdog: a fast bld-dl must not be held to a 1 s poll, and a hung one must still be stopped by DL_STALL
mkdir -p "$T/fk"; printf '#!/bin/sh\nfor a; do [ "$p" = -o ] && o=$a; p=$a; done\ncase "$1" in *hang*) exec sleep 30 ;; *) echo x > "$o" ;; esac\n' > "$T/fk/bld-dl"; chmod +x "$T/fk/bld-dl"
s=$(date +%s%N); ( cd "$T" && PATH="$T/fk:$PATH" "$DL" https://example.invalid/fast.mp4 -o f.mp4 >/dev/null 2>&1 ); e=$(( ($(date +%s%N) - s) / 1000000 ))
[ -s "$T/f.mp4" ] && [ "$e" -lt 800 ]; ok "dl returns as soon as bld-dl ends (${e} ms < 800)" $?
( cd "$T" && DL_STALL=2 DL_HYBRID=0 PATH="$T/fk:$PATH" timeout 20 "$DL" https://example.invalid/hang.mp4 -o h.mp4 2>&1 ) | grep -q "stalled for 2s"; ok "dl stops a hung bld-dl after DL_STALL" $?
"$DL" search:x -n abc 2>/dev/null; [ $? = 2 ]; ok "dl search -n not a number (rc 2)" $?
DL_DRY=1 "$DL" search:"me at the zoo" -n 1 2>/dev/null | grep -q '^https://www.youtube.com/watch'; ok "dl search finds a link" $?
echo "passed=$pass failed=$fail"; [ $fail = 0 ]
