########################################
# ~/.zshrc — Termux
########################################

# ---------- Basics ----------
export EDITOR=nvim
export VISUAL=nvim
alias n='nvim'

# Load custom prompt
[[ -f ~/.dotfiles/prompt.zsh ]] && source ~/.dotfiles/prompt.zsh



# ---------- C-e -> edit current line in nvim (no modal editing) ----------
# zsh auto-picks vi vs emacs keymap by pattern-matching $EDITOR/$VISUAL,
# and "nvim" matches that pattern (it contains "vi"). Without an explicit
# override, that means Esc silently drops into vi command-mode — which is
# exactly the "nothing types until I press i" symptom. Force emacs mode so
# our EDITOR=nvim setting above doesn't change zle's keybinding behavior.
bindkey -e
#
# Standard emacs-style zle keymap stays active, so all normal C-a/C-w/
# arrows/backspace behavior "just works" with zsh's built-in defaults.
#
# KEYTIMEOUT (hundredths of a second) still matters here even though it's
# no longer driving a custom Esc widget: arrow keys, Home/End, etc. all
# arrive as multi-byte ESC-prefixed sequences (ESC [ A, ESC O F, ...), and
# this is how long zle waits to see if more bytes are coming before
# treating a lone ESC as just ESC. 20 (200ms) is enough headroom for
# Termux (soft keyboard / bluetooth / any ssh hop) to deliver the rest of
# a sequence.
export KEYTIMEOUT=20

autoload -Uz edit-command-line
zle -N edit-command-line
bindkey '^X^E' edit-command-line   # readline-standard alternate binding

