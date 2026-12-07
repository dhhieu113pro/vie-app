"""No real documents, credentials, accounts, or published build artifacts."""
import re
import json
import shlex
import subprocess as sp
import time
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

PKG = 'com.dhhieu113pro.vie_app'
TITLE = 'Vie Offline Acceptance'
DISPLAY_TITLE = 'vie-acceptance'
ROOT = Path.cwd()


def adb(*args, check=True):
    p = sp.run(['adb', *args], text=True, stdout=sp.PIPE, stderr=sp.STDOUT, timeout=35)
    if check and p.returncode:
        raise RuntimeError(f'adb {args!r}: {p.stdout}')
    return p.stdout


def shell(*args, **kw):
    return adb('shell', *args, **kw)


def until(f, description, timeout=30, step=1):
    stop = time.monotonic() + timeout
    while time.monotonic() < stop:
        value = f()
        # ElementTree leaf elements are falsey despite matching a selector.
        if value is not None and value is not False:
            return value
        time.sleep(step)
    raise AssertionError(f'Timed out: {description}')


def tree():
    shell("rm", "-f", "/sdcard/vie-smoke.xml", check=False)
    shell('uiautomator', 'dump', '/sdcard/vie-smoke.xml', check=False)
    xml = shell('cat', '/sdcard/vie-smoke.xml', check=False)
    try:
        return list(ET.fromstring(xml).iter('node'))
    except ET.ParseError:
        return []


def attrs(n):
    return tuple((n.get(k) or '').strip() for k in ('text', 'content-desc', 'resource-id'))


def find(pattern, nodes=None):
    pattern = re.compile(pattern, re.I)
    return next((n for n in (tree() if nodes is None else nodes)
                 if any(pattern.search(a) for a in attrs(n))), None)


