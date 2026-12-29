"""Inline the font, sound and game code into one self-contained page: ../battleship.html"""
import base64, pathlib
here = pathlib.Path(__file__).parent
page = (here / 'page.html').read_text()
for mark, text in {
    '@@FONT@@': base64.b64encode((here / 'BarlowCondensed-Bold.ttf').read_bytes()).decode(),
    '@@AUDIO@@': (here / 'audio.js').read_text(),
    '@@JS@@': (here / 'game.js').read_text(),
}.items():
    page = page.replace(mark, text)
(here.parent / 'battleship.html').write_text(page)
