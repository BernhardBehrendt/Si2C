# kokoro-voice

Local text-to-speech and speech-to-text for macOS on Apple Silicon, wired into keyboard
shortcuts and into Claude Code. Everything runs on the Mac; no audio or text is sent to a
speech service.

What you get:

- **Read aloud:** select text in any app and press a shortcut to hear it. German text is
  detected and read by a German voice, everything else by an English voice.
- **Explain aloud:** select text and have Claude retell it for listening, in the text's language.
- **Claude speaks:** Claude Code can speak the short conversational part of its replies.
- **Claude asks out loud:** agents can ask a spoken question, record your spoken answer and
  get it back as text. Several agents queue up, and each gets its own answer.

## Install

Requirements: a Mac with Apple Silicon and [Homebrew](https://brew.sh). For the Explain
shortcut, Claude Code must be installed (`~/.local/bin/claude`) and signed in.

```sh
git clone git@github.com:BernhardBehrendt/kokoro-voice.git
cd kokoro-voice
./install.sh
```

The installer is safe to run again; finished steps are skipped. It:

1. installs `ffmpeg`, `espeak-ng` and `uv` with Homebrew,
2. installs `mlx-audio` (English voice and Whisper transcription) as a `uv` tool,
3. creates a separate Python environment for the German voice in `~/.local/share/kokoro-de`,
4. links the scripts from `bin/` into `~/.local/bin`,
5. downloads the three models (about 2.3 GB) and tests each one, including offline,
6. installs the three shortcut services and binds their keys,
7. adds the voice instructions to `~/.claude/CLAUDE.md` if they are not there yet.

Options: `--skip-shortcuts`, `--skip-claude-md`, `--skip-models`.

Because the scripts are linked, keep the checkout where it is. `git pull` updates the
scripts immediately; run `./install.sh` again only when dependencies or services changed.

After installing:

- The first spoken question makes macOS ask for microphone access for your terminal app.
- If a shortcut does not react in an app that was already open, quit and reopen that app.
- Speech in Claude Code starts off. Say "speak to me" to turn it on, "stop speaking" to turn it off.

## Shortcuts

| Shortcut | Action |
|---|---|
| Command+Control+S | Speak the selected text |
| Command+Control+E | Explain the selected text (Claude retells it, then it is spoken) |
| Command+Control+X | Stop speaking and clear the queue |

The keys can be changed in System Settings → Keyboard → Keyboard Shortcuts → Services.
The services also appear in each app's Services menu and in the right-click menu.

## Commands

| Command | What it does |
|---|---|
| `kokoro-say "text"` | Queue text for speaking and return immediately. Language is detected. |
| `kokoro-say --de "text"` / `--en "text"` | Force the German or English voice (use for very short texts). |
| `kokoro-say --stop` | Stop speaking, clear the queue, cancel a pending explanation. |
| `kokoro-say --detect "text"` | Print `de` or `en` and speak nothing. |
| `echo text \| kokoro-explain` | Retell the text with Claude, then speak it. |
| `voice-ask --from "Agent A" "question"` | Speak a question, record the answer, print the transcript. |

`voice-ask` shows a dialog while it records; press Return when you have finished speaking.
Exit codes: `0` answer on stdout, `2` cancelled, `3` nothing heard, `1` error. Add `--de`
to have the question spoken in German; answers are transcribed in whatever language you speak.

## Settings

Defaults live at the top of the scripts in `bin/`. Changing them there changes them for
every machine once committed.

For one machine only, copy `config.example` to `~/.config/kokoro-voice/config` and set
the variables there. The file is read by `kokoro-say`, `kokoro-explain` and `voice-ask`.

| Variable | Default | Meaning |
|---|---|---|
| `KOKORO_VOICE` | `af_heart` | English voice |
| `KOKORO_SPEED` | `1.15` | English speaking speed |
| `KOKORO_LANG` | `a` | `a` American, `b` British English |
| `KOKORO_DE_SPEED` | `1.12` | German tempo, applied to the finished audio (1.0 = natural) |
| `KOKORO_DE_REPO` | `Thorsten-Voice/Kokoro` | German model repository |
| `KOKORO_DE_VOICE` | `thorsten` | German voice name inside that repository |
| `KOKORO_EXPLAIN_MODEL` | `sonnet` | Claude model used by the Explain shortcut |
| `VOICE_ASK_MIC` | empty | Microphone name; empty picks the Mac's built-in microphone |
| `VOICE_ASK_LANG` | empty | Transcription language; empty detects it |
| `VOICE_ASK_MAX_SECONDS` | `240` | Longest answer that is recorded |

Settings that are only in the files:

- **German pauses** (`bin/kokoro-de-gen`): `PARAGRAPH_PAUSE` 0.45 s, `LINE_PAUSE` 0.35 s,
  `JOIN_PAUSE` 0.2 s.
- **German checkpoint** (`bin/kokoro-de-gen`): `VARIANT`, for example `_ep10`.
- **Language detection** (`bin/kokoro-say`): the word lists in `detect_lang`.
- **Explain prompt** (`bin/kokoro-explain`): `PROMPT_TEMPLATE`.

To try the Hessian dialect voice, set `KOKORO_DE_REPO=Thorsten-Voice/Kokoro-Hessisch` and
`KOKORO_DE_VOICE=hessisch` in the config file and run one German sentence while online, so
the model can download.

## Claude Code integration

`claude/CLAUDE-voice.md` holds two sections that the installer appends to
`~/.claude/CLAUDE.md`:

- **Spoken output (Kokoro):** the `Speech state: ON/OFF` switch and how Claude uses `kokoro-say`.
- **Spoken questions (voice-ask):** when and how agents ask out loud.

The installer never changes sections that already exist, so edits you make on one machine
stay local. To share an edit, change `claude/CLAUDE-voice.md` and update the other
machines' `CLAUDE.md` by hand.

## How it works

```
selection ──▶ Kokoro - speak.workflow ──▶ kokoro-say ──▶ queue ──▶ worker
                                                                     ├─ English: mlx-audio Kokoro, streamed
                                                                     └─ German:  kokoro-de-gen ─▶ ffmpeg (tempo) ─▶ kokoro-play
selection ──▶ Kokoro - explain.workflow ──▶ kokoro-explain ──▶ claude -p ──▶ kokoro-say
agent ──▶ voice-ask ──▶ kokoro-say (question) ──▶ ffmpeg (record) ──▶ dialog ──▶ Whisper ──▶ stdout
```

| Part | Model | Runs in |
|---|---|---|
| English voice | `mlx-community/Kokoro-82M-bf16` | `mlx-audio` uv tool |
| German voice | `Thorsten-Voice/Kokoro` (Kokoro fine-tune, Apache-2.0) | `~/.local/share/kokoro-de` (PyTorch) |
| Transcription | `mlx-community/whisper-large-v3-turbo-asr-fp16` | `mlx-audio` uv tool |

State lives in `~/.cache/kokoro-say` (speech queue and lock) and `~/.cache/voice-ask`
(question queue and lock). Models are in the Hugging Face cache, `~/.cache/huggingface`.

Design decisions worth knowing before changing things:

- **The German voice has its own environment** because the model needs modified versions of
  the `kokoro` and `misaki` libraries (pinned by commit in `requirements-de.txt`). The English
  setup is never touched by it.
- **German is generated at natural speed and sped up afterwards.** The model's own speed
  setting swallows word endings ("eigene" becomes "eigen"). `ffmpeg`'s `atempo` keeps every sound.
- **German is played by `kokoro-play`, not `ffplay`.** `ffplay` skips audio whenever a live
  stream stalls, which cut off the beginning of every text while the model was loading.
- **Pauses are set explicitly.** The silence the model puts around each passage is trimmed
  and replaced by the pause constants, counting quiet word endings towards the pause.
- **Everything runs offline after installation.** The scripts set `HF_HUB_OFFLINE=1`. To
  fetch a different model, run it once with `HF_HUB_OFFLINE=0`.
- **`voice-ask` uses the built-in microphone by default**, never a headset, even when the
  headset is the system input.
- **Language detection is a word count** of common German and English words. It is reliable
  for sentences and articles; a two-word text falls back to English.

Known limits:

- Whisper can invent a short phrase such as "Thank you." when a recording contains only
  silence or room noise, so an unanswered `voice-ask` may return that instead of exit code 3.
- Speech-data paths longer than about 160 characters break the English voice. This only
  matters if the home folder path is unusually long.
- The shortcut services are stored by macOS per user; after an update that changes them,
  run `./install.sh` again.

## Uninstall

```sh
rm ~/.local/bin/{kokoro-say,kokoro-explain,kokoro-de-gen,kokoro-play,voice-ask}
rm -rf ~/Library/Services/Kokoro\ -\ {speak,explain,stop}.workflow
rm -rf ~/.local/share/kokoro-de ~/.cache/kokoro-say ~/.cache/voice-ask
uv tool uninstall mlx-audio
```

Then remove the two voice sections from `~/.claude/CLAUDE.md`. The models are in
`~/.cache/huggingface`; delete that folder if nothing else on the Mac uses it.
