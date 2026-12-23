#!/usr/bin/env fish
# Ready this machine for claude-byoa and codex-byoa, from any shell:
#
#   ~/dotfiles/install-byoa.fish ACCOUNT
#
# byoa-setup does the work, and its file says what that is and which other
# arguments it takes. That file only defines the function, so it is sourced
# here and the function then called: fish need not have found it yet.
source (path resolve (status dirname))/default/config/fish/functions/byoa-setup.fish
or exit
byoa-setup $argv
