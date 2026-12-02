#!/usr/bin/env bash
# Bande-annonce et présentation de Caringie : enregistrement (Movie Maker de Godot, scripts/app/trailer.gd),
# puis MP4 H.264 1080p avec la musique mêlée aux sons du jeu (ffmpeg).
#   GODOT=/chemin/godot_console.exe FFMPEG=/chemin/ffmpeg.exe tools/trailer/make_videos.sh [bande|demo]...
# Sorties : build/video/caringie-*.mp4 (qualité pleine) et caringie-*-20mo.mp4 (≤ 20 Mo, Discord / Facebook)
# Musiques (CC0, OpenGameArt) : tools/trailer/music/CREDITS.md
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
		# la bande-annonce part plus loin dans le morceau : sa montée tombe sur la fin
		bande) music=tools/trailer/music/the_ancient_legend.mp3; start=${BANDE_MUSIC_START:-35}; name=caringie-bande-annonce ;;
		demo) music=tools/trailer/music/exploration.mp3; start=${DEMO_MUSIC_START:-0}; name=caringie-presentation ;;
		*) echo "inconnu : $k" >&2; exit 1 ;;
	esac
	if [ "${SKIP_RECORD:-}" = "" ]; then
		rm -f "$OUT/rec-$k.avi"
		"$GODOT" --path . --write-movie "$OUT/rec-$k.avi" --fixed-fps 30 -- --trailer=$k --palette=parchemin | tee "$OUT/rec-$k.txt"
	fi
	# TRIM : fin de la mise en place cachée ; FIN : dernière image utile
	trim=$(grep -o "^TRIM [0-9.]*" "$OUT/rec-$k.txt" | tail -1 | cut -d' ' -f2)
	end=$(grep -o "^FIN [0-9.]*" "$OUT/rec-$k.txt" | tail -1 | cut -d' ' -f2)
	[ -z "$trim" ] && trim=0
	[ -z "$end" ] && end=$("$FFPROBE" -v error -show_entries format=duration -of csv=p=0 "$OUT/rec-$k.avi")
	dur=$(awk -v a="$trim" -v b="$end" 'BEGIN{printf "%.3f", b - a}')
	fo=$(awk -v d="$dur" 'BEGIN{printf "%.3f", d - 1.2}')
	# musique : fondu d'entrée court (pas de fondu au noir à l'image), sortie 1,2 s ; sons du jeu à 35 %
	"$FFMPEG" -y -v error -stats -ss "$trim" -t "$dur" -i "$OUT/rec-$k.avi" -ss "$start" -i "$music" \
		-filter_complex "[1:a]atrim=0:$dur,asetpts=PTS-STARTPTS,afade=t=in:d=0.4,afade=t=out:st=$fo:d=1.2,volume=0.9[mus];[0:a]asetpts=PTS-STARTPTS,volume=0.35[sfx];[mus][sfx]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95[a];[0:v]setpts=PTS-STARTPTS,scale=1920:1080:flags=lanczos,fade=t=out:st=$fo:d=1.2[v]" \
		-map "[v]" -map "[a]" -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart \
		-c:a aac -b:a 192k "$OUT/$name.mp4"
	echo "$OUT/$name.mp4 ($dur s)"
	# copie légère pour Discord / Facebook : 2 passes, débit calculé pour ~19 Mo (limite 20 Mo)
	kbps=$(awk -v d="$dur" 'BEGIN{printf "%d", 19 * 8192 / d - 128}')
	pass="$OUT/x264-$k"
	"$FFMPEG" -y -v error -i "$OUT/$name.mp4" -c:v libx264 -preset slow -b:v ${kbps}k -pass 1 -passlogfile "$pass" -an -f mp4 NUL 2>/dev/null || \
		"$FFMPEG" -y -v error -i "$OUT/$name.mp4" -c:v libx264 -preset slow -b:v ${kbps}k -pass 1 -passlogfile "$pass" -an -f mp4 /dev/null
	"$FFMPEG" -y -v error -i "$OUT/$name.mp4" -c:v libx264 -preset slow -b:v ${kbps}k -pass 2 -passlogfile "$pass" \
		-pix_fmt yuv420p -movflags +faststart -c:a aac -b:a 128k "$OUT/$name-20mo.mp4"
	rm -f "$pass"*
	echo "$OUT/$name-20mo.mp4 (${kbps} kb/s)"
	# PUBLISH=1 : la copie légère versée dans docs/presentation/, datée du jour (à ajouter au README)
	if [ "${PUBLISH:-}" != "" ]; then
		mkdir -p docs/presentation
		cp "$OUT/$name-20mo.mp4" "docs/presentation/$(date +%F)_$name.mp4"
		echo "docs/presentation/$(date +%F)_$name.mp4"
	fi
done
