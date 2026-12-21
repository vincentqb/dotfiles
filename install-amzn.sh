#!/bin/bash

git submodule sync
git submodule update --init --recursive

# Homebrew + everything in the Brewfile (formulae, cargo, uv tools)
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
brew update
brew bundle

# Neovim plugins via lazy.nvim
nvim --headless "+Lazy! sync" +qa

# Cargo + zenith (not packaged in brew with nvidia feature)
curl https://sh.rustup.rs -sSf | sh -s -- -y
~/.cargo/bin/cargo install --features nvidia --git https://github.com/bvaisvil/zenith.git
~/.cargo/bin/cargo install-update -a

toolbox install codex
toolbox install claude-code --channel head

# Start assistant with /claudeclaw:start
claude plugin marketplace add moazbuilds/claudeclaw
claude plugin install claudeclaw

toolbox install kiro-cli --force
toolbox install aim
aim mcp install quicksight-mcp
claude mcp add --scope user quicksight-mcp /local/home/quennv/.aim/mcp-servers/quicksight-mcp

toolbox install AndesCli
aim mcp install andes-mcp

toolbox install arcc-cli
aim mcp install arcc-mcp

aim agents install ChorusAIM
aim mcp install bunsho-mcp

aim skills install AmazonSharePointMCP
aim mcp install amazon-sharepoint-mcp
aim install amazon-sharepoint-mcp

# aim agents install InventoryTransferServiceAgentAIM
# aim plugins install InventoryTransferServiceAgentAIM
# aim agents install StoreGenAICapabilities
# aim skills install StoreGenAICapabilities
# aim plugins install StoreGenAICapabilities-1.0
# aim agents install IRRGenAICapabilities
# aim skills install IRRGenAICapabilities

aim agents install OptimusPrimeKiro
aim skills install OptimusPrimeKiro

aim mcp install software-builder-insights-prod-mcp

aim mcp start-server flywheel-mcp

aim agents install AIChampionKit
aim mcp install enterprise-asana-mcp

aim skills install Unveil

# Zulip (zulipchat-mcp from PyPI, run through uvx). Needs ~/.zuliprc: Zulip
# Settings > Personal > Account & privacy > API key > download zuliprc. Kiro reads
# it from default/kiro/settings/mcp.json; Codex and Claude keep theirs outside the
# repo, so they are registered here.
codex mcp add zulipchat -- uvx zulipchat-mcp --zulip-config-file ~/.zuliprc
claude mcp add --scope user zulipchat -- uvx zulipchat-mcp --zulip-config-file ~/.zuliprc

# Lean Beam (lean-beam-mcp ships in the Lean toolchain). One server serves only its own
# toolchain's projects, so elan resolves it from the directory the client starts in, as
# its lean and lake proxies do. Kiro reads it from default/kiro/settings/mcp.json.
codex mcp add lean-beam -- sh -c 'exec "$(elan which lean-beam-mcp)"'
claude mcp add --scope user lean-beam -- sh -c 'exec "$(elan which lean-beam-mcp)"'

# toolbox registry add s3://buildertoolbox-registry-grasp-tools-us-west-2/tools.json
# toolbox install grasp-mcp
# grasp-mcp config initialize
# grasp-mcp login

aim agents update
aim mcp update
aim skills update

# CAO
# eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
# brew install tmux uv python@3.13
# uv tool install --upgrade \
#   --python /home/linuxbrew/.linuxbrew/bin/python3.13 \
#   git+https://github.com/awslabs/cli-agent-orchestrator.git@main
# cao install code_supervisor

sudo yum -y install git-daemon

sudo dnf install -y krb5-workstation
sudo sed -i '/\[libdefaults\]/a\    default_realm = ANT.AMAZON.COM' /etc/krb5.conf
