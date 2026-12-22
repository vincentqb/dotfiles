function claude-byoa --description 'Claude Code over the BYOA Bedrock rail (billed to the quennv-ai personal account unless --aws-profile names another)'
    # The BYOA rail from #practical-ai 2026-09-23 (kushchyk): --aws-profile swaps
    # the account under toolbox Claude Code, --settings layers availableModels +
    # modelOverrides for models the managed /model picker lacks, region pinned
    # us-east-1 (Opus 5.5 capacity lives there for now).
    #
    # ACCOUNT (default since 2026-12-21): aws profile `quennv-ai`, my personal
    # Isengard account (setup and state in my internal notes, 2026/awsaccount).
    # Its ada profile and aws_review data retention (Opus 5.6 needs it) come
    # from the enable-models script there. Until it has run, a bare
    # `claude-byoa` fails, so meanwhile pass
    # `--aws-profile ipc-pcb-science 'claude-opus-5-5[1m]'`. No env var is
    # needed: the toolbox wrapper honors --aws-profile ahead of any
    # builder-account setting. ⚠ Every turn bills the account — this is not
    # the flat-rate builder subscription.
    #
    # MODEL (default since 2026-12-22): claude-fable-5-2[1m], the one current
    # Claude model the default account lacks. A first positional argument
    # picks another row of settings-byoa.json.
    # ../tests/test_claude_byoa.fish keeps the default a row there. Fable 5.2
    # and Opus 5.6 need the account's data retention at aws_review (enfable),
    # or Bedrock says "data retention mode 'default' is not available for this
    # model". quennv-ai has it since 2026-12-22, in us-east-1 (the region
    # settings-byoa.json pins), and Fable 5.2 then answered through this.
    #
    # `--aws-profile NAME` picks another account. The default before 2026-12-21,
    # `ipc-pcb-science`: Conduit account IPC-PCB-Science (471112940283), role
    # IibsAdminAccess-DO-NOT-DELETE, ada-vended via credential_process (needs a
    # valid midway session; on auth errors run `mwinit` and retry). This account
    # is FULLY ENTITLED: verified live 2026-09-24, opus-5-5 / gpt-6
    # sol+luna+astra / kimi-k3 all answer, in both us-east-1 and us-west-2;
    # 2026-10-26 added sonnet-5-5 and haiku-5-5 (plus gpt-6.1 sol/terra,
    # grok-4.7, glm-5.3 on the raw Converse probe). Its turns bill the team
    # science account.
    #
    # When is this rail still worth its bill? Since 2026-12-22, hardly ever.
    # Toolbox Claude Code's default account serves opus-5-6, sonnet-5-6 and
    # fable-5-1 itself, each with a 1M context window, as it serves opus-5-5,
    # sonnet-5-5 and haiku-5-5. Each was verified to be the model that
    # actually answered, via --output-format json modelUsage: the 5.6 pair and
    # fable-5-1 on 2026-12-22, the rest on 2026-10-26. Before that, fable-5-1
    # and, from their 2026-12-21 launch, opus-5-6 and sonnet-5-6 silently
    # answered as opus-5-5 under enforceAvailableModels, and past the
    # allowlist its role got an IAM 403. Plain `claude` now defaults to
    # opus-5-6 (settings.json `model`). Fable 5.2 is still missing there: asked
    # for it, plain `claude` silently answered as sonnet-5 or opus-5-6,
    # depending on the name (2026-12-22). Keep this rail for such a model, or
    # for that account's outages.
    #
    # History: until 2026-09-24 this rail rode the shared cecelia-prod account,
    # whose curated, us-west-2-only allowlist blocked the whole 2026-09 wave
    # (and still explicitly denies fable-5-1). `byoa-probe` now health-checks
    # the IPC rail instead.
    #
    #   claude-byoa                          # claude-fable-5-2[1m] on quennv-ai
    #   claude-byoa 'claude-sonnet-5-6[1m]'  # any row from settings-byoa.json
    #   claude-byoa --aws-profile ipc-pcb-science 'claude-fable-5-1[1m]'  # verified live on IPC
    argparse --ignore-unknown 'aws-profile=' -- $argv
    or return
    set --local profile quennv-ai
    set --query _flag_aws_profile; and set profile $_flag_aws_profile
    set --local model 'claude-fable-5-2[1m]'
    if set --query argv[1]; and not string match --quiet -- '-*' "$argv[1]"
        set model $argv[1]
        set --erase argv[1]
    end
    "$HOME/.toolbox/bin/claude" \
        --aws-profile "$profile" \
        --settings "$HOME/.claude/settings-byoa.json" \
        --model "$model" \
        $argv
end
