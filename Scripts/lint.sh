#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
cd "${ROOT}"

swift format lint --recursive Sources App Scheduler Tests AppTests AppUITests
swift build -Xswiftc -warnings-as-errors

if rg -n --hidden --glob '!Package.resolved' --glob '!.git/**' \
  '(sk-[A-Za-z0-9_-]{20,}|OPENAI_API_KEY\s*=\s*[^$<{]|BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY)' .; then
  echo "Potential secret found in the repository." >&2
  exit 1
fi

if find . -path './.git' -prune -o -type f \( -iname '*cv*.pdf' -o -iname '*resume*.pdf' -o -iname '*zeugnis*.pdf' \) -print | grep -q .; then
  echo "Personal-looking PDF fixture found. Only synthetic fixtures are allowed." >&2
  exit 1
fi

echo "Lint, warnings, and repository privacy checks passed."

