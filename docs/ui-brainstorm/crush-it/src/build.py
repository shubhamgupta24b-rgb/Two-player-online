"""Inline the font, sound, art and game code into one page: ../crush-it.html"""
import base64, pathlib
here = pathlib.Path(__file__).parent
page = (here / 'page.html').read_text()
for mark, name in {'@@AUDIO@@': 'audio.js', '@@FOOD@@': 'food.js', '@@PROPS@@': 'props.js', '@@JS@@': 'game.js'}.items():
    page = page.replace(mark, (here / name).read_text())
page = page.replace('@@FONT@@', base64.b64encode((here / 'BarlowCondensed-Bold.ttf').read_bytes()).decode())
(here.parent / 'crush-it.html').write_text(page)
