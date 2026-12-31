#!/usr/bin/env python3
"""Run with sudo. Adds a hidden-by-default keyboard button to every SDDM theme."""
import configparser, os, pathlib, shutil, time
conf = pathlib.Path("/etc/sddm.conf")
stamp = time.strftime("%Y%m%d-%H%M%S")
home = pathlib.Path(os.path.expanduser("~" + os.environ.get("SUDO_USER", "")))

TOGGLE = '''import QtQuick
import QtQuick.VirtualKeyboard

Item {
    id: box
    property bool shown: false
    InputPanel {
        visible: box.shown
        width: parent.width * 0.7
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
    }
    Rectangle {
        width: 48; height: 36; radius: 10
        color: "#99000000"; border.color: "#55ffffff"
        anchors { left: parent.left; top: parent.top; margins: 20 }
        Text { anchors.centerIn: parent; text: "\\u2328"; color: "white"; font.pixelSize: 22 }
        MouseArea { anchors.fill: parent; onClicked: box.shown = !box.shown }
    }
}
'''


LOADER = '    Loader { anchors.fill: parent; z: 999; source: "KeyboardToggle.qml" }\n'
for root in (pathlib.Path("/usr/share/sddm/themes"), home / "qylock/themes"):
    for main in sorted(root.glob("*/Main.qml")):
        qml = main.read_text(encoding="utf-8", errors="surrogateescape")
        if "InputPanel" in qml:
            print("has its own keyboard, skipped:", main.parent.name)
            continue
        toggle = main.parent / "KeyboardToggle.qml"
        toggle.write_text(TOGGLE, encoding="utf-8")
        owner = main.stat()
        os.chown(toggle, owner.st_uid, owner.st_gid)
        if "KeyboardToggle.qml" not in qml:
            shutil.copy2(main, f"{main}.bak-{stamp}")
            end = qml.rstrip().rfind("}")
            main.write_text(qml[:end] + LOADER + "}\n", encoding="utf-8", errors="surrogateescape")
        print("ready:", main.parent)

c = configparser.ConfigParser(interpolation=None, strict=False)
c.optionxform = str
if conf.exists():
    shutil.copy2(conf, f"{conf}.bak-{stamp}")
    c.read(conf)
if not c.has_section("General"):
    c.add_section("General")
c.set("General", "InputMethod", "qtvirtualkeyboard")
with conf.open("w") as f:
    c.write(f, space_around_delimiters=False)
print("Done.")
