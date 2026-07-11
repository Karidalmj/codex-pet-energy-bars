#!/bin/zsh
set -euo pipefail

CONFIG_FILE="${CODEX_PET_COLOR_CONFIG:-$HOME/.local/share/codex-pet-energy-bars/config/colors.json}"
LABEL="com.codex.pet-energy-bars"
DOMAIN="gui/$(id -u)"
DEFAULT_WEEK="#8C5CF5"
DEFAULT_FIVE_HOUR="#F57D14"

normalize_hex() {
  local raw="${1#\#}"
  if [[ "$raw" =~ ^[0-9A-Fa-f]{6}$ ]]; then
    printf '#%s' "${(U)raw}"
  else
    return 1
  fi
}

preset_hex() {
  case "$1" in
    Purple) printf '#8C5CF5' ;;
    Orange) printf '#F57D14' ;;
    Blue) printf '#4C9AFF' ;;
    Teal) printf '#21B8A6' ;;
    Green) printf '#35C759' ;;
    Pink) printf '#FF5FA2' ;;
    Red) printf '#FF453A' ;;
    Gold) printf '#F7C948' ;;
    *) return 1 ;;
  esac
}

save_colors() {
  local week five_hour config_dir temp_file
  week="$(normalize_hex "$1")" || {
    print -u2 -- "Invalid W color: $1 (use six-digit hex, for example #8C5CF5)."
    return 1
  }
  five_hour="$(normalize_hex "$2")" || {
    print -u2 -- "Invalid 5H color: $2 (use six-digit hex, for example #F57D14)."
    return 1
  }
  config_dir="${CONFIG_FILE:h}"
  mkdir -p "$config_dir"
  temp_file="$(mktemp "$config_dir/colors.XXXXXX")"
  printf '{\n  "schemaVersion": 1,\n  "weeklyColor": "%s",\n  "fiveHourColor": "%s"\n}\n' \
    "$week" "$five_hour" > "$temp_file"
  chmod 600 "$temp_file"
  mv "$temp_file" "$CONFIG_FILE"
  printf 'W=%s  5H=%s\n' "$week" "$five_hour"
}

restart_if_running() {
  [[ "${CODEX_PET_SKIP_RESTART:-0}" == "1" ]] && return
  if launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; then
    launchctl kickstart -k "$DOMAIN/$LABEL" >/dev/null 2>&1 || true
  fi
}

prompt_color() {
  local label="$1" default_index="$2" choice custom
  while true; do
    print -u2 -- ""
    print -u2 -- "$label"
    print -u2 -- "  1) Purple   2) Orange   3) Blue   4) Teal"
    print -u2 -- "  5) Green    6) Pink     7) Red    8) Gold"
    print -u2 -- "  9) Custom hex"
    read "choice?Choose [${default_index}]: "
    choice="${choice:-$default_index}"
    case "$choice" in
      1) preset_hex Purple; return ;;
      2) preset_hex Orange; return ;;
      3) preset_hex Blue; return ;;
      4) preset_hex Teal; return ;;
      5) preset_hex Green; return ;;
      6) preset_hex Pink; return ;;
      7) preset_hex Red; return ;;
      8) preset_hex Gold; return ;;
      9)
        read "custom?Enter six-digit hex (for example #6C5CE7): "
        if normalize_hex "$custom"; then return; fi
        print -u2 -- "That is not a valid six-digit hex color."
        ;;
      *) print -u2 -- "Choose 1–9." ;;
    esac
  done
}

gui_choice() {
  local prompt_text="$1" default_name="$2" picked
  picked="$(/usr/bin/osascript - "$prompt_text" "$default_name" <<'APPLESCRIPT' 2>/dev/null
on run argv
  set promptText to item 1 of argv
  set defaultName to item 2 of argv
  set colorNames to {"Purple", "Orange", "Blue", "Teal", "Green", "Pink", "Red", "Gold"}
  if (system attribute "CODEX_PET_DIALOG_TEST") is "1" then return defaultName
  set picked to choose from list colorNames with title "Codex Pet Energy Bars" with prompt promptText default items {defaultName} OK button name "Choose" cancel button name "Use default"
  if picked is false then return defaultName
  return item 1 of picked
end run
APPLESCRIPT
)" || picked="$default_name"
  [[ -n "$picked" ]] || picked="$default_name"
  printf '%s' "$picked"
}

mode="auto"
week_arg=""
five_hour_arg=""
while (( $# > 0 )); do
  case "$1" in
    --prompt|--gui|--defaults|--show)
      mode="${1#--}"
      shift
      ;;
    --week)
      week_arg="${2:-}"
      shift 2
      ;;
    --five-hour)
      five_hour_arg="${2:-}"
      shift 2
      ;;
    *)
      print -u2 -- "Unknown option: $1"
      exit 2
      ;;
  esac
done

if [[ -n "$week_arg" || -n "$five_hour_arg" ]]; then
  [[ -n "$week_arg" && -n "$five_hour_arg" ]] || {
    print -u2 -- "Use --week and --five-hour together."
    exit 2
  }
  save_colors "$week_arg" "$five_hour_arg"
  restart_if_running
  exit 0
fi

case "$mode" in
  show)
    if [[ -f "$CONFIG_FILE" ]]; then
      sed -n '1,20p' "$CONFIG_FILE"
    else
      save_colors "$DEFAULT_WEEK" "$DEFAULT_FIVE_HOUR"
    fi
    ;;
  defaults)
    save_colors "$DEFAULT_WEEK" "$DEFAULT_FIVE_HOUR"
    restart_if_running
    ;;
  prompt)
    print -u2 -- "Choose colors for the two quota bars / 请选择两个额度血条的颜色"
    week_arg="$(prompt_color "W — weekly quota / 周额度" 1)"
    five_hour_arg="$(prompt_color "5H — five-hour quota / 5 小时额度" 2)"
    save_colors "$week_arg" "$five_hour_arg"
    restart_if_running
    ;;
  gui)
    if [[ -n "${CODEX_PET_GUI_SELECTIONS:-}" ]]; then
      typeset -a selections
      selections=("${(@s:,:)CODEX_PET_GUI_SELECTIONS}")
      week_arg="$(preset_hex "${selections[1]:-Purple}")"
      five_hour_arg="$(preset_hex "${selections[2]:-Orange}")"
    else
      week_arg="$(preset_hex "$(gui_choice "Choose the W weekly quota color / 选择 W 周额度颜色" Purple)")"
      five_hour_arg="$(preset_hex "$(gui_choice "Choose the 5H quota color / 选择 5H 额度颜色" Orange)")"
    fi
    save_colors "$week_arg" "$five_hour_arg"
    restart_if_running
    ;;
  auto)
    if [[ -f "$CONFIG_FILE" ]]; then
      sed -n '1,20p' "$CONFIG_FILE"
    elif [[ -t 0 && -t 1 ]]; then
      "$0" --prompt
    else
      save_colors "$DEFAULT_WEEK" "$DEFAULT_FIVE_HOUR"
    fi
    ;;
esac
