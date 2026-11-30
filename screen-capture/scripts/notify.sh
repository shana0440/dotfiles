set -euo pipefail
umask 077

kind="${1:-}"
file_path="${2:-}"
[[ -s "$file_path" ]] || exit 0

case "$kind" in
    screenshot)
        title="Screenshot saved"
        icon="camera-photo"
        image_path="$file_path"
        ;;
    recording)
        title="Screen recording saved"
        icon="camera-video"
        image_path=""
        preview_directory="${XDG_CACHE_HOME:-$HOME/.cache}/screen-capture/previews"
        mkdir -p -- "$preview_directory"
        preview_path=$(mktemp --suffix=.png "$preview_directory/Recording-XXXXXX")
        if timeout 10s ffmpeg -nostdin -hide_banner -loglevel error -y \
            -i "$file_path" -frames:v 1 -vf 'scale=480:-2' "$preview_path" && [[ -s "$preview_path" ]]; then
            image_path="$preview_path"
        else
            rm -f -- "$preview_path"
        fi
        ;;
    *) exit 2 ;;
esac

hints=(--hint string:desktop-entry:screen-capture)
[[ -z "$image_path" ]] || hints+=(--hint "string:image-path:$image_path")

forget_quickshell_crash_relaunch_environment() {
    unset "${!__QUICKSHELL_CRASH_@}"
}

show_in_file_manager() {
    local file_uri
    file_uri=$(python3 -c 'import sys; from pathlib import Path; print(Path(sys.argv[1]).absolute().as_uri())' "$1")
    busctl --user call org.freedesktop.FileManager1 /org/freedesktop/FileManager1 \
        org.freedesktop.FileManager1 ShowItems ass 1 "$file_uri" ""
}

actions=()
[[ "$kind" != screenshot ]] || actions+=(--action edit=Edit)
actions+=(--action open=Open)

action=$(timeout 1h notify-send --app-name "Screen Capture" --icon "$icon" --wait "${actions[@]}" \
    "${hints[@]}" -- "$title" "$file_path") || true
case "$action" in
    open) show_in_file_manager "$file_path" ;;
    edit)
        forget_quickshell_crash_relaunch_environment
        quickshell ipc call screenshotEditor open "$file_path"
        ;;
esac
