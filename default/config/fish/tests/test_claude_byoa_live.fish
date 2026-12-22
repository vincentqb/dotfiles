#!/usr/bin/env fish
# claude-byoa against the real wrapper. The stub of test_claude_byoa.fish
# cannot stand in for what decides a session's account: how the wrapper treats
# the credential command in the config directory's settings.json (CREDENTIALS
# in claude-byoa.fish). Not a pre-commit hook: it needs a Midway session and
# the quennv-ai profile, and bills that account one short prompt each to
# Fable 5.2 and Sonnet 5.6. Every launch gets a scratch CLAUDE_CONFIG_DIR, so
# the real ~/.claude/settings.json is neither read nor written.
#   fish default/config/fish/tests/test_claude_byoa_live.fish
set -l here (path resolve (status dirname))
set -g function_file $here/../functions/claude-byoa.fish
set -g setup_file $here/../functions/byoa-setup.fish
set -g wrapper $HOME/.toolbox/bin/claude
set -g prompt -p 'Reply with the single word OK.' --output-format json
set -g failures 0
# So that it also runs from inside a Claude Code session. A claude-byoa session
# hands CC_NO_RECOMMENDATIONS to its children: left set, the wrapper would write
# nothing below whether or not the function asked for that.
set --erase CLAUDECODE CC_NO_RECOMMENDATIONS

set -l scratch (mktemp -d); or exit 1
function _cleanup --on-event fish_exit --inherit-variable scratch
    rm -r -- $scratch
end

function report --argument-names name passed
    if test "$passed" = 1
        echo "ok - $name"
    else
        echo "not ok - $name"
        printf '    %s\n' $argv[3..]
        set -g failures (math $failures + 1)
    end
end

function byoa_in --description 'byoa_in DIR ARGS...: claude-byoa ARGS with the prompt, in config directory DIR; its JSON lands in $reply'
    set -g reply (CLAUDE_CONFIG_DIR=$argv[1] timeout 300 fish --no-config \
        -c 'source $argv[1]; claude-byoa $argv[2..]' $function_file $argv[2..] $prompt </dev/null 2>/dev/null | string collect)
end

function wrapper_in --description 'wrapper_in DIR ARGS...: the same for the wrapper itself'
    set -g reply (CLAUDE_CONFIG_DIR=$argv[1] timeout 300 $wrapper $argv[2..] $prompt </dev/null 2>/dev/null | string collect)
end

function reply_is --description 'reply_is JQ-FILTER: the filter holds of $reply'
    test (printf '%s\n' $reply | jq --raw-output $argv[1] 2>/dev/null; or echo false) = true
end

function summary --description 'what $reply says, for a failure report'
    printf '%s\n' $reply | jq --raw-output '"error \(.is_error), answered by \(.modelUsage // {} | keys | join(", ")): \(.result | tostring | .[0:300])"' 2>/dev/null
    or echo "no JSON reply: "(string sub --length 300 -- "$reply")
end

function command_in --description 'command_in DIR: the credential command in its settings.json, if any'
    jq --raw-output '.awsCredentialExport // empty' $argv[1]/settings.json 2>/dev/null
end

# 1. A config directory whose settings.json already holds the default account's
#    credential command, which the wrapper did not write there: what the
#    dotfiles copy of settings.json installs on a new machine.
set -l default_command "\"$wrapper\" default-credential-export"
set -l stuck $scratch/stuck
mkdir $stuck
jq --null-input --arg command $default_command '{awsCredentialExport: $command}' >$stuck/settings.json

# The control, without which the case after it shows nothing: the wrapper's
# --aws-profile alone leaves this session on the default account, whose role
# may not invoke Fable 5.2. Should it answer one day, Fable 5.2 no longer
# tells the two accounts apart.
wrapper_in $stuck --aws-profile quennv-ai --settings $HOME/.claude/settings-byoa.json --model 'claude-fable-5-2[1m]'
report 'control: there, --aws-profile alone gets an IAM 403 for Fable 5.2' \
    (reply_is '.is_error and (.result | tostring | test("is not authorized to perform: bedrock:InvokeModel"))'; and echo 1; or echo 0) (summary)

