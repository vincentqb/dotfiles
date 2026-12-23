#!/usr/bin/env fish
# byoa-setup, offline: stub aws, ada and claude keep a machine's state in files
# under a scratch HOME and log what they are asked. PATH holds the stubs, jq
# and a few file tools, nothing else, so no case can reach the real ada or aws.
# The account IDs are AWS's documentation examples.
#   fish default/config/fish/tests/test_byoa_setup.fish
set -l here (path resolve (status dirname))
set -g repo_function $here/../functions/claude-byoa.fish
set -g repo_settings $here/../../../claude/settings-byoa.json
set -g launcher $here/../../../../install-byoa.fish
source $here/../functions/byoa-setup.fish

set -l scratch (mktemp -d); or exit 1
set -g rm (command --search rm)
function _cleanup --on-event fish_exit --inherit-variable scratch
    $rm -r -- $scratch
end
set -g stubs $scratch/stubs
set -l tools $scratch/tools
mkdir -p $stubs $tools
for tool in jq env cat rm mv mkdir cp touch
    ln -s (command --search $tool) $tools/$tool; or exit 1
end
# fish for the launcher, by its real path, where it finds its own files. With
# the scratch HOME and no XDG_CONFIG_HOME it reads no config of mine.
printf '%s\n' '#!/bin/sh' 'exec '(string escape -- (command --search fish))' "$@"' >$tools/fish
chmod +x $tools/fish
set --erase XDG_CONFIG_HOME XDG_DATA_HOME
set -gx HOME "$scratch/ho me"
set -g state $HOME/state
set -g wrapper $HOME/.toolbox/bin/claude
set -g default_command "\"$wrapper\" default-credential-export"
set -g profile_command "$default_command --profile quennv-ai"
set -g account 111122223333
set -g other_account 999988887777
mkdir -p $HOME/.toolbox/bin $HOME/.claude $HOME/.config/fish/functions

printf '%s\n' '#!/bin/sh' \
    'echo "aws $*" >>"$HOME/state/log"' \
    'case "$1 $2" in' \
    '"configure list-profiles") cat "$HOME/state/aws-profiles"; exit 0 ;;' \
    '"sts get-caller-identity")' \
    '    if [ -e "$HOME/state/sts-fails" ]; then' \
    '        echo "Error when retrieving credentials from custom-process: no Midway session" >&2' \
    '        exit 255' \
    '    fi' \
    '    cat "$HOME/state/sts-account"; exit 0 ;;' \
    esac \
    'echo "stub aws: unexpected: $*" >&2; exit 2' >$stubs/aws

# ada as GoAmzn-AmalfiCli has it: add refuses a name its own file already has.
printf '%s\n' '#!/bin/sh' \
    'echo "ada $*" >>"$HOME/state/log"' \
    '[ "$1" = profile ] || { echo "stub ada: unexpected: $*" >&2; exit 2; }' \
    'verb=$2; shift 2' \
    'while [ $# -gt 0 ]; do' \
    '    case "$1" in' \
    '    --profile) profile=$2 ;; --account) account=$2 ;; --role) role=$2 ;; --provider) provider=$2 ;;' \
    '    *) echo "stub ada: unexpected: $1" >&2; exit 2 ;;' \
    '    esac' \
    '    shift 2' \
    done \
    'file="$HOME/state/ada-$profile"' \
    'case "$verb" in' \
    'print) [ -e "$file" ] || exit 1; cat "$file" ;;' \
    'delete) [ -e "$file" ] || exit 1; rm "$file" ;;' \
    'add)' \
    '    if [ -e "$file" ]; then echo "Profile already exists, please delete and re-add" >&2; exit 1; fi' \
    '    [ -e "$HOME/state/ada-add-fails" ] && exit 1' \
    '    printf "Profile: %s\nProvider: %s\nAccount: %s\nRole: %s\nPartition: aws\n" "$profile" "$provider" "$account" "$role" >"$file"' \
    '    echo "$profile" >>"$HOME/state/aws-profiles" ;;' \
    '*) echo "stub ada: unexpected verb: $verb" >&2; exit 2 ;;' \
    esac >$stubs/ada

# The wrapper on a launch without a prompt: it rewrites the credential command
# it tracks, unless told to write nothing, and Claude Code then stops.
printf '%s\n' '#!/bin/sh' \
    'echo "claude $* | CC_NO_RECOMMENDATIONS=${CC_NO_RECOMMENDATIONS-unset} CLAUDECODE=${CLAUDECODE-unset}" >>"$HOME/state/log"' \
    'if [ "${CC_NO_RECOMMENDATIONS-unset}" = unset ] && [ -e "$HOME/state/wrapper-tracks" ]; then' \
    '    jq --arg c "\"$HOME/.toolbox/bin/claude\" default-credential-export" ".awsCredentialExport = \$c" "$HOME/.claude/settings.json" >"$HOME/.claude/new.json"' \
    '    mv "$HOME/.claude/new.json" "$HOME/.claude/settings.json"' \
    fi \
    'exit 1' >$wrapper
