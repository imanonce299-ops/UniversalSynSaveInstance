"""Check that every downloaded executable dependency uses the reviewed owned copy."""
import json
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
source = (root / "saveinstance.luau").read_text(encoding="utf-8")
lock = json.loads((root / "dependencies.lock.json").read_text(encoding="utf-8"))
expected = set()
for entry in lock["reviewedFiles"]:
    assert re.fullmatch(r"[0-9a-f]{40}", entry["commit"])
    assert re.fullmatch(r"[0-9a-f]{40}", entry["blob"])
    url = f'https://raw.githubusercontent.com/{lock["owner"]}/{entry["repository"]}/{entry["commit"]}/{entry["path"]}'
    assert source.count('"' + url + '"') == 1, entry["path"]
    expected.add(url)

# Inspect the actual loadstring(HttpGet(...)) call sites, excluding the usage
# example in the API documentation comment. JSON API dumps are data, not code.
executable = re.sub(r"--\[(=*)\[.*?\]\1\]", "", source, flags=re.S)
downloads = re.findall(r'loadstring\(\s*game:HttpGet\(\s*"([^"]+)"', executable)
assert set(downloads) == expected, downloads
assert len(downloads) == 3
assert "UniversalMethodFinder" not in executable
for path in ("saveinstance.lua", "README.md"):
    loader = (root / path).read_text(encoding="utf-8")
    assert re.search(r'RepoURL = "https://raw\.githubusercontent\.com/imanonce299-ops/UniversalSynSaveInstance/[0-9a-f]{40}/"', loader), path
print("3 executable dependency downloads use reviewed commits in owned repositories")
