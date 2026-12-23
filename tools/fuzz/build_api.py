"""Write tools/fuzz/api.lua: what the client's own documentation says about events and secret values.

Usage: python3 tools/fuzz/build_api.py <Blizzard_APIDocumentationGenerated folder>
       (branch `forever` of Gethe/wow-ui-source, see AGENTS.md, Verification)

`events`: event -> its payload, one letter per value (s text, n number, b switch, g GUID, u unit,
t table, ? anything else), a capital letter for a value the game may hide (a secret value).
`secret`: function -> its returns, `1` for one the game may hide, `0` for one it never hides.
Only events and functions the addons name are kept. A function outside a namespace has no dot.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KIND = {"cstring": "s", "string": "s", "textureKit": "s", "number": "n", "luaIndex": "n", "time_t": "n", "BigUInteger": "n",
        "bool": "b", "WOWGUID": "g", "UnitToken": "u", "UnitTokenVariant": "u", "UnitTokenRestrictedForAddOns": "u",
        "UnitTokenNamePlate": "u"}
MAYBE = re.compile(r"\bSecret(?:Payloads|Returns|In\w+|When\w+) = true")


def values(block, name, hidden):
    m = re.search(r"\n\t\t\t%s =\s*\n\t\t\t\{\n(.*?)\n\t\t\t\}" % name, block, re.S)
    out = []
    for line in (m.group(1).splitlines() if m else []):
        kind = re.search(r'Type = "(\w+)"', line)
        if kind:
            out.append((KIND.get(kind.group(1), "n" if kind.group(1).endswith("ID") else "?"),
                        (hidden or "SecretValue = true" in line) and "NeverSecret = true" not in line))
    return out


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    ours = ""
    for d in sorted(os.listdir(ROOT)):
        if d.startswith("Gulli-"):
            for folder, _, files in os.walk(os.path.join(ROOT, d)):
                for f in sorted(files):
                    if f.endswith(".lua") and not f.startswith("Data"):
                        ours += open(os.path.join(folder, f), encoding="utf-8").read()
    named = set(re.findall(r"[A-Za-z_]\w+", ours))
    events, secret = {}, {}
    for f in sorted(os.listdir(sys.argv[1])):
        if not f.endswith(".lua"):
            continue
        text = open(os.path.join(sys.argv[1], f), encoding="utf-8", errors="replace").read()
        m = re.search(r'^\tNamespace = "([^"]+)"', text, re.M)
        space = m.group(1) + "." if m else ""
        if re.search(r'^\tType = "ScriptObject"', text, re.M):
            continue
        for block in re.findall(r"\n\t\t\{\n(.*?)\n\t\t\}", text, re.S):
            block = "\n" + block
            hidden = bool(MAYBE.search(block))
            e = re.search(r'LiteralName = "(\w+)"', block)
            if e and e.group(1) in named:
                events[e.group(1)] = "".join(k.upper() if s and k != "?" else k for k, s in values(block, "Payload", hidden))
            n = re.search(r'\n\t\t\tName = "(\w+)"', block)
            if n and 'Type = "Function"' in block and n.group(1) in named:
                back = values(block, "Returns", hidden)
                if any(s and k in "snbg" for k, s in back):
                    secret[space + n.group(1)] = "".join("1" if s and k in "snbg" else "0" for k, s in back)
    if len(events) < 100 or len(secret) < 20:
        sys.exit("only %d events and %d functions found: wrong folder?" % (len(events), len(secret)))
    with open(os.path.join(ROOT, "tools", "fuzz", "api.lua"), "w", encoding="utf-8") as out:
        out.write("-- Written by tools/fuzz/build_api.py from the client's API documentation; never edit it by hand.\n")
        for name, table in (("events", events), ("secret", secret)):
            out.write(("return {\n" if name == "events" else "") + name + " = {\n")
            for key in sorted(table):
                out.write('    ["%s"] = "%s",\n' % (key, table[key]))
            out.write("},\n")
        out.write("}\n")
    print("%d events, %d functions" % (len(events), len(secret)))


if __name__ == "__main__":
    main()