def tap_node(n):
    bounds = list(map(int, re.findall(r'\d+', n.attrib['bounds'])))
    x1, y1, x2, y2 = bounds
    shell('input', 'tap', str((x1 + x2) // 2), str((y1 + y2) // 2))


def tap(pattern, timeout=30):
    tap_node(until(lambda: find(pattern), pattern, timeout))


def activity_dump():
    return shell('dumpsys', 'activity', 'activities')


def in_app():
    return any(PKG in l for l in activity_dump().splitlines()
               if 'mResumedActivity' in l or 'topResumedActivity' in l)


def media():
    return shell('dumpsys', 'media_session')


def playing():
    s = media()
    # The entire emulator is isolated and we assert this unique test title and state.
    if not any(title.casefold() in s.casefold() for title in (TITLE, DISPLAY_TITLE)) or PKG not in s:
        return None
    return re.search(r'state=(?:3|PLAYING\(3\)), position=(\d+)', s)


def make_epub(path):
    with zipfile.ZipFile(path, 'w') as z:
        z.writestr('mimetype', 'application/epub+zip')
        z.writestr('META-INF/container.xml', '''<?xml version="1.0"?>
          <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
            <rootfiles><rootfile full-path="EPUB/book.opf" media-type="application/oebps-package+xml"/></rootfiles>
          </container>''')
        z.writestr('EPUB/book.opf', f'''<?xml version="1.0"?>
          <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">
            <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
              <dc:identifier id="id">urn:vie:offline-smoke</dc:identifier><dc:title>{TITLE}</dc:title>
              <dc:language>en</dc:language><meta property="dcterms:modified">2026-12-05T00:00:00Z</meta>
            </metadata>
            <manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
              <item id="a" href="a.xhtml" media-type="application/xhtml+xml"/>
              <item id="b" href="b.xhtml" media-type="application/xhtml+xml"/></manifest>
            <spine><itemref idref="a"/><itemref idref="b"/></spine>
          </package>''')
        z.writestr('EPUB/nav.xhtml', '''<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>Contents</title></head><body>
          <nav epub:type="toc"><ol><li><a href="a.xhtml">Chapter 1</a></li><li><a href="b.xhtml">Chapter 2</a></li></ol></nav></body></html>''')
        lines = [
            'A tiny lighthouse watches over the quiet harbor. The tide is low, and the lamps are warm.',
            'The second chapter begins beside a broad river. A boat moves gently through the morning fog. The captain hears a gull and rings the brass bell. A friend waits on the other shore to greet the passengers.',
        ]
        for i, (name, line) in enumerate(zip(('a', 'b'), lines), 1):
            body = (f'<p>{line}</p>' * (3 if i == 1 else 16))
            z.writestr(f'EPUB/{name}.xhtml', f'<html xmlns="http://www.w3.org/1999/xhtml"><head><title>Chapter {i}</title></head><body><h1>Chapter {i}</h1>{body}</body></html>')


def setup_engine():
    # The default emulator viewport showed only the first engine card.
    for _ in range(3):
        if find(r'^kokoro(?:\b|\s)') is not None:
            break
        shell('input', 'swipe', '540', '1550', '540', '750', '320')
    tap(r'^kokoro(?:\b|\s)')
    tap(r'^download and continue$')
    for _ in range(3):
        tap(r'^next$', 120)

    def installed():
        n = tree()
        if find(r'^download paused|^resume download$', n) is not None:
            raise AssertionError('In-app Kokoro download failed')
        return find(r'^let[’\x27]s get started$', n) if find(r'engine installed', n) is not None else None

    print('Waiting for verified Kokoro engine', flush=True)
    tap_node(until(installed, 'engine installed and tour completed', 600, 4))
    until(lambda: find('Add document|Edit document|Pause'), 'app opens after onboarding', 60)
    if find('Edit document') is not None:
        shell('input', 'keyevent', 'KEYCODE_BACK')
    until(lambda: find('^Add document$'), 'home navigation available', 30)


def check_recents():
    def activity_exists():
        return any(PKG in line and '* Hist' in line for line in activity_dump().splitlines())
    assert activity_exists(), 'expected a real Vie activity before Recents'
    w, h = map(int, re.findall(r'(\d+)x(\d+)', shell('wm', 'size'))[-1])
    shell('input', 'keyevent', 'KEYCODE_HOME')
    until(lambda: not in_app(), 'launcher reached before opening Recents', 8)
    for _ in range(2):
        # Three-button navigation gives the emulator a real Overview entry point.
        recent = find(r':id/recent_apps$')
        if recent is not None:
            tap_node(recent)
        else:
            shell('input', 'keyevent', 'KEYCODE_APP_SWITCH')
        time.sleep(2)
        nodes = tree()
        card = find(r':id/(?:snapshot|task_view)$', nodes)
        print('Recents:', [attrs(n) for n in nodes if any(attrs(n))][:30], flush=True)
        if card is not None:
            x1, y1, x2, y2 = map(int, re.findall(r'\d+', card.attrib['bounds']))
            x, y = (x1+x2)//2, (y1+y2)//2
        else:
            x, y = w//2, int(h * .50)
        shell('input', 'swipe', str(x), str(y), str(x), str(int(h * .08)), '350')
        time.sleep(3)
        if not activity_exists():
            break
        shell('input', 'keyevent', 'KEYCODE_HOME')
    if activity_exists():
        raise AssertionError('Swipe did not remove the Vie activity from Recents')
    before = int(until(playing, 'playback session survives activity dismissal', 15).group(1))
    shell('cmd', 'statusbar', 'expand-notifications')
    time.sleep(2)
    if find(r'Vie Offline Acceptance|vie-acceptance') is None:
        # Android 15 may put the media card under expanded Quick Settings.
        shell('cmd', 'statusbar', 'expand-settings')
    tap(r'Vie Offline Acceptance|vie-acceptance', 15)
    until(in_app, 'Vie is foreground after tapping the Android media card', 25)
    until(lambda: find(r'^Edit document$') is not None and find(r'Chapter\s*2|2\s*/\s*2'),
          'same EPUB and chapter reopen', 30)
    after = int(until(playing, 'session still playing after reopen', 20).group(1))
    if after + 1000 < before:
        raise AssertionError(f'Playback restarted: {before} before, {after} after')
    print(f'PASS: same EPUB Chapter 2 and playing media session reopened ({before} -> {after} ms).', flush=True)


def cache_snapshot():
    remote = "find files/section_audio -type f \( -name '*.wav' -o -name '*.json' \) -print"
    paths = shell('run-as', PKG, 'sh', '-c', shlex.quote(remote), check=False).splitlines()
    out = {}
    for f in paths:
        if not f.startswith('files/section_audio/') or not f.endswith(('.wav', '.json')):
            continue
        attr = shell('run-as', PKG, 'stat', '-c', '%i:%s:%Y', shlex.quote(f)).strip()
        digest = shell('run-as', PKG, 'sha256sum', shlex.quote(f)).split()[0]
        assert re.fullmatch(r'[a-f0-9]{64}', digest)
        out[f] = (attr, digest)
    return out


def verify_receipt():
    remote = "ls files/vieneu-models/.reader-replay/*.json"
    paths = shell('run-as', PKG, 'sh', '-c', shlex.quote(remote)).splitlines()
    match = next((p for p in paths if 'kokoro' in p.lower()), None)
    assert match, paths
    r = json.loads(shell('run-as', PKG, 'cat', shlex.quote(match)))
    assert all(re.fullmatch(r'[a-f0-9]{64}', r.get(k,'') or '') for k in ('model', 'voices')), list(r)
    print('Kokoro has a verified model/voices replay receipt.', flush=True)


def verify_cold_replay(pre_read):
    old_pid = shell('pidof', PKG).strip()
    shell('am', 'force-stop', PKG)
    saved = {k: v for k, v in cache_snapshot().items() if k not in pre_read}
    pairs = {k[:-4] for k in saved if k.endswith('.wav') and k[:-4]+'.json' in saved}
    assert pairs, f'No EPUB WAV and metadata pairs saved: {list(saved)}'
    assert all(re.fullmatch(r'v1-[a-f0-9]{64}', Path(stem).name) for stem in pairs), pairs

    shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
    until(lambda: shell('pidof', PKG, check=False).strip() not in ('', old_pid), 'new Vie process')
    tap(r'^On Device$', 50)
    tap(r'^vie-acceptance(?:\b|\s|$)', 30)
    until(lambda: find(r'^Edit document$') is not None, 'same EPUB opened again', 30)
    if find(r'Chapter\s*2|2\s*/\s*2') is not None:
        tap(r'^Previous chapter$')
    until(lambda: find(r'Chapter\s*1|1\s*/\s*2'), 'Chapter 1 selected again', 30)
    until(lambda: find(r'^Fully generated$'), 'cached chapter restored without playing', 30)
    tap(r'^Play$')
    first = int(until(playing, 'cached offline replay starts', 40).group(1))
    def advanced():
        p = playing()
        return p is not None and int(p.group(1)) > first
    until(advanced, 'cached playback advances', 15)
    replayed = cache_snapshot()
    for stem in pairs:
        for suffix in ('.wav', '.json'):
            k = stem + suffix
            assert replayed.get(k) == saved[k], f'Audio cache rewritten or removed: {k}'
    print(f'PASS: cold offline replay reused {len(pairs)} EPUB cache pair(s); bytes and inode/mtime unchanged.',
          flush=True)


def main():
    adb('install', '-g', str(ROOT / 'app/build/app/outputs/flutter-apk/app-debug.apk'))
    shell('wm', 'size', '1080x2280')
    shell('wm', 'density', '280')
    shell('cmd', 'overlay', 'enable-exclusive', '--user', '0', '--category',
          'com.android.internal.systemui.navbar.threebutton', check=False)
    shell('settings', 'put', 'global', 'window_animation_scale', '0')
    shell('settings', 'put', 'global', 'transition_animation_scale', '0')
    shell('settings', 'put', 'global', 'animator_duration_scale', '0')
    fixture = ROOT / 'vie-acceptance.epub'
    make_epub(fixture)
    adb('push', str(fixture), '/sdcard/Download/vie-acceptance.epub')
    shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
    setup_engine()
    verify_receipt()
    print('Kokoro ready; switching emulator to airplane mode before EPUB import.', flush=True)
    shell('cmd', 'connectivity', 'airplane-mode', 'enable')
    shell('svc', 'wifi', 'disable')
    shell('svc', 'data', 'disable')
    assert shell('settings', 'get', 'global', 'airplane_mode_on').strip() == '1'
    assert shell('settings', 'get', 'global', 'wifi_on').strip() == '0'
    tap(r'^Add document$')
    tap(r'^Import file$')
    if find(r'vie-acceptance(?:\.epub)?') is None:
        tap(r'Show roots|Open navigation drawer')
        tap(r'^Downloads$')
    tap(r'vie-acceptance(?:\.epub)?')
    until(lambda: find(r'^Edit document$') is not None and find(r'Chapter\s*1|1\s*/\s*2'), 'imported Chapter 1', 45)
    pre_read = cache_snapshot()
    tap(r'^Play$')
    def ready_to_play():
        if m := playing():
            return m
        n = tree()
        if find(r'^Fully generated$', n) is not None and find(r'^Play$', n) is not None:
            return 'generated-paused'
        return None
    initial = until(ready_to_play, 'offline first chapter synthesis', 120)
    if initial == 'generated-paused':
        print('Chapter 1 synthesized offline; playback paused during startup. Resuming through the player.', flush=True)
        tap(r'^Play$')
    first = int(until(playing, 'offline first chapter starts real playback', 40).group(1))
    def progressing():
        p = playing()
        return p is not None and int(p.group(1)) > first
    until(progressing, 'first chapter audio position advances', 12)
    until(lambda: find(r'Chapter\s*2|2\s*/\s*2'), 'auto-advance to Chapter 2', 100, 2)
    until(playing, 'offline Chapter 2 is playing', 60)
    print('PASS: offline EPUB generated, played, and auto-advanced to Chapter 2.', flush=True)
    verify_cold_replay(pre_read)


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Activity:', '\n'.join(x for x in activity_dump().splitlines() if PKG in x)[-5000:], flush=True)
        print('Media:', media()[-6000:], flush=True)
        print('Recent logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-7000:], flush=True)
        raise
