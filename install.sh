#!/bin/zsh
# Si2C installer: local text-to-speech and speech-to-text for macOS on Apple
# Silicon, with read-aloud keyboard shortcuts and voice in/out for Claude Code.
#
#   ./install.sh                    install or update everything
#   ./install.sh --skip-shortcuts   do not install the keyboard-shortcut services
#   ./install.sh --skip-claude-md   do not touch ~/.claude/CLAUDE.md
#   ./install.sh --skip-models      do not download and test the models now
#
# Safe to run again at any time: finished steps are detected and skipped.
# Whatever the installer adds is noted in the file .installed in this folder, so that
# ./uninstall.sh removes only that and leaves alone what was on the Mac before.
# The scripts are linked from this checkout, so keep the folder where it is;
# "git pull" then updates them without reinstalling.

set -e
setopt null_glob

REPO=${0:A:h}
BIN=$HOME/.local/bin
DE_ENV=$HOME/.local/share/kokoro-de
BACKUP=$HOME/.local/share/si2c/backup/$(date +%Y%m%d-%H%M%S)
RECORD=$REPO/.installed
HF_CACHE=${HF_HUB_CACHE:-${HF_HOME:-$HOME/.cache/huggingface}/hub}
MLX_AUDIO_VERSION=0.6.5
SPACY_EN=https://github.com/explosion/spacy-models/releases/download/en_core_web_sm-3.8.0/en_core_web_sm-3.8.0-py3-none-any.whl
EN_MODEL=mlx-community/Kokoro-82M-bf16
STT_MODEL=mlx-community/whisper-large-v3-turbo-asr-fp16
DE_MODEL=Thorsten-Voice/Kokoro

shortcuts=1 claude_md=1 models=1
for arg in "$@"; do
  case $arg in
    --skip-shortcuts) shortcuts=0 ;;
    --skip-claude-md) claude_md=0 ;;
    --skip-models) models=0 ;;
    -h|--help) sed -n '2,15p' $0 | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) print -u2 "Unknown option: $arg (try --help)"; exit 1 ;;
  esac
done

step() { print -P "\n%B==> $1%b" }
info() { print "    $1" }
fail() { print -u2 "\nERROR: $1"; exit 1 }
# Notes one thing this installer adds, just before adding it. uninstall.sh reads the file.
record() { grep -qFx -- "$1" $RECORD 2>/dev/null || print -r -- "$1" >> $RECORD }

# --- 1. Checks -----------------------------------------------------------------
step "Checking this Mac"
[[ $(uname -s) == Darwin ]] || fail "This setup is for macOS only."
[[ $(uname -m) == arm64 ]] || fail "The speech models need Apple Silicon (arm64)."
if ! command -v brew >/dev/null; then
  [[ -x /opt/homebrew/bin/brew ]] && eval "$(/opt/homebrew/bin/brew shellenv)"
fi
command -v brew >/dev/null || fail "Homebrew is required. Install it from https://brew.sh and run this again."
info "macOS on Apple Silicon with Homebrew: ok"

# Before the project was called Si2C, its settings and backups were in folders named
# kokoro-voice. Move them, and update the install record and ~/.claude/CLAUDE.md to match.
for old new in $HOME/.config/kokoro-voice $HOME/.config/si2c \
               $HOME/.local/share/kokoro-voice $HOME/.local/share/si2c; do
  if [[ -d $old && -e $new ]]; then
    info "Note: $old is from an earlier version; $new already exists, so it was left alone."
    continue
  elif [[ -d $old ]]; then
    mv $old $new
    info "Moved $old to $new"
  fi
  # the record entry is updated also when the old folder was never created
  if [[ -f $RECORD ]] && grep -qFx -- "path $old" $RECORD; then
    awk -v o="path $old" -v n="path $new" '$0 == o { $0 = n } 1' $RECORD > $RECORD.tmp
    cat $RECORD.tmp > $RECORD && rm -f $RECORD.tmp
  fi
done
md=$HOME/.claude/CLAUDE.md old_path='~/.config/kokoro-voice/config' new_path='~/.config/si2c/config'
if [[ -f $md ]] && grep -qF -- $old_path $md; then
  content=$(<$md)
  print -r -- "${content//$old_path/$new_path}" > $md
  info "Updated the settings path in $md"
