#!/usr/bin/env bash
# High-accuracy OCR script for Ambxst (Vietnamese + English)
set -eo pipefail

TESS_DIR="${HOME}/.local/share/tessdata"
LANGS="${2:-vie+eng}"

IMAGE_INPUT="${1:-}"
TEMP_DIR=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/ambxst-scan.XXXXXX")
trap 'rm -rf -- "$TEMP_DIR"' EXIT
RAW_IMG="$TEMP_DIR/raw.png"
PROC_IMG="$TEMP_DIR/proc.png"

if [ -n "$IMAGE_INPUT" ] && [ -f "$IMAGE_INPUT" ]; then
    cp "$IMAGE_INPUT" "$RAW_IMG"
    if [[ -n ${XDG_RUNTIME_DIR:-} && $IMAGE_INPUT == "$XDG_RUNTIME_DIR/ambxst_scan.png" ]]; then
        rm -f -- "$IMAGE_INPUT"
    fi
else
    # Let user select region on screen
    COORDS=$(slurp 2>/dev/null || true)
    if [ -z "$COORDS" ]; then
        exit 0
    fi
    grim -g "$COORDS" "$RAW_IMG"
fi

if [[ ${3:-ocr} == qr ]]; then
    if result=$(zbarimg --quiet --raw "$RAW_IMG" 2>/dev/null) && [[ -n $result ]]; then
        printf '%s' "$result" | wl-copy
        notify-send "QR / Barcode" "Content copied to clipboard"
    else
        notify-send "QR / Barcode" "No code detected" -u low
    fi
    exit 0
fi

# Preprocessing with ImageMagick for highest character recognition accuracy
# - Resample/scale 200% with Mitchell filter
# - Convert to grayscale
# - Sharpen edges with unsharp mask
if command -v magick >/dev/null 2>&1; then
    magick "$RAW_IMG" -colorspace Gray -filter Mitchell -resize 200% -unsharp 1.5x1+0.7+0.02 "$PROC_IMG"
elif command -v convert >/dev/null 2>&1; then
    convert "$RAW_IMG" -colorspace Gray -filter Mitchell -resize 200% -unsharp 1.5x1+0.7+0.02 "$PROC_IMG"
else
    cp "$RAW_IMG" "$PROC_IMG"
fi

TESS_ARGS=("-l" "$LANGS")
if [ -d "$TESS_DIR" ] && [ -f "$TESS_DIR/vie.traineddata" ]; then
    TESS_ARGS+=("--tessdata-dir" "$TESS_DIR")
fi

# Run tesseract with PSM 6 (single uniform block) or fallback to PSM 3 (auto)
TEXT=$(tesseract "$PROC_IMG" stdout "${TESS_ARGS[@]}" --psm 6 2>/dev/null || true)
if [ -z "$(echo "$TEXT" | tr -d '[:space:]')" ]; then
    TEXT=$(tesseract "$PROC_IMG" stdout "${TESS_ARGS[@]}" --psm 3 2>/dev/null || true)
fi

TRIMMED_TEXT=$(echo "$TEXT" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

if [ -n "$TRIMMED_TEXT" ]; then
    printf '%s' "$TRIMMED_TEXT" | wl-copy
    notify-send "OCR Result" "Text copied to clipboard" -i edit-paste -t 4000
else
    notify-send "OCR Result" "No text detected in selected area" -u low -i dialogue-error -t 3000
fi