# C-e is unambiguous (it's a single control byte, not a shared ESC
# prefix), so no disambiguation logic is needed at all — this replaces
# the old Esc-based widget outright.
#
# C-e normally means "end of line" in emacs-style keymaps, so this stays
# context-aware to avoid losing that: first press moves to end of line as
# usual; pressing it again once you're already there opens nvim.
_eol_or_edit_command_line() {
  if [[ $CURSOR -eq $#BUFFER ]]; then
    zle edit-command-line
  else
    zle end-of-line
  fi
}
zle -N _eol_or_edit_command_line
bindkey '^E' _eol_or_edit_command_line

# ---------- Cargo ----------
# Deliberately literal dir names per your setup, not the tool defaults.
export CARGO_HOME="$HOME/.CARGO_HOME"
export CARGO_TARGET_DIR="$HOME/.CARGO_TARGET_DIR"   # single shared target dir, no per-project bloat
mkdir -p "$CARGO_TARGET_DIR"
export PATH="$CARGO_HOME/bin:$PATH"

# sccache, if installed, wraps rustc to reuse compilation cache across projects
if command -v sccache >/dev/null 2>&1; then
  export RUSTC_WRAPPER=sccache
fi

# ---------- eza (aliased to ls) ----------
if command -v eza >/dev/null 2>&1; then
  # ls: hidden files + dirs + files, tabular/grid layout (eza's default
  # view when not in -l mode), symlinks excluded entirely via --no-symlinks.
  alias ls='eza -a --icons=always --group-directories-first --no-symlinks'
  # ll: long format, includes symlinks (shown as-is, with -> target, not
  # dereferenced).
  alias ll='eza -la --icons=always --group-directories-first'
  # lz: long format, symlinks included AND dereferenced (-X/--dereference)
  # so you see the real target's type/size/perms instead of the link itself.
  alias lz='eza -la --icons=always --group-directories-first -X'
  alias lt='eza -a --tree --level=2 --icons=always'
else
  echo "eza not found — install with: pkg install eza"
fi

# ---------- Termux theme switcher ----------
# Usage:
#   sw <name>            -> looks in ~/.termux/themes/<name> or <name>.properties
#   sw /path/to/file      -> uses that file directly
#   sw                    -> lists available themes
sw() {
  local theme_dir="$HOME/.termux/themes"
  local target="$HOME/.termux/colors.properties"
  local theme="$1"

  if [[ -z "$theme" ]]; then
    echo "Usage: sw <theme-name|path>"
    echo "Available themes in $theme_dir:"
    ls "$theme_dir" 2>/dev/null
    return 1
  fi

  local src=""
  if [[ -f "$theme" ]]; then
    src="$theme"
  elif [[ -f "$theme_dir/$theme" ]]; then
    src="$theme_dir/$theme"
  elif [[ -f "$theme_dir/$theme.properties" ]]; then
    src="$theme_dir/$theme.properties"
  fi

  if [[ -z "$src" ]]; then
    echo "Theme not found: $theme"
    return 1
  fi

  cp "$src" "$target" && termux-reload-settings \
    && echo "Switched theme -> $(basename "$src")"
}

# ---------- Plugin bootstrap (no plugin manager, plain git clone) ----------
ZSH_PLUGIN_DIR="$HOME/.zsh/plugins"
mkdir -p "$ZSH_PLUGIN_DIR"

# Returns 0 and sources the plugin if it's present (cloning it first if
# needed); returns 1 if it's still missing after that (e.g. offline on
# first run). Callers MUST check the return value instead of assuming
# success, otherwise a failed clone fails silently.
_zsh_plugin_load() {
  local repo="$1" name="$2" entry="$3"
  local dir="$ZSH_PLUGIN_DIR/$name"
  if [[ ! -d "$dir" ]]; then
    echo "Cloning $name..."
    git clone --depth=1 "$repo" "$dir" 2>/dev/null
  fi
  if [[ -f "$dir/$entry" ]]; then
    source "$dir/$entry"
    return 0
  fi
  return 1
}

# 1. Auto-closing/pairing brackets & quotes
_zsh_plugin_load "https://github.com/hlissner/zsh-autopair" \
  "zsh-autopair" "autopair.zsh"

# 2. Prefix-filtered history (type e.g. `cargo`, press UP to cycle matches)
_zsh_plugin_load "https://github.com/zsh-users/zsh-history-substring-search" \
  "zsh-history-substring-search" "zsh-history-substring-search.zsh"

# Empty string = no highlight at all (no bg, no fg change) on match/no-match
HISTORY_SUBSTRING_SEARCH_HIGHLIGHT_FOUND=''
HISTORY_SUBSTRING_SEARCH_HIGHLIGHT_NOT_FOUND=''

# Bind both CSI (^[[A) and SS3/application-mode (^[OA) sequences —
# Termux emits either depending on session state, so bind both to be safe.
bindkey '^[[A' history-substring-search-up
bindkey '^[[B' history-substring-search-down
bindkey '^[OA' history-substring-search-up
bindkey '^[OB' history-substring-search-down

# 3. Completion engine
mkdir -p "$HOME/.zsh/cache"
autoload -Uz compinit

# compinit's full mode re-stats every function file under $fpath and does
# a security check on each — this is the single biggest startup-latency
# offender on Termux's slower filesystem, and it was previously happening
# on EVERY shell start regardless of whether anything had changed. Only
# do the full rebuild once a day; otherwise trust the existing dump.
if [[ -n "$HOME/.zcompdump"(#qN.mh+24) ]]; then
  compinit -C -d "$HOME/.zcompdump"   # dump is fresh (<24h old): skip checks
else
  compinit -u -d "$HOME/.zcompdump"   # stale or missing: rebuild
fi

# Byte-compile the dump so zsh loads it as bytecode instead of re-parsing
# the text file on every start. Runs in the background so it never adds
# to prompt latency.
if [[ -s "$HOME/.zcompdump" && ( ! -s "$HOME/.zcompdump.zwc" || "$HOME/.zcompdump" -nt "$HOME/.zcompdump.zwc" ) ]]; then
  { zcompile "$HOME/.zcompdump" } &!
fi

# ---------- Completion behavior ----------
# compinit alone only gives bare completion (list or beep-on-ambiguous).
# These styles feed candidates/colors into fzf-tab below, which is what
# actually renders the TAB dropdown.
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'  # case-insensitive matching
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"     # fzf-tab colorizes candidates from this
zstyle ':completion:*' use-cache on             # cache completion results across invocations...
zstyle ':completion:*' cache-path "$HOME/.zsh/cache"   # ...doesn't help git's file-status list (that
                                                        # has to be live) but speeds up things like
                                                        # branch/tag/ref completion that git supports caching for
zstyle ':completion:*:descriptions' format '[%d]'
zstyle ':completion:*:git-checkout:*' sort false
setopt ALWAYS_TO_END    # move cursor to end of word after an accepted completion
setopt COMPLETE_IN_WORD # allow completing from the middle of a word

# Without this, zsh's filename generation (which completion is built on)
# skips dotfiles/dot-dirs unless you've already typed a leading '.' — so
# hidden entries never showed up in the tab popup even though `ls`/eza
# were configured to show them. This makes hidden files eligible
# candidates the same as everything else, no leading dot required.
setopt GLOB_DOTS

# fzf-tab: replaces zsh's own (synchronous, full-grid) completion menu with
# fzf's lazy fuzzy filtering. Requires the `fzf` binary itself, separately
# from the plugin script. If either is missing, fall back to zsh's own
# selectable menu (`menu select`) instead of silently having no popup at
# all — this is what was actually broken before.
# Must load after compinit but before widget-wrapping plugins
# (autosuggestions, syntax highlighting) below.
if ! command -v fzf >/dev/null 2>&1; then
  echo "fzf not found — install with: pkg install fzf (needed for the fuzzy tab-completion popup)"
fi

if command -v fzf >/dev/null 2>&1 && _zsh_plugin_load "https://github.com/Aloxaf/fzf-tab" "fzf-tab" "fzf-tab.plugin.zsh"; then
  zstyle ':completion:*' menu no
  zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -a --icons=always --color=always $realpath'
  zstyle ':fzf-tab:complete:(git-add|git-diff|git-restore):*' fzf-preview 'git diff --color=always -- $word'
  zstyle ':fzf-tab:*' switch-group '<' '>'
else
  echo "fzf-tab unavailable — using zsh's built-in completion menu instead"
  zstyle ':completion:*' menu select
fi

if _zsh_plugin_load "https://github.com/zsh-users/zsh-autosuggestions" \
  "zsh-autosuggestions" "zsh-autosuggestions.zsh"; then
  # Try history first; if nothing matches, fall back to completion (e.g. paths)
  ZSH_AUTOSUGGEST_STRATEGY=(history completion)
  ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=8'   # dim grey ghost text, no bg
  ZSH_AUTOSUGGEST_USE_ASYNC=1

  # Accept: -> (right arrow) or End accepts the full suggestion if one is
  # showing; otherwise falls back to normal cursor movement.
  _accept_suggestion_or_forward() {
    if [[ -n $POSTDISPLAY ]]; then
      zle autosuggest-accept
    else
      zle forward-char
    fi
  }
  zle -N _accept_suggestion_or_forward
  bindkey '^[[C' _accept_suggestion_or_forward
  bindkey '^[OC' _accept_suggestion_or_forward

  _accept_suggestion_or_eol() {
    if [[ -n $POSTDISPLAY ]]; then
      zle autosuggest-accept
    else
      zle end-of-line
    fi
  }
  zle -N _accept_suggestion_or_eol
  bindkey '^[[F' _accept_suggestion_or_eol
  bindkey '^[OF' _accept_suggestion_or_eol

  # ^F still accepts one word at a time
  bindkey '^F' forward-word
fi

# 4. Command / subcommand syntax highlighting (must load LAST — after
#    autosuggestions, or the ghost text can get miscolored)
_zsh_plugin_load "https://github.com/z-shell/F-Sy-H" \
  "fast-syntax-highlighting" "F-Sy-H.plugin.zsh"

# ---------- History behavior (needed for the substring-search UX) ----------
HISTFILE="$HOME/.zsh_history"
HISTSIZE=50000
SAVEHIST=50000
setopt SHARE_HISTORY
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_SPACE

# ---------- Dot motions (cd shortcuts) ----------
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias .....='cd ../../../..'
alias -- -='cd -'          # jump to previous dir

# ---------- Quick aliases ----------
alias cl='clear'
alias ex='exit'

# ---------- Cached shell-integration eval (zoxide, starship) ----------
# `eval "$(tool init zsh)"` spawns the binary and re-parses its output on
# EVERY shell start. On Termux's slower exec/IO this is real, measurable
# startup lag for something that only changes when the tool itself is
# upgraded. Generate the init script once, cache it to a file, and just
# `source` that file on subsequent starts — only regenerate if the cache
# is missing or older than the binary itself.
_zsh_cache_eval() {
  local cache_name="$1" bin="$2"
  shift 2
  local cache_file="$HOME/.zsh/cache/${cache_name}.zsh"
  local bin_path
  bin_path="$(command -v "$bin")"
  if [[ ! -s "$cache_file" || "$bin_path" -nt "$cache_file" ]]; then
    "$@" > "$cache_file" 2>/dev/null
  fi
  source "$cache_file"
}

# ---------- zoxide (smarter cd, aliased to z; also replaces cd) ----------
if command -v zoxide >/dev/null 2>&1; then
  _zsh_cache_eval zoxide-z  zoxide zoxide init zsh --cmd z
  _zsh_cache_eval zoxide-cd zoxide zoxide init zsh --cmd cd
else
  echo "zoxide not found — install with: pkg install zoxide"
fi

# ---------- Starship prompt ----------
if command -v starship >/dev/null 2>&1; then
  _zsh_cache_eval starship starship starship init zsh
else
  echo "starship not found — install with: pkg install starship"
fi

# ---------- Quick local file server ----------
# Usage:
#   server         -> serve $PWD on port 8000
#   server 3000    -> serve $PWD on port 3000
# Tries python3 -> python -> php -> busybox, in that order, since Termux
# setups vary in what's installed. Also prints your LAN IP (if findable)
# so you can hit it from another device (e.g. your phone's browser) on
# the same network, not just localhost.
server() {
  local port="${1:-8000}"
  local lan_ip
  lan_ip="$(ip -4 addr show 2>/dev/null | awk '/inet /{print $2}' | cut -d/ -f1 | grep -v '^127\.' | head -n1)"

  echo "Serving $(pwd)"
  echo "  http://localhost:$port"
  [[ -n "$lan_ip" ]] && echo "  http://$lan_ip:$port  (LAN)"

  if command -v python3 >/dev/null 2>&1; then
    python3 -m http.server "$port"
  elif command -v python >/dev/null 2>&1; then
    python -m http.server "$port" 2>/dev/null || python -m SimpleHTTPServer "$port"
  elif command -v php >/dev/null 2>&1; then
    php -S "0.0.0.0:$port"
  elif command -v busybox >/dev/null 2>&1; then
    busybox httpd -f -p "$port" -h "$(pwd)"
  else
    echo "No suitable server found — install one with: pkg install python"
    return 1
  fi
}


bindkey "^[[1;5C" forward-word   # Ctrl + Right
bindkey "^[[1;5D" backward-word  # Ctrl + Left