fi

# --- 2. Homebrew packages --------------------------------------------------------
step "Installing Homebrew packages (ffmpeg, espeak-ng, uv)"
for pkg in ffmpeg espeak-ng uv; do
  if brew list --versions $pkg >/dev/null 2>&1; then
    info "$pkg: already installed"
  else
    record "brew $pkg"
    HOMEBREW_NO_AUTO_UPDATE=1 brew install $pkg
  fi
done

# --- 3. English voice and transcription (mlx-audio) ------------------------------
step "Installing the English voice and transcription engine (mlx-audio $MLX_AUDIO_VERSION)"
mkdir -p $BIN
if [[ -x $BIN/mlx_audio.tts.generate && -x $BIN/mlx_audio.stt.generate ]]; then
  info "mlx-audio: already installed"
else
  record "tool mlx-audio"
  UV_TOOL_BIN_DIR=$BIN uv tool install --python 3.12 "mlx-audio==$MLX_AUDIO_VERSION" \
    --with "misaki[en]" --with "en-core-web-sm @ $SPACY_EN"
fi

# --- 4. German voice (separate environment) --------------------------------------
step "Installing the German voice environment ($DE_ENV)"
[[ -e $DE_ENV ]] || record "path $DE_ENV"
[[ -x $DE_ENV/bin/python ]] || uv venv --python 3.12 $DE_ENV
uv pip install --quiet --python $DE_ENV/bin/python -r $REPO/requirements-de.txt
info "German environment: ok"

