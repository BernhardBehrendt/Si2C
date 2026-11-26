#!/bin/zsh
# Si2C uninstaller: removes what install.sh added to this Mac.
#
#   ./uninstall.sh                    remove what the installer added (asks once first)
#   ./uninstall.sh --dry-run          only show what would be removed and what is kept
#   ./uninstall.sh --yes              do not ask
#   ./uninstall.sh --keep-models      keep the downloaded models (about 2.3 GB)
#   ./uninstall.sh --keep-claude-md   do not touch ~/.claude/CLAUDE.md
#   ./uninstall.sh --all              remove everything Si2C uses, also what was
#                                     on the Mac before the installer ran
#
# The installer notes everything it adds in the file .installed in this folder. Only
# those things are removed; what was on the Mac before stays. Without that file (an
# installation made by an older installer, or by hand) use --all.
# --all never removes the Homebrew packages ffmpeg, espeak-ng and uv.
# Safe to run again: whatever is already gone is skipped.

set -e
setopt null_glob

REPO=${0:A:h}
RECORD=$REPO/.installed
BIN=$HOME/.local/bin
DE_ENV=$HOME/.local/share/kokoro-de
SHARE=$HOME/.local/share/si2c
SERVICES=$HOME/Library/Services
MD=$HOME/.claude/CLAUDE.md
MD_BACKUP=$MD.before-kokoro-uninstall
HF_CACHE=${HF_HUB_CACHE:-${HF_HOME:-$HOME/.cache/huggingface}/hub}
MODELS=(mlx-community/Kokoro-82M-bf16 mlx-community/whisper-large-v3-turbo-asr-fp16 Thorsten-Voice/Kokoro)
MENU_TITLES=("Speak with Kokoro" "Explain with Kokoro" "Stop Kokoro")
MD_SECTIONS=("## Spoken output (Kokoro)" "## Spoken questions (voice-ask)")
BREW_PACKAGES=(ffmpeg espeak-ng uv)

dry=0 yes=0 models=1 claude_md=1 all=0
for arg in "$@"; do
  case $arg in
    -n|--dry-run) dry=1 ;;
    -y|--yes) yes=1 ;;
    --keep-models) models=0 ;;
    --keep-claude-md) claude_md=0 ;;
    --all) all=1 ;;
    -h|--help) sed -n '2,16p' $0 | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) print -u2 "Unknown option: $arg (try --help)"; exit 1 ;;
  esac
done

step() { print -P "\n%B==> $1%b" }
info() { print "    $1" }
fail() { print -u2 "\nERROR: $1"; exit 1 }

# recorded ENTRY: the installer added this.   mine ENTRY: this run may remove it.
recorded() { grep -qFx -- "$1" $RECORD 2>/dev/null }
mine() { (( all )) || recorded "$1" }
# forget ENTRY: take it out of the record once it has been removed
forget() {
  [[ -f $RECORD ]] || return 0
  grep -vFx -- "$1" $RECORD > $tmp/record || true
  cat $tmp/record > $RECORD
}
kept() { info "kept $1 (not added by the installer)"; found=1 }

# remove PATH [LABEL]: delete a file or folder that the installer added
remove() {
  local label=${2:-$1}
  if [[ ! -e $1 && ! -L $1 ]]; then
    (( dry )) || forget "path $1"
    return 0
  elif ! mine "path $1"; then
    kept $label
  elif (( dry )); then
    info "would remove $label"
  else
    rm -rf -- $1
    forget "path $1"
    info "removed $label"
  fi
  found=1
}
nothing() { (( found )) || info "Nothing to remove."; found=0 }
found=0

if (( ! all )) && [[ ! -s $RECORD ]]; then
  print -u2 "There is no record of what the installer added ($RECORD)."
  print -u2 "Either nothing is installed from this folder, or it was installed before the"
  print -u2 "installer kept that record. To remove everything Si2C uses anyway:"
  print -u2 "  ./uninstall.sh --all --dry-run   (shows it first)"
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf $tmp' EXIT