byoa_in $stuck
report 'claude-byoa is answered by Fable 5.2 there, so by the account of its profile' \
    (reply_is '(.is_error | not) and (.modelUsage | has("claude-fable-5-2"))'; and echo 1; or echo 0) (summary)
report 'and leaves the file its command' \
    (test (command_in $stuck) = $default_command; and echo 1; or echo 0) "now: "(command_in $stuck)

# 2. An empty config directory, where the wrapper writes whatever it recommends.
set -l empty $scratch/empty
mkdir $empty
byoa_in $empty 'claude-sonnet-5-6[1m]'
report 'in an empty config directory claude-byoa is answered by the model asked for' \
    (reply_is '(.is_error | not) and (.modelUsage | has("claude-sonnet-5-6"))'; and echo 1; or echo 0) (summary)
report 'and the wrapper writes no credential command for other sessions to pick up' \
    (test -z (command_in $empty); and echo 1; or echo 0) "now: "(command_in $empty)

# 3. A config directory the wrapper manages: a plain launch has put the default
#    account's command there, and the wrapper rewrites what it wrote itself.
#    These launches send no prompt and bill nothing: the wrapper settles the
#    file before Claude Code starts, which then stops for want of a prompt.
function launch_in --description 'launch_in DIR ARGS...: the wrapper with ARGS and no prompt, in config directory DIR'
    CLAUDE_CONFIG_DIR=$argv[1] timeout 120 $wrapper $argv[2..] -p </dev/null >/dev/null 2>&1
end

function command_is --description 'command_is NAME DIR WANT: the credential command in DIR/settings.json is WANT'
    report $argv[1] (test "$(command_in $argv[2])" = "$argv[3]"; and echo 1; or echo 0) \
        "want: $argv[3]" "now:  $(command_in $argv[2])"
end

set -l profile_command "\"$wrapper\" default-credential-export --profile quennv-ai"
set -l managed $scratch/managed
mkdir $managed
launch_in $managed
command_is 'a plain launch puts the command of the default account in an empty config directory' \
    $managed $default_command

# The control for the last case, and what the bare recipe does to every other
# session that reads the file.
launch_in $managed --aws-profile quennv-ai
command_is 'control: there, --aws-profile alone rewrites the command to name the profile' \
    $managed $profile_command

# The repair is one plain launch, from outside a claude-byoa session: inside
# one the variable is inherited and the wrapper leaves the file as it is.
CC_NO_RECOMMENDATIONS=1 launch_in $managed
command_is 'a plain launch with CC_NO_RECOMMENDATIONS=1 leaves it there' $managed $profile_command
launch_in $managed
command_is 'a plain launch without it points the command back' $managed $default_command

CLAUDE_CONFIG_DIR=$managed timeout 120 fish --no-config \
    -c 'source $argv[1]; claude-byoa -p' $function_file </dev/null >/dev/null 2>&1
command_is 'and claude-byoa leaves it so, where --aws-profile alone did not' $managed $default_command

# byoa-setup --repair is that plain launch, and its own test has only a stub
# for the wrapper. Here it starts with the variable set, as it would inside a
# claude-byoa session, and has to shed it. It also asks this machine's profile
# for credentials, as every launch above did.
launch_in $managed --aws-profile quennv-ai
set -l before (command_in $managed)
set -l setup_says (CLAUDE_CONFIG_DIR=$managed CC_NO_RECOMMENDATIONS=1 timeout 120 fish --no-config \
    -c 'source $argv[1]; byoa-setup --repair' $setup_file 2>&1)
set -l setup_status $status
report 'byoa-setup --repair resets a command that names the profile' \
    (test "$before" = "$profile_command" -a $setup_status -eq 0 -a "$(command_in $managed)" = "$default_command"
        and echo 1; or echo 0) "before: $before" "status $setup_status" $setup_says "now:    $(command_in $managed)"

echo "$failures failed"
test $failures -eq 0
