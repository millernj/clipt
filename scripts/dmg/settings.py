# dmgbuild settings for the clipt release DMG. scripts/release.sh passes:
#   -D app=<path to clipt.app>  -D icon=<path to the volume's .icns>
#   -D background=<path to scripts/dmg/background.tiff>
# The window size and icon positions must match scripts/dmg/make-background.swift.
import os.path

app = defines["app"]  # noqa: F821 (dmgbuild provides `defines`)

format = "UDZO"
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = defines.get("icon")  # noqa: F821

background = defines["background"]  # noqa: F821
# The height adds the title bar to the background's 400.
window_rect = ((200, 120), (640, 432))
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
default_view = "icon-view"

icon_size = 128
text_size = 13
arrange_by = None
icon_locations = {
    os.path.basename(app): (170, 190),
    "Applications": (470, 190),
}
