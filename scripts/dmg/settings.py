# dmgbuild settings for the Gauge installer window. The release workflow runs:
#   dmgbuild -s scripts/dmg/settings.py -D app=<path to Gauge.app> Gauge <output .dmg>
# from the repository root.
# The window is 640 x 400 points; background.png and background@2x.png (drawn by
# make-background.swift) are laid out around the icon positions below.
import os.path

app = defines["app"]  # noqa: F821 (dmgbuild provides `defines`)
app_name = os.path.basename(app)

format = "UDZO"
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}

# dmgbuild adds background@2x.png beside it as the Retina version.
background = "scripts/dmg/background.png"
# The height includes Finder's title bar (32 points on macOS 26, 28 on 14 and 15), so the
# 400-point background shows whole below it.
window_rect = ((200, 120), (640, 432))
default_view = "icon-view"
show_status_bar = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_tab_view = False
show_icon_preview = False

icon_size = 128
text_size = 13
label_pos = "bottom"
# Icon centres, in points from the window's top left. The arrow in the background runs
# between them at y 190.
icon_locations = {
    app_name: (160, 190),
    "Applications": (480, 190),
}
