# Enable prompt substitution and colors
setopt PROMPT_SUBST
autoload -U colors && colors

# 1. Custom Termux Path Formatter
_termux_prompt_path() {
  local p="$PWD"
  if [[ "$p" == "/data/data/com.termux/files/home"* ]]; then
    echo "~${p#/data/data/com.termux/files/home}"
  elif [[ "$p" == "/data/data/com.termux/files/usr"* ]]; then
    echo "\$PREFIX${p#/data/data/com.termux/files/usr}"
  elif [[ "$p" == "/data/data/com.termux"* ]]; then
    local sub="${p#/data/data/com.termux}"
    echo "\$${sub:-/}"
  else
    echo "%~"
  fi
}

# 2. Smart Branch & Bold Git Status Labels
_git_prompt_info() {
  git rev-parse --is-inside-work-tree &>/dev/null || return

  # Handle normal branch, detached HEAD, or fresh git init
  local branch
  branch=$(git symbolic-ref --short HEAD 2>/dev/null)
  if [[ -z "$branch" ]]; then
    branch=$(git rev-parse --short HEAD 2>/dev/null)
    if [[ -n "$branch" ]]; then
      branch="detached:$branch"
    else
      branch="no-commits"
    fi
  fi

  local git_status
  git_status=$(git status --porcelain 2>/dev/null)

  local -a tags=()

  # 1. Merge conflicts (Highest priority)
  if echo "$git_status" | grep -qE '^(UU|AA|DD|AU|UA|DU|UD)'; then
    tags+=("%B%F{red}conflict%f%b")
  fi

  # 2. Staged changes ready to commit
  if echo "$git_status" | grep -qE '^[MADRC]'; then
    tags+=("%B%F{green}staged%f%b")
  fi

  # 3. Unstaged edits/deletions in tracked files
  if echo "$git_status" | grep -qE '^.[MD]'; then
    tags+=("%B%F{yellow}unstaged%f%b")
  fi

  # 4. Untracked new files
  if echo "$git_status" | grep -qE '^\?\?'; then
    tags+=("%B%F{cyan}untracked%f%b")
  fi

  # 5. Unpushed / Unpulled commits
  local counts
  counts=$(git rev-list --left-right --count HEAD...@{upstream} 2>/dev/null)
  if [[ -n "$counts" ]]; then
    local ahead=${counts%%$'\t'*}
    local behind=${counts##*$'\t'}
    (( ahead > 0 )) && tags+=("%B%F{magenta}push:${ahead}%f%b")
    (( behind > 0 )) && tags+=("%B%F{blue}pull:${behind}%f%b")
  fi

  # Assemble bold branch and bracketed status list
  local out=" %B%F{magenta}($branch)%f%b"
  if (( ${#tags[@]} > 0 )); then
    out+=" %B[%b${(j: | :)tags}%B]%b"
  fi
  echo "$out"
}

# 3. Assemble Two-Line Bold Prompt
PROMPT='%B%F{cyan}$(_termux_prompt_path)%f%b$(_git_prompt_info)
%(?.%B%F{green}.%B%F{red})%%%f%b '

