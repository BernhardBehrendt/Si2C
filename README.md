# Si2C — Silicon to Carbon

Your Mac reads text to you, and Claude Code talks to you and hears your answers.
Voices and transcription run locally on your Mac: no audio ever leaves it. Only the
Explain shortcut sends the selected text to Claude.

> [!IMPORTANT]
> **macOS on Apple Silicon (M1 or newer) only.** The voice and transcription models run on
> Apple's MLX framework, which needs an Apple Silicon chip. Intel Macs, Linux and Windows
> are not supported.

- **Read aloud:** select text in any app, press a shortcut, and hear it. German text gets a
  German voice, everything else an English voice.
- **Explain aloud:** select text, press a shortcut, and Claude retells it so that it is easy
  to follow by ear.
- **Claude speaks:** Claude Code speaks the short conversational part of its replies.
- **Claude asks out loud:** an agent asks you a question out loud, you answer by speaking,
  and the agent gets your answer as text.

## Requirements

- A Mac with Apple Silicon (M1 or newer). Tested on macOS 27.
- [Homebrew](https://brew.sh)
- About 5 GB of free disk space
- Optional: [Claude Code](https://claude.com/claude-code), signed in. Read aloud works
  without it; the other three features need it.

## Install

```sh
git clone https://github.com/BernhardBehrendt/Si2C.git
cd Si2C
./install.sh
```

That's all. The first run takes a few minutes, mostly for downloading the models. Keep the
`Si2C` folder where it is, because the commands are linked from it.

Try it:

1. Select some text in any app and press **Command+Control+S**.
2. In Claude Code, write "speak to me". Claude now also speaks its replies; "stop speaking"
   turns that off again.
3. The first time an agent asks you something out loud, macOS asks whether your terminal
   app may use the microphone. Allow it.

## Uninstall

```sh
cd Si2C
./uninstall.sh
```

It lists what it will remove and asks once before it starts. It removes only what the
installer added; whatever was on your Mac before, such as an `ffmpeg` you already had,
stays. Afterwards you can delete the `Si2C` folder.

Run it before you delete the folder: the record of what was installed is kept in there.

---

## Using it

### Keyboard shortcuts

| Shortcut | What it does |
|---|---|
| **Command+Control+S** | Read the selected text aloud |
| **Command+Control+E** | Explain the selected text: Claude retells it, then it is read aloud |
| **Command+Control+X** | Stop speaking and drop everything still waiting to be spoken |

The shortcuts also appear in each app's **Services** menu and in the right-click menu. To
change the keys, open System Settings → Keyboard → Keyboard Shortcuts → Services.

If a shortcut does nothing in an app that was already open during the installation, quit
and reopen that app once.

### In Claude Code

- **"speak to me"** turns spoken replies on, **"stop speaking"** turns them off. The setting
  is kept across sessions and projects. Speech starts off.
- **Spoken questions:** while speech is on and an agent needs a decision from you, it asks
  out loud. A small dialog shows that the microphone is recording. Speak your answer, then
  press **Return**. Press **Cancel** to answer in text instead.
- Several agents can ask at the same time. Their questions wait in line, and each answer
  goes back to the agent that asked.

### In the terminal

```sh
kokoro-say "Hello from Si2C."             # read text aloud (returns at once)
kokoro-say --de "Hallo"                   # force the German voice for very short texts
echo "some long text" | kokoro-explain    # have Claude retell it, then read it aloud
voice-ask --from "Me" "What should I do next?"   # ask out loud, prints your spoken answer
```

All commands are listed in the [command reference](#command-reference).

## How it works

### Read aloud, and Claude speaking

```mermaid
flowchart LR
    sel["Text selected<br/>in any app"] -- "Cmd+Ctrl+S" --> say
    cc["Claude Code reply<br/>(speech on)"] --> say
    say["kokoro-say<br/>queues the text and<br/>returns at once"] --> lang{"German<br/>text?"}
    lang -- no --> en["English voice<br/>Kokoro-82M"]
    lang -- yes --> de["German voice<br/>Thorsten Kokoro"]
    en --> spk(["🔊 Speakers"])
    de --> spk
```

Everything that should be spoken goes into one queue and is spoken in order, so texts
never talk over each other. The language is decided by counting common German and English
words, which works for sentences and longer texts.

### Explain aloud

```mermaid
flowchart LR
    sel["Text selected<br/>in any app"] -- "Cmd+Ctrl+E" --> exp["kokoro-explain"]
    exp -- "“One moment,<br/>I am reading it.”" --> say["kokoro-say"]
    exp -- "selected text" --> cl
    subgraph online ["Online"]
        cl["Claude retells it<br/>for listening"]
    end
    cl -- "retold text" --> say
    say --> spk(["🔊 Speakers"])
```

Claude keeps every fact, step and number, writes out abbreviations and drops formatting, so
the result sounds like a colleague talking you through it. German text is retold in German.
This is the only feature that sends text off your Mac.

### Claude asks out loud

```mermaid
sequenceDiagram
    participant A as Claude Code agent
    participant V as voice-ask
    actor Y as You
    A->>V: voice-ask --from "Agent A" "Deploy now?"
    Note over V: Waits its turn if other<br/>agents are already asking
    V->>Y: 🔊 "Question from Agent A. Deploy now?"
    V->>Y: 🎙 Opens the built-in microphone (Tink sound)<br/>and shows a "Recording" dialog
    Y->>V: Speaks the answer
    alt You press Return
        Note over V: Stops recording,<br/>Whisper transcribes on the Mac
        V-->>A: Your answer as text (exit code 0)
    else You press Cancel
        V-->>A: Exit code 2, the agent asks in text instead
    end
```

The recording is transcribed on your Mac; only the resulting text goes to the agent, just
like a typed answer. Before the microphone opens, `voice-ask` waits until everything else in
the speech queue has been spoken. It records with the Mac's built-in microphone, even when a
headset is the system input; you can choose another one in the
[configuration](#configuration).

## Configuration

The defaults are at the top of the scripts in `bin/`. To change something for your Mac
only, copy `config.example` to `~/.config/si2c/config` and set the variables there.

| Variable | Default | Meaning |
|---|---|---|
| `KOKORO_VOICE` | `af_heart` | English voice |
| `KOKORO_SPEED` | `1.05` | English speaking speed |
| `KOKORO_LANG` | `a` | `a` American, `b` British English |
| `KOKORO_MODEL` | `mlx-community/Kokoro-82M-bf16` | English model |
| `KOKORO_DE_SPEED` | `1.03` | German tempo, applied to the finished audio (1.0 = natural) |
| `KOKORO_DE_REPO` | `Thorsten-Voice/Kokoro` | German model repository |
| `KOKORO_DE_VOICE` | `thorsten` | German voice name inside that repository |
| `KOKORO_EXPLAIN_MODEL` | `sonnet` | Claude model used by the Explain shortcut |
| `KOKORO_CLAUDE` | found automatically | Path to Claude Code, if it is installed somewhere unusual |
| `VOICE_ASK_MIC` | empty | Microphone name; empty picks the Mac's built-in microphone |
| `VOICE_ASK_LANG` | empty | Transcription language, for example `de`; empty detects it |
| `VOICE_ASK_MAX_SECONDS` | `240` | Longest answer that is recorded |
| `VOICE_ASK_MODEL` | `mlx-community/whisper-large-v3-turbo-asr-fp16` | Transcription model |

Settings that are only in the scripts:

- **German pauses** (`bin/kokoro-de-gen`): `PARAGRAPH_PAUSE` 0.45 s, `LINE_PAUSE` 0.35 s,
  `JOIN_PAUSE` 0.2 s.
- **German checkpoint** (`bin/kokoro-de-gen`): `VARIANT`, for example `_ep10`.
- **Language detection** (`bin/kokoro-say`): the word lists in `detect_lang`.
- **Explain prompt** (`bin/kokoro-explain`): `PROMPT_TEMPLATE`.

Changing the scripts changes the defaults for everyone who pulls the change.

## Command reference

| Command | What it does |
|---|---|
| `kokoro-say "text"` | Queue text for speaking and return at once. The language is detected. |
| `kokoro-say --de "text"` / `--en "text"` | Force the German or English voice (use for very short texts). |
| `echo text \| kokoro-say` | Read the text from stdin. |
| `kokoro-say --stop` | Stop speaking, clear the queue, cancel an explanation that is still being written. |
| `kokoro-say --detect "text"` | Print `de` or `en` and speak nothing. |
| `echo text \| kokoro-explain` | Retell the text with Claude, then speak it. The last result is saved in `~/.cache/kokoro-say/last-explanation.txt`, Claude Code's messages in `explain.log` next to it. |
| `kokoro-explain --which-claude` | Print where Claude Code was found. |
| `voice-ask "question"` | Speak a question, record the answer, print the transcript. |

`voice-ask` options: `--from NAME` says who is asking, `--de` speaks the question in German,
`--lang CODE` sets the transcription language, `--no-speak` only shows the dialog. Answers
are transcribed in whatever language you speak.

`voice-ask` exit codes: `0` answer on stdout, `1` error, `2` cancelled, `3` nothing heard.

## Installer and uninstaller in detail

### `install.sh`

The installer can be run again at any time; finished steps are skipped. It:

1. checks for macOS on Apple Silicon and Homebrew,
2. installs `ffmpeg`, `espeak-ng` and `uv` with Homebrew,
3. installs `mlx-audio` (English voice and Whisper transcription) as a `uv` tool,
4. creates a separate Python environment for the German voice in `~/.local/share/kokoro-de`,
5. links the scripts from `bin/` into `~/.local/bin`, moving files that were in the way to
   `~/.local/share/si2c/backup`,
6. downloads the three models (about 2.3 GB) and tests each one, also without network,
7. installs the three shortcut services and sets their keys,
8. adds the voice instructions from `claude/CLAUDE-voice.md` to `~/.claude/CLAUDE.md`, unless
   they are already there.

| Option | Effect |
|---|---|
| `--skip-shortcuts` | Do not install the keyboard shortcuts |
| `--skip-claude-md` | Do not touch `~/.claude/CLAUDE.md` |
| `--skip-models` | Do not download the models now; they download on first use |

**Updating:** `git pull` updates the scripts right away, because they are linked. Run
`./install.sh` again only when an update changes dependencies or the shortcut services.
Installed before the project was called Si2C? Run `./install.sh` once after pulling: it moves
your settings from `~/.config/kokoro-voice` to `~/.config/si2c`.

**Claude Code instructions:** the installer never changes voice sections that already exist
in `~/.claude/CLAUDE.md`, so your own edits there stay. To take over a newer version of
`claude/CLAUDE-voice.md`, copy the sections over by hand.

### `uninstall.sh`

The installer notes everything it adds in the file `.installed` in the `Si2C` folder (not
tracked by git). The uninstaller removes only what is noted there and lists everything else
as "kept". Depending on what the installer added, that is:

- the script links in `~/.local/bin`,
- the three shortcut services and their keys,
- `mlx-audio` and the German voice environment,
- the three models, including their files in the shared Hugging Face cache, as long as no
  other model uses them,
- the two voice sections in `~/.claude/CLAUDE.md`; the rest of the file stays, and the
  previous version is kept as `CLAUDE.md.before-kokoro-uninstall`,
- the settings in `~/.config/si2c` and the queues in `~/.cache`,
- the Homebrew packages `ffmpeg`, `espeak-ng` and `uv`, the libraries only they needed, and
  uv's download cache.

| Option | Effect |
|---|---|
| `--dry-run` | Only show what would be removed and what is kept |
| `--yes` | Do not ask before starting |
| `--keep-models` | Keep the downloaded models |
| `--keep-claude-md` | Do not touch `~/.claude/CLAUDE.md` |
| `--all` | Remove everything Si2C uses, even what was there before the installer ran (never the Homebrew packages) |

Without the `.installed` file (for example after an installation by hand), the uninstaller
stops without changing anything; use `--all --dry-run` to see what `--all` would remove.

Never removed: the `Si2C` folder itself and the files in `~/.local/share/si2c/backup`.
Microphone access for your terminal can be withdrawn in System Settings → Privacy & Security
→ Microphone.

## Under the hood

```mermaid
flowchart LR
    subgraph triggers ["Triggers"]
        keys["Shortcuts<br/>Cmd+Ctrl+S · E · X"]
        cc["Claude Code"]
    end
    subgraph scripts ["Scripts in ~/.local/bin"]
        exp["kokoro-explain"]
        say["kokoro-say<br/>speech queue"]
        ask["voice-ask<br/>question queue"]
        degen["kokoro-de-gen<br/>→ ffmpeg → kokoro-play"]
    end
    subgraph mac ["Models, on the Mac"]
        en["Kokoro-82M · MLX"]
        de["Thorsten Kokoro · PyTorch"]
        wh["Whisper large-v3-turbo · MLX"]
    end
    subgraph online ["Online"]
        claude["Claude"]
    end
    keys --> say
    keys --> exp
    cc -- "replies" --> say
    cc -- "questions" --> ask
    exp <--> claude
    exp --> say
    ask --> say
    ask -- "recording" --> wh
    say -- "English" --> en
    say -- "German" --> degen --> de
```

| Part | Model | Runs in |
|---|---|---|
| English voice | `mlx-community/Kokoro-82M-bf16` | `mlx-audio` uv tool |
| German voice | `Thorsten-Voice/Kokoro` | `~/.local/share/kokoro-de` (PyTorch) |
| Transcription | `mlx-community/whisper-large-v3-turbo-asr-fp16` | `mlx-audio` uv tool |

The speech queue and its lock live in `~/.cache/kokoro-say`, the question queue in
`~/.cache/voice-ask`. The models are in the Hugging Face cache, `~/.cache/huggingface`.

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

## Known limits

- Whisper can invent a short phrase such as "Thank you." when a recording contains only
  silence or room noise, so an unanswered `voice-ask` may return that instead of exit code 3.
- Paths longer than about 160 characters to the speech data break the English voice. This
  only matters if your home folder path is unusually long.
- macOS stores the shortcut services per user. After an update that changes them, run
  `./install.sh` again.

## Credits

- [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) by hexgrad (Apache-2.0), the English
  voice, run through [mlx-audio](https://github.com/Blaizzy/mlx-audio).
- [Thorsten-Voice Kokoro](https://huggingface.co/Thorsten-Voice/Kokoro) (Apache-2.0), a German
  fine-tune of Kokoro-82M on the public-domain [Thorsten-Voice](https://www.thorsten-voice.de/)
  dataset, made with [kikiri-tts](https://github.com/semidark/kikiri-tts).
- [Whisper large-v3-turbo](https://huggingface.co/openai/whisper-large-v3-turbo) by OpenAI
  (MIT), converted for MLX by [mlx-community](https://huggingface.co/mlx-community).

## License

The scripts in this repository are under the [MIT License](LICENSE). The models are
downloaded during installation and keep their own licenses, listed above.
