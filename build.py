from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "Libraries" / "GUI"
OUTPUT = ROOT / "dist" / "GUI.rbxmx"

counter = 0


def create_item(parent, class_name, name, source=None):
    global counter
    counter += 1

    item = ET.SubElement(parent, "Item", {
        "class": class_name,
        "referent": f"RBX{counter}"
    })

    properties = ET.SubElement(item, "Properties")

    ET.SubElement(
        properties, "string", name="Name"
    ).text = name

    if source is not None:
        ET.SubElement(
            properties, "ProtectedString", name="Source"
        ).text = source

    return item


def import_directory(directory, parent):
    for path in sorted(directory.iterdir()):
        if path.is_dir():
            folder = create_item(
                parent, "Folder", path.name
            )
            import_directory(path, folder)

        elif path.suffix == ".lua" and path.name != "init.lua":
            create_item(
                parent,
                "ModuleScript",
                path.stem,
                path.read_text(encoding="utf-8-sig")
            )


assert SOURCE.is_dir(), "GUI directory not found"

root = ET.Element("roblox", version="4")

gui = create_item(
    root,
    "ModuleScript",
    "GUI",
    (SOURCE / "init.lua").read_text(encoding="utf-8-sig")
)

import_directory(SOURCE, gui)

OUTPUT.parent.mkdir(parents=True, exist_ok=True)

ET.indent(root, space="    ")
ET.ElementTree(root).write(
    OUTPUT,
    encoding="utf-8",
    xml_declaration=True
)

print(f"Build successful: {OUTPUT}")
print(f"Generated {counter} instances")
