"""pull: write Studio script sources back into the repo (task 021).

In Studio, return the sources wrapped like this (padding forces the tool result into a file):

    local out = {}
    for path, inst in { ["src/shared/MeshForge.luau"] = game.ReplicatedStorage.Nimbara.MeshForge } do
        table.insert(out, "<<<FILE " .. path .. ">>>\\n" .. inst.Source .. "\\n<<<END>>>")
    end
    return table.concat(out, "\\n") .. string.rep(" ", 50000)

then:  python tools/studio/pull.py <tool-result file> [--dry]
Each file is written with LF line endings (git converts on commit). Prints what changed.
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def text_of(path):
    raw = open(path, encoding="utf-8", errors="replace").read()
    try:
        d = json.loads(raw)
        if isinstance(d, list):
            return "".join(i.get("text", "") for i in d if isinstance(i, dict))
        if isinstance(d, str):
            return d
    except Exception:
        pass
    return raw


def main():
    src = sys.argv[1]
    dry = "--dry" in sys.argv
    t = text_of(src)
    n = 0
    for m in re.finditer(r"<<<FILE (.+?)>>>\n(.*?)\n<<<END>>>", t, re.S):
        rel, body = m.group(1).strip(), m.group(2)
        dest = os.path.join(ROOT, rel)
        old = open(dest, encoding="utf-8").read().replace("\r\n", "\n") if os.path.exists(dest) else None
        if old == body:
            print("same     ", rel, len(body))
            continue
        n += 1
        print("changed  " if old is not None else "new      ", rel, len(old or ""), "->", len(body))
        if not dry:
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            with open(dest, "w", encoding="utf-8", newline="\n") as f:
                f.write(body)
    print(n, "file(s) written" if not dry else "file(s) would change")


if __name__ == "__main__":
    main()
