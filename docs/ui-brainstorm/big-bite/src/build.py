"""Build both games from the same code: ../big-bite.html (food) and ../block-party.html (cubes)."""
import base64, pathlib
here = pathlib.Path(__file__).parent
read = lambda name: (here / name).read_text()
font = base64.b64encode((here / 'BarlowCondensed-Bold.ttf').read_bytes()).decode()
for slug, name, title, skins in [
    ('big-bite', 'Big Bite', 'Big<br>Bite', 'food.js'),
    ('block-party', 'Block Party', 'Block<br>Party', 'cubes.js'),
]:
    page = read('page.html')
    for mark, text in {
        '@@AUDIO@@': read('audio.js'), '@@SKINS@@': read(skins), '@@JS@@': read('game.js'),
        '@@ID@@': slug, '@@NAME@@': name, '@@TITLE@@': title, '@@FONT@@': font,
    }.items():
        page = page.replace(mark, text)
    (here.parent / f'{slug}.html').write_text(page)
