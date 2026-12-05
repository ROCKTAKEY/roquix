"""Generate TypeScript 4's localized diagnostics from the LCX translations."""
import json
from pathlib import Path
from xml.etree import ElementTree

for source in Path("src/loc/lcl").rglob("*.lcl"):
    root = ElementTree.parse(source).getroot()
    locale = root.attrib["TgtCul"].lower()
    if locale not in ("zh-cn", "zh-tw", "pt-br"):
        locale = locale.split("-")[0]
    messages = {}
    for item in root.findall("Item/Item/Item"):
        text = item.findtext("Str/Tgt/Val", default=item.findtext("Str/Val"))
        messages[item.attrib["ItemId"].removeprefix(";")] = text.replace("]5D;", "]", 1)
    target = Path("lib") / locale / "diagnosticMessages.generated.json"
    target.parent.mkdir(exist_ok=True)
    target.write_text(json.dumps(messages, ensure_ascii=False))