chmod +x $stubs/aws $stubs/ada $wrapper
cp $stubs/ada $scratch/ada.kept
cp $wrapper $scratch/claude.kept
set -gx PATH $stubs $tools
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

function ada_profile --description 'ada_profile NAME ACCOUNT: what ada prints for such a profile'
    printf 'Profile: %s\nProvider: isengard\nAccount: %s\nRole: Admin\nPartition: aws\n' $argv
end

function machine --description 'a machine with nothing to do: the profile, its credentials, the default command'
    rm -r -- $state 2>/dev/null
    mkdir -p $state
    echo quennv-ai >$state/aws-profiles
    ada_profile quennv-ai $account >$state/ada-quennv-ai
    echo $account >$state/sts-account
    touch $state/wrapper-tracks $state/log
    cp $repo_function $HOME/.config/fish/functions/claude-byoa.fish
    cp $repo_settings $HOME/.claude/settings-byoa.json
    jq --null-input --arg command $default_command '{awsCredentialExport: $command, model: "m"}' >$HOME/.claude/settings.json
end

function without_profile --description 'the same machine before anything added the profile'
    machine
    true >$state/aws-profiles
    rm $state/ada-quennv-ai
end

function run --description 'run ARGS...: byoa-setup ARGS; its output lands in $out, its status in $run_status'
    set -g out (byoa-setup $argv 2>&1)
    set -g run_status $status
end

function said --description 'said TEXT: some line of $out contains TEXT'
    string match --quiet -- "*$argv[1]*" $out
end

function asked --description 'asked LINE: the stubs logged exactly LINE'
    contains -- "$argv[1]" (cat $state/log)
end

function asked_any --description 'asked_any PREFIX: the stubs logged a line starting with PREFIX'
    string match --quiet -- "$argv[1]*" (cat $state/log)
end

function shared_command
    jq --raw-output '.awsCredentialExport // empty' $HOME/.claude/settings.json
end

function check --description 'check NAME CONDITION...: report NAME by the status of CONDITION, with the output and the log'
    set -l name $argv[1]
    report $name (eval $argv[2..]; and echo 1; or echo 0) "status $run_status" $out "log:" (cat $state/log)
end

set -l add "ada profile add --profile quennv-ai --account $account --provider isengard --role Admin"
set -l sts 'aws sts get-caller-identity --profile quennv-ai --query Account --output text'

machine
run $account
check 'a ready machine passes' 'test $run_status -eq 0; and said "ready   claude-byoa and codex-byoa can use quennv-ai here"'
check 'and nothing is added, deleted or launched' 'not asked_any "ada profile add"; and not asked_any "ada profile delete"; and not asked_any claude'
check 'the credentials are asked of the profile' "asked '$sts'"

machine
run
check 'without ACCOUNT a ready machine passes too' 'test $run_status -eq 0; and said ready'

without_profile
run
check 'no profile and no ACCOUNT: it says to pass one and adds nothing' \
    'test $run_status -eq 1; and said "byoa-setup ACCOUNT"; and not asked_any "ada profile add"'

without_profile
run $account
check 'no profile, with ACCOUNT: ada adds it' "test \$run_status -eq 0; and asked '$add'; and not asked_any 'ada profile delete'"
check 'and its credentials are then asked for' "asked '$sts'"

without_profile
echo quennv-ai-old >$state/aws-profiles
run $account
check 'a profile whose name only starts the same does not count' "test \$run_status -eq 0; and asked '$add'"

# What a failed add leaves: the name in ada's own file, not in ~/.aws/config.
without_profile
ada_profile quennv-ai $account >$state/ada-quennv-ai
run $account
check 'a leftover in ada for this account is deleted, then added' \
    "test \$run_status -eq 0; and asked 'ada profile delete --profile quennv-ai'; and asked '$add'"
set -l lines (cat $state/log)
set -l deleted (contains --index -- 'ada profile delete --profile quennv-ai' $lines)
set -l added (contains --index -- $add $lines)
check 'in that order' "test '$deleted' -lt '$added'"

without_profile
ada_profile quennv-ai $other_account >$state/ada-quennv-ai
run $account
check 'a leftover for another account stops it, and nothing is deleted or added' \
    "test \$run_status -eq 1; and said $other_account; and not asked_any 'ada profile delete'; and not asked_any 'ada profile add'"

without_profile
touch $state/ada-add-fails
run $account
check 'it stops when ada cannot add the profile' 'test $run_status -eq 1; and said "could not add"; and not said ready'