# --- Confirmation ----------------------------------------------------------------
if (( dry )); then
  print "Dry run: nothing is changed."
elif (( ! yes )); then
  if (( all )); then
    print "This removes everything Si2C uses on this Mac, also what was there before"
    print "the installer ran: the scripts in $BIN, the shortcut services and their keys,"
    print "mlx-audio, the German voice environment, the settings and the speech queues."
  else
    print "This removes what the Si2C installer added to this Mac: scripts in $BIN,"
    print "shortcut services and their keys, mlx-audio, the German voice environment, settings,"
    print "speech queues and Homebrew packages. What was there before the installer ran stays."
  fi
  (( models )) && print "Downloaded models are deleted too (--keep-models keeps them)."
  (( claude_md )) && print "The two voice sections are taken out of $MD."
  print "Run with --dry-run first to see every item."
  [[ -t 0 ]] || fail "Not running in a terminal; pass --yes to confirm."
  read -q "?Continue? [y/N] " || { print "\nNothing was changed."; exit 0 }
  print
fi

# --- 1. Stop running speech --------------------------------------------------------
step "Stopping speech that is still running"
if (( dry )); then
  info "would stop the speech queue and waiting spoken questions"
else
  [[ -x $BIN/kokoro-say ]] && $BIN/kokoro-say --stop >/dev/null 2>&1 || true
  for lock in $HOME/.cache/kokoro-say/lock $HOME/.cache/voice-ask/lock; do
    if [[ -f $lock/pid ]]; then
      pid=$(<$lock/pid)
      pkill -P $pid 2>/dev/null || true
      kill $pid 2>/dev/null || true
    fi
  done
  info "done"
fi

