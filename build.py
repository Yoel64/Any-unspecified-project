# packs src/ into KineticAnimator.rbxmx (drop it in your studio Plugins folder)
import os
from xml.sax.saxutils import escape

SRC = os.path.join(os.path.dirname(__file__), "src")
OUT = os.path.join(os.path.dirname(__file__), "KineticAnimator.rbxmx")
ref = 0

def cdata(text):
    return "<![CDATA[" + text.replace("]]>", "]]]]><![CDATA[>") + "]]>"

def item(cls, name, source, children=""):
    global ref
    ref += 1
    return (f'<Item class="{cls}" referent="RBX{ref}"><Properties>'
            f'<string name="Name">{escape(name)}</string>'
            f'<ProtectedString name="Source">{cdata(source)}</ProtectedString>'
            f'</Properties>{children}</Item>')

def read(name):
    with open(os.path.join(SRC, name), encoding="utf-8") as f:
        return f.read()

modules = "".join(
    item("ModuleScript", f[:-5], read(f))
    for f in sorted(os.listdir(SRC))
    if f.endswith(".luau") and not f.startswith("init.")
)
main = item("Script", "KineticAnimator", read("init.server.luau"), modules)
xml = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
       'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
       'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
       + main + "</roblox>")
with open(OUT, "w", encoding="utf-8") as f:
    f.write(xml)
print("built", OUT)
