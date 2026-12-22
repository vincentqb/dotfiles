#!/usr/bin/env fish
# claude-byoa, offline: a stub `claude` in a scratch HOME records the argv it
# gets, and settings-byoa.json is read for the rows the default must be among.
#   fish default/config/fish/tests/test_claude_byoa.fish
set -l here (path resolve (status dirname))
set -l settings_file $here/../../../claude/settings-byoa.json
source $here/../functions/claude-byoa.fish

set -l scratch (mktemp -d); or exit 1
function _cleanup --on-event fish_exit --inherit-variable scratch
    rm -r -- $scratch
end
set -gx HOME $scratch
mkdir -p $HOME/.toolbox/bin
printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$@" >"$HOME/argv"' >$HOME/.toolbox/bin/claude
chmod +x $HOME/.toolbox/bin/claude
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

function byoa --description 'claude-byoa ARGS... with a fresh argv file'
    rm -f $HOME/argv
    claude-byoa $argv
    set -g byoa_status $status
end

function argv_is --description 'argv_is NAME WANT...: the stub got exactly WANT'
    set -l want (string escape -- $argv[2..] | string join ' ')
    set -l got (string escape -- (cat $HOME/argv 2>/dev/null) | string join ' ')
    report $argv[1] (test "$got" = "$want"; and echo 1) "want: $want" "got:  $got"
end

set -l s $HOME/.claude/settings-byoa.json

byoa
argv_is 'bare: quennv-ai, Fable 5.2' \
    --aws-profile quennv-ai --settings $s --model 'claude-fable-5-2[1m]'
set -l got (cat $HOME/argv)
set -l default $got[(math (contains -i -- --model $got) + 1)]

byoa 'claude-sonnet-5-6[1m]' -p 'hello world'
argv_is 'a first positional argument is the model; the rest pass intact' \
    --aws-profile quennv-ai --settings $s --model 'claude-sonnet-5-6[1m]' -p 'hello world'

byoa --aws-profile other
argv_is '--aws-profile NAME picks the account' \
    --aws-profile other --settings $s --model $default

byoa --aws-profile=other -p x
argv_is '--aws-profile=NAME too' \
    --aws-profile other --settings $s --model $default -p x

byoa -p x --aws-profile other
argv_is '--aws-profile after other arguments' \
    --aws-profile other --settings $s --model $default -p x

byoa --aws-profile 2>/dev/null
report '--aws-profile without a value fails before claude runs' \
    (test $byoa_status -ne 0; and not test -e $HOME/argv; and echo 1) "status $byoa_status"

# With enforceAvailableModels on, a model missing from availableModels is
# silently swapped for another, and one without a modelOverrides row gets no
# Bedrock ID for this account.
set -l problems (python3 -I -c '
import json, sys
s = json.load(open(sys.argv[1]))
rows, over = set(s["availableModels"]), set(s["modelOverrides"])
if sys.argv[2] not in rows:
    print(f"the default {sys.argv[2]} is not in availableModels")
for m in sorted(rows - over):
    print(f"{m} is in availableModels but not in modelOverrides")
for m in sorted(over - rows):
    print(f"{m} is in modelOverrides but not in availableModels")
' $settings_file $default; or echo 'could not read settings-byoa.json')
report 'the default and every row sit in both lists of settings-byoa.json' \
    (test -z "$problems"; and echo 1) $problems

echo "$failures failed"
test $failures -eq 0
