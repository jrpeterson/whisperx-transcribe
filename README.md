# WhisperX transcription + diarization wrapper

A small, reproducible setup for turning recorded conversations into **speaker-labeled transcripts** — entirely on a local machine. Built around [WhisperX](https://github.com/m-bain/whisperX) (Whisper transcription + word-level alignment + [pyannote](https://github.com/pyannote/pyannote-audio) speaker diarization).

`transcribe.sh` is a thin, documented wrapper that picks sensible defaults, runs the full pipeline, and writes five output formats per file.

## Why local

- **Privacy:** audio never leaves the machine. There is no cloud API. The only network call is a one-time model download from Hugging Face.
- **Cost:** $0. All models are free and run offline after the initial download.

> Transcripts and audio are deliberately git-ignored (`output/`, `testclip/`, `*.m4a` …). This repo contains only the tooling, never the content.

## Setup

Requires [`ffmpeg`](https://ffmpeg.org/) and [`uv`](https://github.com/astral-sh/uv) (or any way to make a Python 3.12 venv).

```bash
# 1. Isolated environment (PyTorch/CTranslate2 have no Python 3.14 wheels yet — pin 3.12)
uv venv --python 3.12 .venv
uv pip install --python .venv/bin/python whisperx

# 2. Hugging Face token (read-only) for the gated diarization model
export HF_TOKEN=hf_xxx          # put this in your shell profile

# 3. Accept the model license (one-time, while logged into the same HF account):
#    https://hf.co/pyannote/speaker-diarization-community-1
```

## Usage

```bash
./transcribe.sh [options] <audio1> [audio2 ...]
```

| Command | What it does |
|---|---|
| `./transcribe.sh "a.m4a"` | Transcribe + diarize one English file |
| `./transcribe.sh "a.m4a" "b.m4a"` | Batch — models load once, reused across files |
| `./transcribe.sh -l es "spanish.m4a"` | Transcribe a known non-English language |
| `./transcribe.sh -l auto "unknown.m4a"` | Auto-detect the language |
| `./transcribe.sh -t -l fr "french.m4a"` | Translate foreign audio **into English** |
| `./transcribe.sh -h` | Help |

**Options:** `-l/--language <code>` (default `en`, or `auto`), `-t/--translate`, `-m/--model <name>` (default `large-v3`), `-o/--output <dir>`, `-h/--help`.

**Language default is English on purpose.** Whisper's auto-detect samples only the first ~30s and occasionally mislabels English audio (then the whole transcript is wrong). A fixed default avoids that; `-l auto` is there when the language is genuinely unknown.

**Translation only ever goes _into_ English** (a Whisper constraint). In translate mode, word-level alignment is auto-skipped — aligning translated English against a source-language phonetic model produces junk word timings. Segment-level timestamps and speaker labels are still produced.

## Output

Per input file, written to `output/<name>/` (or `output/batch_<timestamp>/` for multiple files):

| Format | Use |
|---|---|
| `.txt` | Readable transcript with `[SPEAKER_XX]` labels |
| `.srt` / `.vtt` | Subtitles with timestamps + speakers |
| `.tsv` | Spreadsheet-friendly (start/end/text) |
| `.json` | Full word-level timing + speaker data |

Speaker labels (`SPEAKER_00`, `SPEAKER_01`, …) are anonymous cluster IDs assigned per file — they are **not** stable across files.

## How it works

1. **Transcribe** — faster-whisper (CTranslate2) runs the Whisper model over VAD-detected speech.
2. **Align** — a wav2vec2 model snaps each word to precise timestamps (skipped when translating).
3. **Diarize** — pyannote `speaker-diarization-community-1` clusters speakers; labels are merged back onto the words.

## Performance

CPU-only on Apple Silicon — WhisperX's transcription engine (CTranslate2) does **not** use the Metal GPU on macOS. Benchmarks on an M5 Pro (24 GB), `large-v3`, `int8`:

| Stage | ~25-min recording |
|---|---|
| Transcription | ~8m45s |
| Alignment | ~30s |
| Diarization | ~11.5 min |
| **Total** | **~20 min (~0.8× realtime)** |

Diarization dominates. Budget ~20 min of compute per ~25-min file; run plugged in. Models are cached after the first run.
