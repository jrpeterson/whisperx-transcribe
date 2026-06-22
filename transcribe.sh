#!/usr/bin/env bash
# Transcribe (and optionally translate) + diarize audio with WhisperX.
# Fully local, CPU on Apple Silicon. Audio never leaves your machine; the
# HF_TOKEN is only used to download the gated pyannote diarization model.
#
# Usage:
#   ./transcribe.sh [options] <audio1> [audio2 ...]
#
# Options:
#   -l, --language <code>  Source language (default: en). Use "auto" to let
#                          Whisper detect it from the audio.
#   -t, --translate        Translate to English instead of transcribing.
#                          (Whisper only translates INTO English. Word-level
#                          alignment is skipped for translation — see note.)
#   -m, --model <name>     Whisper model (default: large-v3).
#   -o, --output <dir>     Output directory (default: output/<filename> for a
#                          single file, output/batch_<timestamp> for several).
#   -h, --help             Show this help.
#
# Examples:
#   ./transcribe.sh "/path/a.m4a"                      # English, one file
#   ./transcribe.sh "/path/a.m4a" "/path/b.m4a"        # batch, models load once
#   ./transcribe.sh -l es "/path/spanish.m4a"          # transcribe Spanish
#   ./transcribe.sh -l auto "/path/unknown.m4a"        # auto-detect language
#   ./transcribe.sh -t -l fr "/path/french.m4a"        # French audio -> English

set -euo pipefail
cd "$(dirname "$0")"

# --- defaults ---------------------------------------------------------------
MODEL="large-v3"
LANGUAGE="en"        # "auto" => omit --language so Whisper detects it
TASK="transcribe"    # or "translate" (always produces English)
OUTDIR=""            # empty => derived from the input file(s) below

usage() { sed -n '2,/^$/p' "$0"; }   # print the comment header (until first blank line)

# --- parse options ----------------------------------------------------------
FILES=()
while [ $# -gt 0 ]; do
  case "$1" in
    -l|--language) LANGUAGE="$2"; shift 2 ;;
    -t|--translate) TASK="translate"; shift ;;
    -m|--model)    MODEL="$2"; shift 2 ;;
    -o|--output)   OUTDIR="$2"; shift 2 ;;
    -h|--help)     usage; exit 0 ;;
    -*)            echo "ERROR: unknown option: $1" >&2; usage; exit 1 ;;
    *)             FILES+=("$1"); shift ;;
  esac
done

if [ "${#FILES[@]}" -eq 0 ]; then
  echo "ERROR: no audio file given." >&2
  usage
  exit 1
fi

if [ -z "${HF_TOKEN:-}" ]; then
  echo "ERROR: HF_TOKEN is not set in this shell. Open a new terminal (so .zshrc loads) or run: export HF_TOKEN=..." >&2
  exit 1
fi

# --- derive output directory ------------------------------------------------
if [ -z "$OUTDIR" ]; then
  if [ "${#FILES[@]}" -eq 1 ]; then
    OUTDIR="output/$(basename "${FILES[0]%.*}")"
  else
    OUTDIR="output/batch_$(date +%Y%m%d_%H%M%S)"
  fi
fi
mkdir -p "$OUTDIR"

# --- build the WhisperX argument list ---------------------------------------
# All audio files go to ONE whisperx process, so the models load only once and
# are reused across files. Each file's outputs are named after that file.
WX_ARGS=("${FILES[@]}"
  --model "$MODEL"
  --task "$TASK"
  --compute_type int8
  --diarize
  --hf_token "$HF_TOKEN"
  --output_dir "$OUTDIR"
  --output_format all
  --print_progress True)

# Pin the language unless the user asked for auto-detection.
if [ "$LANGUAGE" != "auto" ]; then
  WX_ARGS+=(--language "$LANGUAGE")
fi

# Aligning translated English against a source-language phonetic model gives
# garbage word timings, so skip alignment when translating.
if [ "$TASK" = "translate" ]; then
  WX_ARGS+=(--no_align)
  echo ">> Translation mode: output will be English; word-level alignment skipped."
fi

# --- run --------------------------------------------------------------------
echo ">> Files:     ${FILES[*]}"
echo ">> Model:     $MODEL   Task: $TASK   Language: $LANGUAGE"
echo ">> Output ->  $OUTDIR"

.venv/bin/whisperx "${WX_ARGS[@]}"

echo ">> Done. Results written to $OUTDIR (.txt .srt .vtt .tsv .json per file)"
