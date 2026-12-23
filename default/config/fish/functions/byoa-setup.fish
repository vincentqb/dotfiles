function byoa-setup --description 'Ready this machine for claude-byoa and codex-byoa: tools, the AWS profile and its credentials, the credential command all Claude sessions share'
    # One command for a machine that has pulled these dotfiles:
    #
    #   byoa-setup ACCOUNT    # check, and add the profile if this machine lacks it
    #   byoa-setup            # check only
    #   byoa-setup --repair   # also reset the shared credential command (5 below)
    #
    # ACCOUNT is the 12-digit AWS account of the profile, quennv-ai unless
    # --aws-profile NAME says otherwise (--role ROLE, default Admin). It is an
    # argument so that it stays out of this repo: my internal notes have it
    # (2026/awsaccount). From another shell, or right after the pull that
    # brought this file, run the launcher, which sources it and takes the same
    # arguments:
    #
    #   git -C ~/dotfiles pull && ~/dotfiles/install-byoa.fish ACCOUNT
    #
    # This file is no script: it only defines the function. And fish may not
    # find it at once: having found a name to be no command, it goes on saying
    # so for a while after the file is there (fish 4.9.3: still at 2 seconds,
    # no longer at 17), and typing the name may be lookup enough.
    #
    # It stops at the first thing that needs a human and says what:
    #   1. jq, aws, ada and toolbox Claude Code are installed.
    #   2. claude-byoa here carries its own credential command (CREDENTIALS in
    #      claude-byoa.fish), and settings-byoa.json is in place.
    #   3. The AWS profile exists. If not, and ACCOUNT is given, ada adds it.
    #      ada writes its own profile file before ~/.aws/config, so an add that
    #      fails between the two leaves the name in the first only, and the
    #      next add refuses it as existing. Such a leftover is deleted and
    #      added again, but only when it is for ACCOUNT. Claude Code's sandbox
    #      is one place where the second write fails, so run this in a regular
    #      terminal.
    #   4. The profile yields credentials, for ACCOUNT when given. This needs a
    #      Midway session.
    #   5. The credential command in settings.json (of ~/.claude, or of
    #      CLAUDE_CONFIG_DIR), which every Claude session on the machine reads,
    #      names no profile. A bare `claude --aws-profile` rewrites it to name
    #      one, and every plain session then runs on that account. --repair
    #      resets it with one plain launch that sends no prompt: the wrapper
    #      rewrites the file before Claude Code stops for want of one. The
    #      launch must not inherit CC_NO_RECOMMENDATIONS, which a claude-byoa
    #      session hands its children.
    # ../tests/test_byoa_setup.fish runs this, and the launcher, against stub
    # aws, ada and claude;
    # ../tests/test_claude_byoa_live.fish runs the repair against the real
    # wrapper.
    argparse 'aws-profile=' 'role=' repair -- $argv
    or return 2
    set --local profile quennv-ai
    set --query _flag_aws_profile; and set profile $_flag_aws_profile
    set --local role Admin
    set --query _flag_role; and set role $_flag_role
    set --local account $argv[1]
    if set --query argv[2]; or begin
            set --query argv[1]; and not string match --quiet --regex '^[0-9]{12}$' -- $account
        end
        echo 'byoa-setup: usage: byoa-setup [ACCOUNT] [--aws-profile NAME] [--role ROLE] [--repair], ACCOUNT being 12 digits' >&2
        return 2
    end
    set --local wrapper $HOME/.toolbox/bin/claude

    # 1.
    set --local missing
    for tool in jq aws ada
        command --query $tool; or set --append missing $tool
    end
    test -x $wrapper; or set --append missing 'toolbox Claude Code'
    if set --query missing[1]
        echo "NOT OK  not installed: "(string join ', ' $missing)
        return 1
    end
    echo 'ok      jq, aws, ada and toolbox Claude Code are installed'

    # 2.
    set --local function_file $HOME/.config/fish/functions/claude-byoa.fish
    if not test -r $function_file; or not string match --quiet '*CC_NO_RECOMMENDATIONS*' <$function_file
        echo "NOT OK  $function_file is missing or predates the credential fix"
        echo '        link ~/.config/fish/functions to these dotfiles, pull, and run this again'
        return 1
    end
    if not jq --exit-status . $HOME/.claude/settings-byoa.json >/dev/null 2>&1
        echo "NOT OK  $HOME/.claude/settings-byoa.json is missing or not JSON"
        echo '        link it to default/claude/settings-byoa.json in these dotfiles'
        return 1
    end
    echo 'ok      claude-byoa carries its own credential command, settings-byoa.json is in place'

    # 3.
    if contains -- $profile (aws configure list-profiles 2>/dev/null)
        echo "ok      AWS profile $profile"
    else if not set --query account[1]
        echo "NOT OK  this machine has no AWS profile $profile"
        echo '        run it again with the account: byoa-setup ACCOUNT'
        return 1
    else
        set --local leftover (ada profile print --profile $profile 2>/dev/null)
        if test $status -eq 0
            set --local its_account (string replace --filter --regex '^Account: ' '' -- $leftover)
            if test "$its_account" != $account
                echo "NOT OK  ada already has a profile $profile, for account $its_account"
                echo "        delete it (ada profile delete --profile $profile) or name another with --aws-profile"
                return 1
            end
            if not ada profile delete --profile $profile
                echo "NOT OK  ada could not delete its leftover profile $profile"
                return 1
            end
        end
        if not ada profile add --profile $profile --account $account --provider isengard --role $role
            echo "NOT OK  ada could not add the profile $profile"
            return 1
        end
        echo "ok      AWS profile $profile, added"
    end

    # 4.
    set --local identity (aws sts get-caller-identity --profile $profile --query Account --output text 2>&1)
    if test $status -ne 0
        echo "NOT OK  the profile $profile yields no credentials: $identity[1]"
        echo '        run mwinit, then this again'
        return 1
    end
    if set --query account[1]; and test "$identity" != $account
        echo "NOT OK  the profile $profile is account $identity, not $account"
        return 1
    end
    echo "ok      credentials for account $identity"

    # 5.
    set --local settings $HOME/.claude/settings.json
    set --query CLAUDE_CONFIG_DIR; and set settings $CLAUDE_CONFIG_DIR/settings.json
    set --local shared (jq --raw-output '.awsCredentialExport // empty' $settings 2>/dev/null)
    if string match --quiet -- '* --profile *' "$shared"; and set --query _flag_repair
        env -u CC_NO_RECOMMENDATIONS -u CLAUDECODE $wrapper -p </dev/null >/dev/null 2>&1
        set shared (jq --raw-output '.awsCredentialExport // empty' $settings 2>/dev/null)
        if string match --quiet -- '* --profile *' "$shared"
            echo "NOT OK  a plain launch left the shared credential command as it was: $shared"
            echo "        the wrapper no longer tracks it, so set awsCredentialExport in $settings by hand to:"
            echo "        \"$wrapper\" default-credential-export"
            return 1
        end
        echo 'ok      the shared credential command names no profile, reset by one plain launch'
    else if string match --quiet -- '* --profile *' "$shared"
        echo "NOT OK  the credential command all Claude sessions here share names a profile: $shared"
        echo '        so every plain session runs on that account. Reopen any session started with a'
        echo '        bare `claude --aws-profile` as `claude-byoa -c`, then: byoa-setup --repair'
        return 1
    else
        echo 'ok      the shared credential command names no profile'
    end

    echo "ready   claude-byoa and codex-byoa can use $profile here"
end
