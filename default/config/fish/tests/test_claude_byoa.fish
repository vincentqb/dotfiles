#!/usr/bin/env fish
# claude-byoa, offline: a stub `claude` in a scratch HOME records the argv and
# the environment it gets, and settings-byoa.json is read for the rows the
# default must be among. The scratch HOME has a space in it, so the credential
# command has to survive both JSON and a shell.
# test_claude_byoa_live.fish runs the function against the real wrapper.
#   fish default/config/fish/tests/test_claude_byoa.fish
set -l here (path resolve (status dirname))
set -l settings_file $here/../../../claude/settings-byoa.json
set -g function_file $here/../functions/claude-byoa.fish
source $function_file
# A claude-byoa session hands the variable to its children: left set, the stub
# would see it whether or not the function passed it.
set --erase CC_NO_RECOMMENDATIONS

set -l scratch (mktemp -d); or exit 1
function _cleanup --on-event fish_exit --inherit-variable scratch
    rm -r -- $scratch
end
set -gx HOME "$scratch/ho me"
mkdir -p $HOME/.toolbox/bin $HOME/.claude
cp $settings_file $HOME/.claude/settings-byoa.json
printf '%s\n' '#!/bin/sh' \
    'printf "%s\n" "$@" >"$HOME/argv"' \
    'printf "%s\n" "${CC_NO_RECOMMENDATIONS-unset}" >"$HOME/env"' >$HOME/.toolbox/bin/claude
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

function byoa --description 'claude-byoa ARGS... with fresh argv and env files'
    rm -f $HOME/argv $HOME/env
    claude-byoa $argv
    set -g byoa_status $status
end

function argv_is --description 'argv_is NAME WANT...: the stub got exactly WANT, with SETTINGS for the --settings value, which lands in $byoa_settings'
    set -l got (cat $HOME/argv 2>/dev/null)
    set -g byoa_settings
    if set -l i (contains --index -- --settings $got)
        set -g byoa_settings $got[(math $i + 1)]
        set got[(math $i + 1)] SETTINGS
    end
    set -l want (string escape -- $argv[2..] | string join ' ')
    set got (string escape -- $got | string join ' ')
    report $argv[1] (test "$got" = "$want"; and echo 1; or echo 0) "want: $want" "got:  $got"
end

function export_is --description 'export_is NAME PROFILE: $byoa_settings carries the credential command for PROFILE'
    set -l want "true && \"$HOME/.toolbox/bin/claude\" default-credential-export --profile $argv[2]"
    set -l got (printf '%s\n' $byoa_settings | jq --raw-output .awsCredentialExport 2>&1)
    report $argv[1] (test "$got" = "$want"; and echo 1; or echo 0) "want: $want" "got:  $got"
end

function refused --description 'refused NAME STATUS: claude-byoa returned STATUS and never ran claude'
    report $argv[1] (test $byoa_status -eq $argv[2]; and not test -e $HOME/argv; and echo 1; or echo 0) "status $byoa_status"
end

byoa
argv_is 'bare: quennv-ai, Fable 5.2' \
    --aws-profile quennv-ai --settings SETTINGS --model 'claude-fable-5-2[1m]'
set -l got (cat $HOME/argv)
set -l default $got[(math (contains -i -- --model $got) + 1)]
export_is 'the session settings carry the credential command for quennv-ai' quennv-ai

# The session's account must not hang on ~/.claude/settings.json: see the
# CREDENTIALS comment in claude-byoa.fish.
set -l rest (printf '%s\n' $byoa_settings | jq --sort-keys --compact-output 'del(.awsCredentialExport)' 2>&1)
set -l file (jq --sort-keys --compact-output . $settings_file)
report 'and otherwise equal settings-byoa.json' (test "$rest" = "$file"; and echo 1; or echo 0) \
    "file: $file" "got:  $rest"
report 'the wrapper is told not to write its recommendations' \
    (test (cat $HOME/env) = 1; and echo 1; or echo 0) "CC_NO_RECOMMENDATIONS: "(cat $HOME/env)

# Claude Code hands the command to a shell: here the stub is the wrapper it names.
set -l export (printf '%s\n' $byoa_settings | jq --raw-output .awsCredentialExport)
rm -f $HOME/argv
sh -c $export
set -l ran (cat $HOME/argv 2>/dev/null | string join ' ')
report 'run by a shell, the command asks the wrapper for the profile credentials' \
    (test "$ran" = 'default-credential-export --profile quennv-ai'; and echo 1; or echo 0) "ran: $ran"

byoa 'claude-sonnet-5-6[1m]' -p 'hello world'
argv_is 'a first positional argument is the model; the rest pass intact' \
    --aws-profile quennv-ai --settings SETTINGS --model 'claude-sonnet-5-6[1m]' -p 'hello world'

byoa --aws-profile other
argv_is '--aws-profile NAME picks the account' \
    --aws-profile other --settings SETTINGS --model $default
export_is 'and the credential command follows it' other

byoa --aws-profile=other -p x
argv_is '--aws-profile=NAME too' \
    --aws-profile other --settings SETTINGS --model $default -p x

byoa -p x --aws-profile other
argv_is '--aws-profile after other arguments' \
    --aws-profile other --settings SETTINGS --model $default -p x

byoa --aws-profile 2>/dev/null
refused '--aws-profile without a value fails before claude runs' 2

for name in 'a;b' 'a b' '$(id)' 'a"b'
    byoa --aws-profile $name 2>/dev/null
    refused "a profile name a shell would read as more is refused: $name" 2
end

# In a child fish: jq's own complaint comes from a command substitution, which
# a redirection on the function does not reach.
function fails_in_child --description 'fails_in_child NAME: claude-byoa fails with status 1 and never runs claude'
    rm -f $HOME/argv
    fish --no-config -c 'source $argv[1]; claude-byoa' $function_file 2>/dev/null
    set -g byoa_status $status
    refused $argv[1] 1
end

mv $HOME/.claude/settings-byoa.json $HOME/.claude/away.json
fails_in_child 'without settings-byoa.json it fails before claude runs'
echo '{"availableModels": [' >$HOME/.claude/settings-byoa.json
fails_in_child 'with a settings-byoa.json that is not JSON too'
mv $HOME/.claude/away.json $HOME/.claude/settings-byoa.json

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
if "awsCredentialExport" in s:
    print("settings-byoa.json has its own awsCredentialExport")
' $settings_file $default; or echo 'could not read settings-byoa.json')
report 'the default and every row sit in both lists of settings-byoa.json' \
    (test -z "$problems"; and echo 1; or echo 0) $problems

echo "$failures failed"
test $failures -eq 0
