#!/usr/bin/env fish
# codex-byoa, offline: a stub `codex` in a scratch HOME records the argv it
# gets, and byoa.config.toml is read for the defaults it must repeat.
#   fish default/config/fish/tests/test_codex_byoa.fish
set -l here (path resolve (status dirname))
set -l toml $here/../../../codex/byoa.config.toml
source $here/../functions/codex-byoa.fish

set -l scratch (mktemp -d); or exit 1
function _cleanup --on-event fish_exit --inherit-variable scratch
    rm -r -- $scratch
end
set -gx HOME $scratch
mkdir -p $HOME/.toolbox/bin
printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$@" >"$HOME/argv"' >$HOME/.toolbox/bin/codex
chmod +x $HOME/.toolbox/bin/codex
set -g failures 0

function report --argument-names name passed
    if test "$passed" = 1
        echo "ok - $name"
    else
        echo "not ok - $name"
        printf '    %s\n' $argv[3..]
        set -g failures (math $failures + 1)
    end
end

function byoa --description 'codex-byoa ARGS... with a fresh argv file'
    rm -f $HOME/argv
    codex-byoa $argv 2>/dev/null
    set -g byoa_status $status
end

function argv_is --description 'argv_is NAME WANT...: the stub got exactly WANT'
    set -l want (string escape -- $argv[2..] | string join ' ')
    set -l got (string escape -- (cat $HOME/argv 2>/dev/null) | string join ' ')
    report $argv[1] (test "$got" = "$want"; and echo 1; or echo 0) "want: $want" "got:  $got"
end

function head_for --argument-names profile model
    # The options codex-byoa puts before the caller's own arguments.
    printf '%s\n' --profile byoa \
        -c 'model_provider="amazon-bedrock-runtime"' \
        -c "model_providers.amazon-bedrock-runtime.aws.credential_export.args=[\"amzn\",\"credential-process\",\"--aws-profile\",\"$profile\"]" \
        -c "model=\"$model\""
end

byoa
argv_is 'bare: quennv-ai, GPT-6.3 Astra' (head_for quennv-ai global.openai.gpt-6.3-astra)
set -l got (cat $HOME/argv)
set -l default_model (string match --regex --groups-only '^model="([^"]+)"$' -- $got)
set -l default_profile (string match --regex --groups-only '"--aws-profile","([^"]+)"\]$' -- $got)

byoa --aws-profile ipc-pcb-science -m us.openai.gpt-6.1-terra
argv_is '--aws-profile NAME picks the account; -m passes after the default' \
    (head_for ipc-pcb-science $default_model) -m us.openai.gpt-6.1-terra

byoa --aws-profile=other exec --json 'a b'
argv_is '--aws-profile=NAME too; the rest pass intact' \
    (head_for other $default_model) exec --json 'a b'

byoa exec --aws-profile other 'a b'
argv_is '--aws-profile after other arguments' (head_for other $default_model) exec 'a b'

byoa --aws-profile
report '--aws-profile without a value fails before codex runs' \
    (test $byoa_status -ne 0; and not test -e $HOME/argv; and echo 1; or echo 0) "status $byoa_status"

byoa --aws-profile 'a",b'
report 'a name that could end the TOML array is refused' \
    (test $byoa_status -eq 2; and not test -e $HOME/argv; and echo 1; or echo 0) "status $byoa_status"

# A bare `codex --profile byoa` reads its defaults from byoa.config.toml.
set -l toml_model (string match --regex --groups-only '^model = "([^"]+)"$' <$toml)
set -l toml_profile (string match --regex --groups-only '^args = \["amzn", "credential-process", "--aws-profile", "([^"]+)"\]$' <$toml)
report 'byoa.config.toml repeats the default model and account' \
    (test "$toml_model" = "$default_model" -a "$toml_profile" = "$default_profile"; and echo 1; or echo 0) \
    "function: $default_model on $default_profile" "toml:     $toml_model on $toml_profile"

echo "$failures failed"
test $failures -eq 0
