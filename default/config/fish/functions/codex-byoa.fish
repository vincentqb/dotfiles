function codex-byoa --description 'Codex on GPT-6.3 Astra through the BYOA Bedrock rail (billed to the quennv-ai personal account unless --aws-profile names another)'
    # Why a wrapper and not just `codex --profile byoa`: the profile file's
    # `model_provider = "amazon-bedrock-runtime"` does NOT survive config
    # layering — bare `--profile byoa` still routed to Mantle and died with the
    # misleading 404 "The model 'us.openai.gpt-6-sol' does not exist" from
    # bedrock-mantle.us-east-2 (observed 2026-09-24; same trap class as the
    # astra.config.toml region trap). A `-c` override outranks every layer, and
    # with it the profile's provider table (region us-east-1, credentials from
    # `codex amzn credential-process --aws-profile NAME`) applies correctly.
    #
    # ACCOUNT (default since 2026-12-22): aws profile `quennv-ai`, my personal
    # Isengard account (setup and state in my internal notes, 2026/awsaccount),
    # passed as a `-c` override of the credential_export args.
    # `--aws-profile NAME` picks another, e.g. `ipc-pcb-science`, the team
    # account this rail rode from 2026-09-24 (verified live there: GPT-6
    # sol, luna and astra, 6.1 sol and terra). ⚠ Every turn bills the account,
    # not the builder subscription.
    #
    # MODEL (default since 2026-12-22): global.openai.gpt-6.3-astra, GPT-6.3
    # Astra (on Bedrock since 2026-12-11), verified live on quennv-ai through
    # both its global. and us. profiles. On the builder subscription, plain
    # `codex` gets 429 on GPT-6.3 Astra through Mantle and Runtime alike (on
    # 2026-12-21 and 2026-12-22). GPT-6 Astra gets an explicit-deny 401
    # there, but GPT-6.2 Astra (plain codex's default since 2026-12-22), 6.2
    # Sol and 6.1 Sol answer. `-m` picks another model: it outranks the
    # `-c model=` default.
    #
    # ⚠ /model CANNOT REACH THIS RAIL FROM A PLAIN CODEX SESSION (observed
    # 2026-09-24): /model switches only the model id — provider, AWS account
    # and region stay whatever the session started with. Start the session
    # through this wrapper; inside it, /model between openai ids is fine.
    #
    # ../tests/test_codex_byoa.fish checks the argv this builds, and that
    # byoa.config.toml names the same default account and model.
    #
    #   codex-byoa                                  # GPT-6.3 Astra on quennv-ai
    #   codex-byoa -m global.openai.gpt-6.2-astra
    #   codex-byoa exec 'summarize this repo'
    #   codex-byoa --aws-profile ipc-pcb-science -m us.openai.gpt-6.1-terra
    argparse --ignore-unknown 'aws-profile=' -- $argv
    or return
    set --local profile quennv-ai
    set --query _flag_aws_profile; and set profile $_flag_aws_profile
    # The name lands inside a TOML array below: refuse anything that could end it.
    if not string match --quiet --regex '^[A-Za-z0-9._-]+$' -- $profile
        echo "codex-byoa: not an AWS profile name: $profile" >&2
        return 2
    end
    "$HOME/.toolbox/bin/codex" \
        --profile byoa \
        -c 'model_provider="amazon-bedrock-runtime"' \
        -c "model_providers.amazon-bedrock-runtime.aws.credential_export.args=[\"amzn\",\"credential-process\",\"--aws-profile\",\"$profile\"]" \
        -c 'model="global.openai.gpt-6.3-astra"' \
        $argv
end