# --- 5. Scripts ------------------------------------------------------------------
step "Linking the scripts into $BIN"
for script in $REPO/bin/*; do
  target=$BIN/${script:t}
  if [[ -e $target || -L $target ]] && [[ ${target:A} != ${script:A} ]]; then
    mkdir -p $BACKUP
    mv $target $BACKUP/
    info "${script:t}: existing file moved to $BACKUP"
  fi
  [[ ${target:A} == ${script:A} ]] || record "path $target"
  ln -sfn $script $target
  info "${script:t}"
done
case ":$PATH:" in
  *":$BIN:"*) ;;
  *) info "Note: $BIN is not on your PATH. The shortcuts and Claude use full paths, so this is optional." ;;
esac

# --- 6. Models -------------------------------------------------------------------
# Models, settings and queues that are not on this Mac yet will be created by this setup,
# now or on first use, so they are noted as added by it.
for model in $EN_MODEL $STT_MODEL $DE_MODEL; do
  [[ -e $HF_CACHE/models--${model//\//--} ]] || record "path $HF_CACHE/models--${model//\//--}"
done
for dir in $HOME/.config/si2c $HOME/.cache/kokoro-say $HOME/.cache/voice-ask; do
  [[ -e $dir ]] || record "path $dir"
done
if (( models )); then
  step "Downloading the models and testing them (about 2.3 GB on first run)"
  tmp=$(mktemp -d)
  trap 'rm -rf $tmp' EXIT

  info "English voice ..."
  (cd $tmp && PYTHONWARNINGS=ignore $BIN/mlx_audio.tts.generate --model $EN_MODEL --voice af_heart \
    --lang_code a --text "The English voice is installed and working." --file_prefix en >$tmp/en.log 2>&1) ||
    { tail -5 $tmp/en.log; fail "The English voice could not be generated." }
  [[ -s $tmp/en_000.wav ]] || { tail -5 $tmp/en.log; fail "The English voice produced no audio." }

  info "Transcription (Whisper) ..."
  PYTHONWARNINGS=ignore $BIN/mlx_audio.stt.generate --model $STT_MODEL --audio $tmp/en_000.wav \
    --output-path $tmp/heard --format txt >$tmp/stt.log 2>&1 ||
    { tail -5 $tmp/stt.log; fail "Transcription failed." }
  heard=$(<$tmp/heard.txt)
  [[ ${(L)heard} == *english*voice* ]] || fail "Transcription test heard something unexpected: $heard"
  info "  heard: ${heard## }"

  info "German voice ..."
  print "Die deutsche Stimme ist installiert und funktioniert." > $tmp/de.txt
  $BIN/kokoro-de-gen $tmp/de.txt 1.0 >$tmp/de.pcm 2>$tmp/de.log ||
    { tail -5 $tmp/de.log; fail "The German voice could not be generated." }
  [[ $(stat -f %z $tmp/de.pcm) -gt 50000 ]] || { tail -5 $tmp/de.log; fail "The German voice produced no audio." }

  info "Offline check ..."
  HF_HUB_OFFLINE=1 $BIN/kokoro-de-gen $tmp/de.txt 1.0 >$tmp/de2.pcm 2>$tmp/de2.log ||
    { tail -5 $tmp/de2.log; fail "The German voice does not work offline." }
  (cd $tmp && HF_HUB_OFFLINE=1 PYTHONWARNINGS=ignore $BIN/mlx_audio.tts.generate --model $EN_MODEL \
    --voice af_heart --lang_code a --text "Offline." --file_prefix off >$tmp/off.log 2>&1) ||
    { tail -5 $tmp/off.log; fail "The English voice does not work offline." }
  info "All three models work, also without network access."
else
  step "Skipping the model download (--skip-models); they download on first use"
fi

# --- 7. Keyboard shortcuts -------------------------------------------------------
if (( shortcuts )); then
  step "Installing the keyboard-shortcut services"
  mkdir -p $HOME/Library/Services
  for workflow in $REPO/services/*.workflow; do
    [[ -e "$HOME/Library/Services/${workflow:t}" ]] || record "path $HOME/Library/Services/${workflow:t}"
    rm -rf "$HOME/Library/Services/${workflow:t}"
    cp -R "$workflow" "$HOME/Library/Services/"
  done
  bind() {  # menu title, key ("@^s" = Command+Control+S)
    defaults read pbs NSServicesStatus 2>/dev/null | grep -qF "(null) - $1 - runWorkflowAsService" ||
      record "key $1"
    defaults write pbs NSServicesStatus -dict-add "\"(null) - $1 - runWorkflowAsService\"" \
      "{ \"enabled_context_menu\" = 1; \"enabled_services_menu\" = 1; \"key_equivalent\" = \"$2\"; \"presentation_modes\" = { ContextMenu = 1; ServicesMenu = 1; }; }"
  }
  bind "Speak with Kokoro" "@^s"
  bind "Explain with Kokoro" "@^e"
  bind "Stop Kokoro" "@^x"
  /System/Library/CoreServices/pbs -update
  info "Command+Control+S  speak the selected text"
  info "Command+Control+E  explain the selected text"
  info "Command+Control+X  stop speaking and clear the queue"
else
  step "Skipping the keyboard shortcuts (--skip-shortcuts)"
fi

# --- 8. Claude Code instructions -------------------------------------------------
if (( claude_md )); then
  step "Adding the voice sections to ~/.claude/CLAUDE.md"
  mkdir -p $HOME/.claude
  md=$HOME/.claude/CLAUDE.md
  [[ -e $md ]] || record "claude-md file"
  touch $md
  if grep -q "^## Spoken output (Kokoro)" $md; then
    info "Already present: left unchanged"
  else
    record "claude-md sections"
    [[ -s $md ]] && print >> $md
    cat $REPO/claude/CLAUDE-voice.md >> $md
    info "Added 'Spoken output (Kokoro)' and 'Spoken questions (voice-ask)'. Speech starts OFF; say \"speak to me\" to Claude to turn it on."
  fi
else
  step "Skipping ~/.claude/CLAUDE.md (--skip-claude-md)"
fi

# --- Done ------------------------------------------------------------------------
step "Done"
if claude_path=$($BIN/kokoro-explain --which-claude); then
  info "Claude Code found: $claude_path"
else
  info "Note: Claude Code was not found. The Explain shortcut needs it; Speak and Stop work without."
  info "If it is installed somewhere unusual, set KOKORO_CLAUDE in ~/.config/si2c/config."
fi
info "Try it:  $BIN/kokoro-say \"Hello from Kokoro.\""
info "The first spoken question (voice-ask) makes macOS ask for microphone access for your terminal."
info "If a shortcut does not react in an app that was already open, quit and reopen that app once."