# --- 2. Keyboard shortcuts -------------------------------------------------------
step "Removing the keyboard-shortcut services"
for workflow in $REPO/services/*.workflow; do
  remove "$SERVICES/${workflow:t}"
done
# The key bindings are entries in the "pbs" preferences; take out only ours.
changed=0
defaults export pbs $tmp/pbs.plist 2>/dev/null || true
for title in $MENU_TITLES; do
  key="NSServicesStatus.(null) - $title - runWorkflowAsService"
  if ! plutil -extract $key xml1 -o /dev/null $tmp/pbs.plist 2>/dev/null; then
    (( dry )) || forget "key $title"
  elif ! mine "key $title"; then
    kept "the key binding of \"$title\""
  elif (( dry )); then
    info "would remove the key binding of \"$title\""
    found=1
  else
    plutil -remove $key $tmp/pbs.plist
    changed=1 found=1
    forget "key $title"
    info "removed the key binding of \"$title\""
  fi
done
if (( changed )); then
  defaults import pbs $tmp/pbs.plist
fi
if (( ! dry )); then
  /System/Library/CoreServices/pbs -update
fi
nothing

# --- 3. Claude Code instructions -------------------------------------------------
if (( claude_md )); then
  step "Removing the voice sections from ~/.claude/CLAUDE.md"
  if [[ ! -f $MD ]] || ! grep -qFx -e $MD_SECTIONS[1] -e $MD_SECTIONS[2] $MD; then
    info "Nothing to remove."
    (( dry )) || { forget "claude-md sections"; forget "claude-md file" }
  elif ! mine "claude-md sections"; then
    kept "the voice sections"
    found=0
  else
    # Drop each of the two sections up to the next heading of the same or a higher
    # level, and the blank lines that would be left at the end of the file.
    awk -v a=$MD_SECTIONS[1] -v b=$MD_SECTIONS[2] '
      /^```/ { fence = !fence }
      !fence && ($0 == a || $0 == b) { skip = 1; next }
      !fence && skip && /^##? / { skip = 0 }
      skip { next }
      /^[ \t]*$/ { blank++; next }
      { while (blank > 0) { print ""; blank-- } print }
    ' $MD > $tmp/CLAUDE.md
    if [[ ! -s $tmp/CLAUDE.md ]] && recorded "claude-md file"; then
      # the installer created the file and nothing else was ever put into it
      if (( dry )); then
        info "would remove $MD (the installer created it and it holds nothing else)"
      else
        rm -f $MD
        forget "claude-md sections"; forget "claude-md file"
        info "removed $MD (the installer created it and it held nothing else)"
      fi
    elif (( dry )); then
      info "would remove $(( $(wc -l < $MD) - $(wc -l < $tmp/CLAUDE.md) )) lines; the rest of the file stays as it is"
    else
      cp -p $MD $MD_BACKUP
      cat $tmp/CLAUDE.md > $MD
      forget "claude-md sections"; forget "claude-md file"
      info "Removed. The previous file is kept as $MD_BACKUP"
    fi
  fi
else
  step "Leaving ~/.claude/CLAUDE.md as it is (--keep-claude-md)"
fi

# --- 4. Scripts ------------------------------------------------------------------
step "Removing the script links from $BIN"
for script in $REPO/bin/*; do
  target=$BIN/${script:t}
  if [[ -e $target && ! -L $target ]] || [[ -e $target && ${target:A} != ${script:A} ]]; then
    info "kept $target (not a link to this checkout)"
    found=1
  else
    remove $target
  fi
done
nothing

# --- 5. English voice and transcription (mlx-audio) ------------------------------
step "Removing mlx-audio"
command -v uv >/dev/null || { [[ -x /opt/homebrew/bin/uv ]] && path+=(/opt/homebrew/bin) } || true
if ! command -v uv >/dev/null; then
  info "uv was not found, so mlx-audio could not be checked. If it is still there: uv tool uninstall mlx-audio"
elif ! uv tool list 2>/dev/null | grep -q "^mlx-audio "; then
  info "Nothing to remove."
  (( dry )) || forget "tool mlx-audio"
elif ! mine "tool mlx-audio"; then
  kept "mlx-audio"
  found=0
elif (( dry )); then
  info "would run: uv tool uninstall mlx-audio"
else
  UV_TOOL_BIN_DIR=$BIN uv tool uninstall mlx-audio >/dev/null 2>&1 || fail "uv tool uninstall mlx-audio failed."
  forget "tool mlx-audio"
  info "removed mlx-audio"
fi

# --- 6. German voice environment ---------------------------------------------------
step "Removing the German voice environment"
remove $DE_ENV
nothing

# --- 7. Models -------------------------------------------------------------------
if (( models )); then
  step "Removing the downloaded models from $HF_CACHE"
  # Newer huggingface_hub versions keep the large files once, in the shared folder
  # $HF_CACHE/blobs, and the model folders only link to them. Those shared files are
  # removed too, but only the ones no other model, dataset or space links to.
  removing=()
  for model in $MODELS; do
    dir=$HF_CACHE/models--${model//\//--}
    [[ -e $dir ]] && mine "path $dir" && removing+=($dir)
  done
  shared_root=${HF_CACHE:A}/blobs
  typeset -A used_elsewhere
  for link in $HF_CACHE/*--*/blobs/*(N@); do
    (( ${removing[(Ie)${link:h:h}]} )) || used_elsewhere[${link:A}]=1
  done
  orphans=()
  for dir in $removing; do
    for link in $dir/blobs/*(N@); do
      target=${link:A}
      [[ $target == $shared_root/* && -f $target && -z ${used_elsewhere[$target]} ]] && orphans+=($target)
    done
  done
  orphans=(${(u)orphans})
  (( $#orphans )) && shared_size=$(du -sch -- $orphans | tail -1 | cut -f1)

  for model in $MODELS; do
    dir=$HF_CACHE/models--${model//\//--}
    if [[ -e $dir ]] && mine "path $dir" && (( ! dry )); then
      rm -rf -- $HF_CACHE/.locks/${dir:t}
    fi
    remove $dir $model
  done
  if (( $#orphans )); then
    if (( dry )); then
      info "would remove their files in $shared_root ($shared_size)"
    else
      rm -f -- $orphans
      rmdir -- ${(u)orphans:h} 2>/dev/null || true
      info "removed their files in $shared_root ($shared_size)"
    fi
    found=1
  fi
  nothing
else
  step "Keeping the downloaded models (--keep-models)"
fi

# --- 8. Settings and state ---------------------------------------------------------
step "Removing settings and speech queues"
remove $HOME/.config/si2c
remove $HOME/.cache/kokoro-say
remove $HOME/.cache/voice-ask
nothing

# --- 9. Homebrew packages ----------------------------------------------------------
step "Removing the Homebrew packages the installer added"
command -v brew >/dev/null || { [[ -x /opt/homebrew/bin/brew ]] && path+=(/opt/homebrew/bin) } || true
# Libraries that no installed package needs any more. The list is taken before and after
# removing the packages, so only the libraries these packages pulled in are removed.
unneeded() { HOMEBREW_NO_AUTO_UPDATE=1 brew autoremove --dry-run 2>/dev/null | grep -v -e '^==>' -e '^$' }
(( dry )) || unneeded_before=(${(f)"$(unneeded)"})
removing_brew=0
for pkg in $BREW_PACKAGES; do
  if ! recorded "brew $pkg"; then
    brew list --versions $pkg >/dev/null 2>&1 && kept $pkg
    continue
  elif ! brew list --versions $pkg >/dev/null 2>&1; then
    (( dry )) || forget "brew $pkg"
    continue
  fi
  found=1
  # uv's download cache (PyTorch and the other Python packages) goes together with uv
  if [[ $pkg == uv ]] && uv_cache=$(uv cache dir 2>/dev/null) && [[ -d $uv_cache ]]; then
    if (( dry )); then
      info "would empty uv's download cache, $uv_cache ($(du -sh $uv_cache | cut -f1))"
    elif uv cache clean >/dev/null 2>&1; then
      info "emptied uv's download cache, $uv_cache"
    fi
  fi
  if (( dry )); then
    info "would run: brew uninstall $pkg"
    removing_brew=1
  elif HOMEBREW_NO_AUTO_UPDATE=1 brew uninstall $pkg >/dev/null 2>&1; then
    forget "brew $pkg"
    info "removed $pkg"
    removing_brew=1
  else
    info "kept $pkg: Homebrew refused to remove it, usually because another package needs it"
  fi
done
if (( removing_brew && dry )); then
  info "would also remove the libraries that only these packages needed"
elif (( removing_brew )); then
  leftover=(${(f)"$(unneeded)"})
  leftover=(${leftover:|unneeded_before})
  if (( ! $#leftover )); then
    :
  elif HOMEBREW_NO_AUTO_UPDATE=1 brew uninstall $leftover >/dev/null 2>&1; then
    info "removed $#leftover libraries that only these packages needed"
  else
    info "kept these libraries, Homebrew refused to remove them: ${(j:, :)leftover}"
  fi
fi
nothing

# --- Done ------------------------------------------------------------------------
step "Done"
(( dry )) && info "This was a dry run. Run it again without --dry-run to remove the items above."
if (( ! dry )) && [[ -f $RECORD && ! -s $RECORD ]]; then
  rm -f $RECORD
fi
backups=($SHARE/backup/*(N))
if (( $#backups )); then
  info "Kept: files that the installer had moved aside when it linked the scripts, in $SHARE/backup"
elif (( ! dry )) && [[ -d $SHARE ]]; then
  rmdir $SHARE/backup $SHARE 2>/dev/null || true
fi
info "Kept: this checkout ($REPO). Delete the folder to remove it."
info "Microphone access for your terminal can be withdrawn in System Settings → Privacy & Security → Microphone."
