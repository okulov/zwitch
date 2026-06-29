# dmgbuild settings — оформленное окно DMG (фон + раскладка иконок).
# Пишет layout напрямую в .DS_Store, без Finder/AppleScript (значит, без TCC-промптов).
# Вызывается: dmgbuild -s scripts/dmg-settings.py -D app=build/Zwitch.app -D bg=Resources/dmg-bg.png "Zwitch" build/Zwitch.dmg
import os.path

app = defines.get('app', 'build/Zwitch.app')
appname = os.path.basename(app)

format = defines.get('format', 'UDZO')
files = [app]
symlinks = {'Applications': '/Applications'}

# окно 600×400 pt; иконки: Zwitch слева, Applications справа (совпадает со стрелкой в фоне)
window_rect = ((220, 140), (600, 400))
default_view = 'icon-view'
icon_size = 128
text_size = 13
icon_locations = {
    appname: (150, 190),
    'Applications': (450, 190),
}

background = defines.get('bg', 'Resources/dmg-bg.png')

# чистое окно: без тулбара/сайдбара/статус-бара
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
label_pos = 'bottom'
