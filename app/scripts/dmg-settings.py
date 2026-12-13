# dmgbuild settings - styled DMG window (background + icon layout).
# Writes the layout directly into .DS_Store, without Finder/AppleScript (so no TCC prompts).
# Invoked as: dmgbuild -s scripts/dmg-settings.py -D app=build/Zwitch.app -D bg=Resources/dmg-bg.png "Zwitch" build/Zwitch.dmg
import os.path

app = defines.get('app', 'build/Zwitch.app')
appname = os.path.basename(app)

format = defines.get('format', 'UDZO')
files = [app]
symlinks = {'Applications': '/Applications'}

# window 600×400 pt; icons: Zwitch on the left, Applications on the right (matches the arrow in the background)
window_rect = ((220, 140), (600, 400))
default_view = 'icon-view'
icon_size = 128
text_size = 13
icon_locations = {
    appname: (150, 190),
    'Applications': (450, 190),
}

background = defines.get('bg', 'Resources/dmg-bg.png')

# clean window: no toolbar/sidebar/status bar
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
label_pos = 'bottom'
