#!/usr/bin/env bash
# Caringie trailer and presentation: recording (Godot's Movie Maker, scripts/app/trailer.gd),
# then H.264 1080p MP4 with the music mixed with the game sounds (ffmpeg).
#   GODOT=/path/godot_console.exe FFMPEG=/path/ffmpeg.exe tools/trailer/make_videos.sh [bande|demo]...
# Outputs: build/video/caringie-*.mp4 (full quality) and caringie-*-20mo.mp4 (≤ 20 MB, Discord / Facebook)
# Music (CC0, OpenGameArt): tools/trailer/music/CREDITS.md
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT=${GODOT:-godot}
FFMPEG=${FFMPEG:-ffmpeg}
FFPROBE="${FFMPEG%ffmpeg*}ffprobe${FFMPEG##*ffmpeg}"
OUT=build/video
mkdir -p "$OUT"
kinds=("$@")
[ ${#kinds[@]} -eq 0 ] && kinds=(bande demo)

for k in "${kinds[@]}"; do
	case $k in
		# the trailer starts further into the track: its build-up lands on the end
		bande) music=tools/trailer/music/the_ancient_legend.mp3; start=${BANDE_MUSIC_START:-35}; name=caringie-bande-annonce ;;
		demo) music=tools/trailer/music/exploration.mp3; start=${DEMO_MUSIC_START:-0}; name=caringie-presentation ;;
		*) echo "inconnu : $k" >&2; exit 1 ;;
	esac
	if [ "${SKIP_RECORD:-}" = "" ]; then
		rm -f "$OUT/rec-$k.avi"
		"$GODOT" --path . --write-movie "$OUT/rec-$k.avi" --fixed-fps 30 -- --trailer=$k --palette=parchemin | tee "$OUT/rec-$k.txt"
	fi
	# TRIM: end of the hidden setup; FIN: last useful frame
	trim=$(grep -o "^TRIM [0-9.]*" "$OUT/rec-$k.txt" | tail -1 | cut -d' ' -f2)
	end=$(grep -o "^FIN [0-9.]*" "$OUT/rec-$k.txt" | tail -1 | cut -d' ' -f2)
	[ -z "$trim" ] && trim=0
	[ -z "$end" ] && end=$("$FFPROBE" -v error -show_entries format=duration -of csv=p=0 "$OUT/rec-$k.avi")
	dur=$(awk -v a="$trim" -v b="$end" 'BEGIN{printf "%.3f", b - a}')
	fo=$(awk -v d="$dur" 'BEGIN{printf "%.3f", d - 1.2}')
	# music: short fade-in (no fade from black on the picture), 1.2 s fade-out; game sounds at 35 %
	"$FFMPEG" -y -v error -stats -ss "$trim" -t "$dur" -i "$OUT/rec-$k.avi" -ss "$start" -i "$music" \
		-filter_complex "[1:a]atrim=0:$dur,asetpts=PTS-STARTPTS,afade=t=in:d=0.4,afade=t=out:st=$fo:d=1.2,volume=0.9[mus];[0:a]asetpts=PTS-STARTPTS,volume=0.35[sfx];[mus][sfx]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95[a];[0:v]setpts=PTS-STARTPTS,scale=1920:1080:flags=lanczos,fade=t=out:st=$fo:d=1.2[v]" \
		-map "[v]" -map "[a]" -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart \
		-c:a aac -b:a 192k "$OUT/$name.mp4"
	echo "$OUT/$name.mp4 ($dur s)"
	# light copy for Discord / Facebook: 2 passes, bitrate computed for ~19 MB (20 MB limit)
	kbps=$(awk -v d="$dur" 'BEGIN{printf "%d", 19 * 8192 / d - 128}')
	pass="$OUT/x264-$k"
	"$FFMPEG" -y -v error -i "$OUT/$name.mp4" -c:v libx264 -preset slow -b:v ${kbps}k -pass 1 -passlogfile "$pass" -an -f mp4 NUL 2>/dev/null || \
		"$FFMPEG" -y -v error -i "$OUT/$name.mp4" -c:v libx264 -preset slow -b:v ${kbps}k -pass 1 -passlogfile "$pass" -an -f mp4 /dev/null
	"$FFMPEG" -y -v error -i "$OUT/$name.mp4" -c:v libx264 -preset slow -b:v ${kbps}k -pass 2 -passlogfile "$pass" \
		-pix_fmt yuv420p -movflags +faststart -c:a aac -b:a 128k "$OUT/$name-20mo.mp4"
	rm -f "$pass"*
	echo "$OUT/$name-20mo.mp4 (${kbps} kb/s)"
	# PUBLISH=1: the light copy goes into docs/presentation/, dated today (to add to the README)
	if [ "${PUBLISH:-}" != "" ]; then
		mkdir -p docs/presentation
		cp "$OUT/$name-20mo.mp4" "docs/presentation/$(date +%F)_$name.mp4"
		echo "docs/presentation/$(date +%F)_$name.mp4"
	fi
done
