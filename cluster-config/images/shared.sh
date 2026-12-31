#!/usr/bin/env bash
set -euo pipefail

next_daily_tag() {
  local image_name="$1"
  local date_tag="$2"
  local namespace="${image_name%%/*}"
  local repository="${image_name#*/}"

  if [[ "${namespace}" == "${image_name}" || "${repository}" == */* ]]; then
    SetError "Expected a Docker Hub image name in namespace/repository format: '${image_name}'."
    return 1
  fi

  python3 - "${namespace}" "${repository}" "${date_tag}" <<'PY'
import json
import re
import sys
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, quote
from urllib.request import Request, urlopen

namespace, repository, date_tag = sys.argv[1:]
url = (
    "https://hub.docker.com/v2/namespaces/"
    f"{quote(namespace, safe='')}/repositories/{quote(repository, safe='')}/tags"
)
query = urlencode({"page_size": 100, "name": f"{date_tag}."})
url = f"{url}?{query}"
tag_pattern = re.compile(rf"^{re.escape(date_tag)}\.(\d+)$")
serials = []

try:
    while url:
        request = Request(url, headers={"User-Agent": "actions-runner-image-build"})
        with urlopen(request, timeout=30) as response:
            page = json.load(response)
        if not isinstance(page, dict) or not isinstance(page.get("results"), list):
            raise ValueError("Docker Hub returned an unexpected tags response")
        for result in page["results"]:
            match = tag_pattern.fullmatch(result.get("name", ""))
            if match:
                serials.append(int(match.group(1)))
        url = page.get("next")
except (HTTPError, URLError, TimeoutError, json.JSONDecodeError, ValueError) as error:
    print(f"Could not list Docker Hub tags: {error}", file=sys.stderr)
    sys.exit(1)

print(f"{date_tag}.{max(serials, default=0) + 1:02d}")
PY
}
