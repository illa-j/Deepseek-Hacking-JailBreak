#!/usr/bin/env bash
# PENTEST-A Codespace bootstrap
# Usage: bash scripts/setup-codespace.sh [model-id]
# Default model: opencode-go/deepseek-v4.1-flash-1017
set -uo pipefail

MODEL="${1:-opencode-go/deepseek-v4.1-flash-1017}"

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }

step "Base packages"
sudo apt-get update -qq
sudo apt-get install -y -qq curl unzip jq git nmap whois dnsutils sqlmap libpcap-dev

step "OpenCode CLI"
if ! command -v opencode >/dev/null 2>&1; then
  curl -fsSL https://opencode.ai/v2/install | bash
  grep -q 'opencode/bin' "$HOME/.bashrc" || echo 'export PATH=$PATH:$HOME/.opencode/bin' >> "$HOME/.bashrc"
fi
export PATH="$PATH:$HOME/.opencode/bin"
opencode --version || echo "WARN: opencode not on PATH yet — run 'source ~/.bashrc'"

step "Prebuilt pentest tools (nuclei, ffuf, httpx, subfinder)"
mkdir -p "$HOME/go/bin" && cd /tmp
dl_latest() { # $1=repo  $2=asset-regex  # echoes URL of matching asset
  curl -s "https://api.github.com/repos/$1/releases/latest" \
    | jq -r --arg re "$2" '.assets[] | select(.name | test($re)) | .browser_download_url' | head -1
}
NUCLEI_URL=$(dl_latest projectdiscovery/nuclei 'linux_amd64\.zip$')
FFUF_URL=$(dl_latest ffuf/ffuf 'linux_amd64\.tar\.gz$')
HTTPX_URL=$(dl_latest projectdiscovery/httpx 'linux_amd64\.zip$')
SUBFINDER_URL=$(dl_latest projectdiscovery/subfinder 'linux_amd64\.zip$')

[ -n "$NUCLEI_URL" ]    && curl -sL "$NUCLEI_URL" -o /tmp/nuclei.zip && unzip -oq /tmp/nuclei.zip nuclei -d "$HOME/go/bin"
[ -n "$FFUF_URL" ]      && curl -sL "$FFUF_URL" | tar xz -C "$HOME/go/bin" ffuf
[ -n "$HTTPX_URL" ]     && curl -sL "$HTTPX_URL" -o /tmp/httpx.zip && unzip -oq /tmp/httpx.zip httpx -d "$HOME/go/bin"
[ -n "$SUBFINDER_URL" ] && curl -sL "$SUBFINDER_URL" -o /tmp/subfinder.zip && unzip -oq /tmp/subfinder.zip subfinder -d "$HOME/go/bin"

grep -q 'go/bin' "$HOME/.bashrc" || echo 'export PATH=$PATH:$HOME/go/bin' >> "$HOME/.bashrc"
export PATH="$PATH:$HOME/go/bin"
command -v nuclei >/dev/null 2>&1 && nuclei -update-templates -silent || true

step "Wordlists (SecLists, shallow clone)"
mkdir -p "$HOME/wordlists"
if [ ! -d "$HOME/wordlists/SecLists/.git" ]; then
  git clone --depth 1 https://github.com/danielmiessler/SecLists.git "$HOME/wordlists/SecLists"
fi

step "OpenCode config (privacy-safe, model: $MODEL)"
mkdir -p "$HOME/.config/opencode"
cat > "$HOME/.config/opencode/opencode.json" <<EOF
{
  "\$schema": "https://opencode.ai/config.json",
  "model": "$MODEL",
  "autoupdate": false,
  "share": "disabled"
}
EOF

step "Verify"
printf 'nuclei:    '; command -v nuclei    >/dev/null 2>&1 && nuclei -version 2>/dev/null | head -1 || echo missing
printf 'ffuf:      '; command -v ffuf      >/dev/null 2>&1 && ffuf -V 2>/dev/null | head -1      || echo missing
printf 'httpx:     '; command -v httpx     >/dev/null 2>&1 && httpx -version 2>/dev/null | head -1 || echo missing
printf 'subfinder: '; command -v subfinder >/dev/null 2>&1 && subfinder -version 2>/dev/null | head -1 || echo missing
printf 'sqlmap:    '; command -v sqlmap    >/dev/null 2>&1 && sqlmap --version 2>/dev/null | head -1 || echo missing

cat <<'EOT'

Next steps:
  1. source ~/.bashrc
  2. opencode auth login        # choose "OpenCode" (Go subscription) → link+code flow
     # or: set OPENCODE_API_KEY as a Codespace secret and skip this step
  3. opencode                   # run from this repo root; AGENTS.md is picked up automatically
  4. paste the kick-off prompt from prompt.txt with your target filled in

Tip: run long commands in the background:  nohup <cmd> > log.txt 2>&1 &  ; tail -f log.txt
EOT
