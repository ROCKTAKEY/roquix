"""Convert Tabler's SVG sources to React element descriptions for OG."""
import json
from pathlib import Path
import re
from xml.etree import ElementTree


def attribute(name):
    if name == "class":
        return "className"
    return re.sub(r"-([a-z])", lambda m: m[1].upper(), name)


def element(node):
    return [node.tag.split("}")[-1],
            {attribute(k): v for k, v in node.items()},
            [element(child) for child in node]]


icons = {}
for svg in sorted(Path("assets/tabler/icons").glob("*.svg")):
    name = re.sub(r"(?:^|-)(\w)", lambda m: m[1].upper(), svg.stem)
    icon = element(ElementTree.parse(svg).getroot())
    icon[1].update(xmlns="http://www.w3.org/2000/svg", width="$size",
                   height="$size", stroke="$color", strokeWidth="$stroke")
    icons["Icon" + name] = icon
Path("assets/tabler.json").write_text(json.dumps(icons))