machine
run 12345
check 'an ACCOUNT that is not 12 digits is refused before anything runs' 'test $run_status -eq 2; and test -z "$(cat $state/log)"'
run $account $account
check 'so is a second positional argument' 'test $run_status -eq 2; and test -z "$(cat $state/log)"'

machine
touch $state/sts-fails
run $account
check 'no credentials: it stops and says mwinit' 'test $run_status -eq 1; and said mwinit; and said "no Midway session"'

machine
echo $other_account >$state/sts-account
run $account
check 'a profile that is another account stops it' "test \$run_status -eq 1; and said 'is account $other_account, not $account'"

without_profile
run $account --aws-profile other --role ReadOnly
check '--aws-profile and --role name another profile' \
    "test \$run_status -eq 0; and asked 'ada profile add --profile other --account $account --provider isengard --role ReadOnly'"
check 'whose credentials are the ones asked for' \
    'asked "aws sts get-caller-identity --profile other --query Account --output text"; and said "can use other here"'

# The shared credential command, and its repair.
function pointed_at_profile --description 'a ready machine whose shared command names the profile'
    machine
    jq --null-input --arg command $profile_command '{awsCredentialExport: $command, model: "m"}' >$HOME/.claude/settings.json
end

pointed_at_profile
run $account
check 'a shared command that names a profile stops it, and nothing is launched' \
    'test $run_status -eq 1; and said "byoa-setup --repair"; and not asked_any claude; and test "$(shared_command)" = "$profile_command"'

# As from inside a claude-byoa session, whose children inherit both.
pointed_at_profile
set -gx CC_NO_RECOMMENDATIONS 1
set -gx CLAUDECODE 1
run --repair
set --erase CC_NO_RECOMMENDATIONS CLAUDECODE
check '--repair resets it' 'test $run_status -eq 0; and test "$(shared_command)" = "$default_command"'
check 'with one plain launch, no prompt, and neither inherited variable' \
    'test (string match -- "claude *" (cat $state/log) | count) -eq 1; and asked "claude -p | CC_NO_RECOMMENDATIONS=unset CLAUDECODE=unset"'
check 'and leaves the rest of settings.json' 'test (jq --raw-output .model $HOME/.claude/settings.json) = m'

pointed_at_profile
rm $state/wrapper-tracks
run --repair
check '--repair where the wrapper no longer tracks the command says to set it by hand' \
    'test $run_status -eq 1; and said "by hand"; and said "$default_command"; and not said ready'

machine
run --repair
check '--repair with nothing to repair launches nothing' 'test $run_status -eq 0; and not asked_any claude'

machine
rm $HOME/.claude/settings.json
run $account
check 'a machine with no settings.json yet passes' 'test $run_status -eq 0; and said ready'

machine
mkdir -p $HOME/elsewhere
jq --null-input --arg command $profile_command '{awsCredentialExport: $command}' >$HOME/elsewhere/settings.json
set -gx CLAUDE_CONFIG_DIR $HOME/elsewhere
run $account
set --erase CLAUDE_CONFIG_DIR
check 'with CLAUDE_CONFIG_DIR it is that directory whose settings.json is read' \
    'test $run_status -eq 1; and said "byoa-setup --repair"'

# What the function relies on outside itself.
machine
echo 'function claude-byoa; command claude --aws-profile quennv-ai $argv; end' >$HOME/.config/fish/functions/claude-byoa.fish
run $account
check 'a claude-byoa without the credential fix stops it' 'test $run_status -eq 1; and said "predates the credential fix"'

machine
rm $HOME/.config/fish/functions/claude-byoa.fish
run $account
check 'so does a missing claude-byoa' 'test $run_status -eq 1; and said "predates the credential fix"'

machine
rm $HOME/.claude/settings-byoa.json
run $account
check 'so does a missing settings-byoa.json' 'test $run_status -eq 1; and said settings-byoa.json'

machine
rm $stubs/ada
run $account
check 'a tool that is not installed stops it and is named' 'test $run_status -eq 1; and said "not installed: ada"'
cp $scratch/ada.kept $stubs/ada

machine
rm $wrapper
run $account
check 'so is a missing toolbox Claude Code' 'test $run_status -eq 1; and said "not installed: toolbox Claude Code"'
cp $scratch/claude.kept $wrapper

# The launcher is what another shell can run: the function's file is no script.
function launch --description 'launch ARGS...: the launcher with ARGS, from sh; output and status as for run'
    set -g out (/bin/sh -c '"$0" "$@"' $launcher $argv 2>&1)
    set -g run_status $status
end

without_profile
launch $account
check 'the launcher, run from another shell, hands its arguments to byoa-setup' \
    "test \$run_status -eq 0; and asked '$add'; and said ready"

without_profile
launch
check 'and returns its status' 'test $run_status -eq 1; and said "byoa-setup ACCOUNT"'

echo "$failures failed"
test $failures -eq 0
