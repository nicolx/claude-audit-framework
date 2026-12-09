# shellcheck shell=bash
# settings.sh — the .claude/settings.json the framework writes, from its parts.
#
# Sourced by init-project.sh, which writes it, and uninstall.sh, which removes it.
# Both touch an existing settings.json only when it is byte-identical to one of
# these compositions: then it holds nothing the project added.
#
# Each part is templates/settings.<part>.json. A part whose top-level key is
# "hooks" contributes its events to a single "hooks" object; any other part is
# copied as its own top-level key. Templates are the framework's own, so their
# layout — the key on line 2, two closing lines — is relied on.

SETTINGS_PART_ORDER="permissions hooks reminders"

# compose_settings <framework-dir> "<part> <part>…" — print the JSON for these
# parts, in SETTINGS_PART_ORDER whatever order they are given in.
compose_settings() {
    local dir="$1" wanted="$2" part body="" events="" template
    for part in $SETTINGS_PART_ORDER; do
        case " $wanted " in *" $part "*) ;; *) continue ;; esac
        template="$dir/templates/settings.$part.json"
        if sed -n '2p' "$template" | grep -q '^  "hooks":'; then
            events="$events${events:+,
}$(sed '1,2d' "$template" | sed '$d' | sed '$d')"
        else
            body="$body${body:+,
}$(sed '1d;$d' "$template")"
        fi
    done
    if [ -n "$events" ]; then
        body="$body${body:+,
}  \"hooks\": {
$events
  }"
    fi
    printf '{\n%s\n}\n' "$body"
}

# framework_settings_parts <framework-dir> <file> — the parts <file> was composed
# from, when it is byte-identical to a composition; returns 1 when it is not.
framework_settings_parts() {
    local dir="$1" file="$2" subset
    for subset in "permissions" "hooks" "reminders" "permissions hooks" \
                  "permissions reminders" "hooks reminders" "permissions hooks reminders"; do
        if compose_settings "$dir" "$subset" | cmp -s - "$file"; then
            echo "$subset"
            return 0
        fi
    done
    return 1
}
