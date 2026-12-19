"""Check public DNS availability of reviewed aliases, without editing the provider."""
import ipaddress
import json
from pathlib import Path
import sys
import urllib.parse
import urllib.request


def resolves(name):
    query = urllib.parse.urlencode({"name": name, "type": "A"})
    for endpoint in ("https://dns.google/resolve?", "https://dns.alidns.com/resolve?"):
        try:
            with urllib.request.urlopen(endpoint + query, timeout=8) as response:
                result = json.load(response)
            if result.get("Status") == 0 and any(
                item.get("type") == 1 and ipaddress.IPv4Address(item["data"]).is_global
                for item in result.get("Answer", [])
            ):
                return True
        except (OSError, ValueError, KeyError, TypeError):
            continue
    return False


if __name__ == "__main__":
    data = Path(__file__).resolve().parents[1].joinpath("apple-cdn.txt").read_text("utf-8")
    aliases = [group.splitlines()[0] for group in data.split("# alias\n")[1:]]
    if not aliases:
        sys.exit("No CDN aliases found")
    failures = []
    for alias in aliases:
        ok = resolves(alias)
        print("OK" if ok else "CHECK", alias, flush=True)
        if not ok:
            failures.append(alias)
    if failures:
        sys.exit("No public IPv4 result from either resolver. Check manually before changing aliases.")
