Clone the repositories
```
git clone --recurse-submodules --remote-submodules --jobs 8 https://github.com/vincentqb/dotfiles ~/dotfiles
git submodule sync
git submodule update --init --recursive --remote
```
Run install scripts corresponding the environment
```
# ~/dotfiles/install-macos.sh
# ~/dotfiles/install-amzn.sh
# ~/dotfiles/install-ubuntu.sh
```
Install dotfiles
```
dot.py link default
dot.py link tmux3
 GITHUB=github_token OVERLEAF=overleaf_token dot.py link netrc
 ZULIP=zulip_api_key dot.py link zulip
```
The space prefix tells shell to forget command from history. Templates render
to `*.rendered` files, which are gitignored and get linked into `~`. Link `tmux1`
instead of `tmux3` where tmux predates 1.9.

Install the fish plugins listed in the linked `fish_plugins`
```
~/dotfiles/install-fish.fish
```

Ready the machine for `claude-byoa` and `codex-byoa`, from any shell, `ACCOUNT` being the AWS
account behind their profile
```
~/dotfiles/install-byoa.fish ACCOUNT
```
