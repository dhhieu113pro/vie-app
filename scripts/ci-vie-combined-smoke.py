"""No real documents, credentials, accounts, or published build artifacts."""
import re
import subprocess as sp
import time
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

PKG = 'com.dhhieu113pro.vie_app'
TITLE = 'Vie Offline Acceptance'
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
    if TITLE not in s or PKG not in s:
        return None
    return re.search(r'state=3, position=(\d+)', s)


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
        if find(r'^download paused|^resume download
            raise AssertionError('In-app Kokoro download failed')
        return find(r'^let[’\x27]s get started$', n) if find(r'engine installed', n) is not None else None

    print('Waiting for verified Kokoro engine', flush=True)
    tap_node(until(installed, 'engine installed and tour completed', 600, 4))
    until(lambda: find('Add document|Edit document|Pause'), 'app opens after onboarding', 60)
    if find('Edit document') is not None:
        shell('input', 'keyevent', 'KEYCODE_BACK')
    until(lambda: find('^Add document$'), 'home navigation available', 30)


def check_recents():
    shell('input', 'keyevent', 'KEYCODE_APP_SWITCH')
    time.sleep(2)
    w, h = map(int, re.findall(r'(\d+)x(\d+)', shell('wm', 'size'))[-1])
    shell('input', 'swipe', str(w // 2), str(int(h * .55)), str(w // 2), str(int(h * .12)), '280')
    time.sleep(2)
    if re.search(r'ActivityRecord\{[^\n]*' + re.escape(PKG) + r'/[^\n]*MainActivity', activity_dump()):
        raise AssertionError('Swipe did not remove the Vie activity from Recents')
    before = int(until(playing, 'playback session survives activity dismissal', 15).group(1))
    shell('cmd', 'statusbar', 'expand-notifications')
    time.sleep(2)
    if find(TITLE) is None:
        # Android 15 may put the media card under expanded Quick Settings.
        shell('cmd', 'statusbar', 'expand-settings')
    tap(TITLE, 15)
    until(in_app, 'Vie is foreground after tapping the Android media card', 25)
    until(lambda: find(r'^Edit documentr'Chapter\s*2|2\s*/\s*2'),
          'same EPUB and chapter reopen', 30)
    after = int(until(playing, 'session still playing after reopen', 20).group(1))
    if after + 1000 < before:
        raise AssertionError(f'Playback restarted: {before} before, {after} after')
    print(f'PASS: same EPUB Chapter 2 and playing media session reopened ({before} -> {after} ms).', flush=True)


def main():
    adb('install', '-g', str(ROOT / 'app/build/app/outputs/flutter-apk/app-debug.apk'))
    shell('wm', 'size', '1080x2280')
    shell('wm', 'density', '280')
    shell('settings', 'put', 'global', 'window_animation_scale', '0')
    shell('settings', 'put', 'global', 'transition_animation_scale', '0')
    shell('settings', 'put', 'global', 'animator_duration_scale', '0')
    fixture = ROOT / 'vie-acceptance.epub'
    make_epub(fixture)
    adb('push', str(fixture), '/sdcard/Download/vie-acceptance.epub')
    shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
    setup_engine()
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
    until(lambda: find(r'^Edit document$') and find(r'Chapter\s*1|1\s*/\s*2'), 'imported Chapter 1', 45)
    tap(r'^Play$')
    first = int(until(playing, 'offline first chapter synthesis starts real playback', 120).group(1))
    time.sleep(3)
    progressed = int(until(playing, 'first chapter audio position', 10).group(1))
    assert first != progressed, ('position did not progress', first, progressed)
    until(lambda: find(r'Chapter\s*2|2\s*/\s*2'), 'auto-advance to Chapter 2', 100, 2)
    until(playing, 'offline Chapter 2 is playing', 60)
    print('PASS: offline EPUB generated, played, and auto-advanced to Chapter 2.', flush=True)
    check_recents()


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Activity:', '\n'.join(x for x in activity_dump().splitlines() if PKG in x)[-5000:], flush=True)
        print('Media:', media()[-6000:], flush=True)
        print('Recent logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-7000:], flush=True)
        raise
, n) is not None:
            raise AssertionError('In-app Kokoro download failed')
        return find(r'^let[’\x27]s get started$', n) if find(r'engine installed', n) else None

    print('Waiting for verified Kokoro engine', flush=True)
    tap_node(until(installed, 'engine installed and tour completed', 600, 4))
    until(lambda: find('Add document|Edit document|Pause'), 'app opens after onboarding', 60)
    if find('Edit document'):
        shell('input', 'keyevent', 'KEYCODE_BACK')
    until(lambda: find('^Add document$'), 'home navigation available', 30)


def check_recents():
    shell('input', 'keyevent', 'KEYCODE_APP_SWITCH')
    time.sleep(2)
    w, h = map(int, re.findall(r'(\d+)x(\d+)', shell('wm', 'size'))[-1])
    shell('input', 'swipe', str(w // 2), str(int(h * .55)), str(w // 2), str(int(h * .12)), '280')
    time.sleep(2)
    if re.search(r'ActivityRecord\{[^\n]*' + re.escape(PKG) + r'/[^\n]*MainActivity', activity_dump()):
        raise AssertionError('Swipe did not remove the Vie activity from Recents')
    before = int(until(playing, 'playback session survives activity dismissal', 15).group(1))
    shell('cmd', 'statusbar', 'expand-notifications')
    time.sleep(2)
    if not find(TITLE):
        # Android 15 may put the media card under expanded Quick Settings.
        shell('cmd', 'statusbar', 'expand-settings')
    tap(TITLE, 15)
    until(in_app, 'Vie is foreground after tapping the Android media card', 25)
    until(lambda: find(r'^Edit document$') and find(r'Chapter\s*2|2\s*/\s*2'),
          'same EPUB and chapter reopen', 30)
    after = int(until(playing, 'session still playing after reopen', 20).group(1))
    if after + 1000 < before:
        raise AssertionError(f'Playback restarted: {before} before, {after} after')
    print(f'PASS: same EPUB Chapter 2 and playing media session reopened ({before} -> {after} ms).', flush=True)


def main():
    adb('install', '-g', str(ROOT / 'app/build/app/outputs/flutter-apk/app-debug.apk'))
    shell('wm', 'size', '1080x2280')
    shell('wm', 'density', '280')
    shell('settings', 'put', 'global', 'window_animation_scale', '0')
    shell('settings', 'put', 'global', 'transition_animation_scale', '0')
    shell('settings', 'put', 'global', 'animator_duration_scale', '0')
    fixture = ROOT / 'vie-acceptance.epub'
    make_epub(fixture)
    adb('push', str(fixture), '/sdcard/Download/vie-acceptance.epub')
    shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
    setup_engine()
    print('Kokoro ready; switching emulator to airplane mode before EPUB import.', flush=True)
    shell('cmd', 'connectivity', 'airplane-mode', 'enable')
    shell('svc', 'wifi', 'disable')
    shell('svc', 'data', 'disable')
    assert shell('settings', 'get', 'global', 'airplane_mode_on').strip() == '1'
    assert shell('settings', 'get', 'global', 'wifi_on').strip() == '0'
    tap(r'^Add document$')
    tap(r'^Import file$')
    if not find(r'vie-acceptance(?:\.epub)?'):
        tap(r'Show roots|Open navigation drawer')
        tap(r'^Downloads$')
    tap(r'vie-acceptance(?:\.epub)?')
    until(lambda: find(r'^Edit document$') and find(r'Chapter\s*1|1\s*/\s*2'), 'imported Chapter 1', 45)
    tap(r'^Play$')
    first = int(until(playing, 'offline first chapter synthesis starts real playback', 120).group(1))
    time.sleep(3)
    progressed = int(until(playing, 'first chapter audio position', 10).group(1))
    assert first != progressed, ('position did not progress', first, progressed)
    until(lambda: find(r'Chapter\s*2|2\s*/\s*2'), 'auto-advance to Chapter 2', 100, 2)
    until(playing, 'offline Chapter 2 is playing', 60)
    print('PASS: offline EPUB generated, played, and auto-advanced to Chapter 2.', flush=True)
    check_recents()


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Activity:', '\n'.join(x for x in activity_dump().splitlines() if PKG in x)[-5000:], flush=True)
        print('Media:', media()[-6000:], flush=True)
        print('Recent logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-7000:], flush=True)
        raise
) is not None and find(r'Chapter\s*2|2\s*/\s*2'),
          'same EPUB and chapter reopen', 30)
    after = int(until(playing, 'session still playing after reopen', 20).group(1))
    if after + 1000 < before:
        raise AssertionError(f'Playback restarted: {before} before, {after} after')
    print(f'PASS: same EPUB Chapter 2 and playing media session reopened ({before} -> {after} ms).', flush=True)


def main():
    adb('install', '-g', str(ROOT / 'app/build/app/outputs/flutter-apk/app-debug.apk'))
    shell('wm', 'size', '1080x2280')
    shell('wm', 'density', '280')
    shell('settings', 'put', 'global', 'window_animation_scale', '0')
    shell('settings', 'put', 'global', 'transition_animation_scale', '0')
    shell('settings', 'put', 'global', 'animator_duration_scale', '0')
    fixture = ROOT / 'vie-acceptance.epub'
    make_epub(fixture)
    adb('push', str(fixture), '/sdcard/Download/vie-acceptance.epub')
    shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
    setup_engine()
    print('Kokoro ready; switching emulator to airplane mode before EPUB import.', flush=True)
    shell('cmd', 'connectivity', 'airplane-mode', 'enable')
    shell('svc', 'wifi', 'disable')
    shell('svc', 'data', 'disable')
    assert shell('settings', 'get', 'global', 'airplane_mode_on').strip() == '1'
    assert shell('settings', 'get', 'global', 'wifi_on').strip() == '0'
    tap(r'^Add document$')
    tap(r'^Import file$')
    if not find(r'vie-acceptance(?:\.epub)?'):
        tap(r'Show roots|Open navigation drawer')
        tap(r'^Downloads$')
    tap(r'vie-acceptance(?:\.epub)?')
    until(lambda: find(r'^Edit documentr'Chapter\s*1|1\s*/\s*2'), 'imported Chapter 1', 45)
    tap(r'^Play$')
    first = int(until(playing, 'offline first chapter synthesis starts real playback', 120).group(1))
    time.sleep(3)
    progressed = int(until(playing, 'first chapter audio position', 10).group(1))
    assert first != progressed, ('position did not progress', first, progressed)
    until(lambda: find(r'Chapter\s*2|2\s*/\s*2'), 'auto-advance to Chapter 2', 100, 2)
    until(playing, 'offline Chapter 2 is playing', 60)
    print('PASS: offline EPUB generated, played, and auto-advanced to Chapter 2.', flush=True)
    check_recents()


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Activity:', '\n'.join(x for x in activity_dump().splitlines() if PKG in x)[-5000:], flush=True)
        print('Media:', media()[-6000:], flush=True)
        print('Recent logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-7000:], flush=True)
        raise
, n) is not None:
            raise AssertionError('In-app Kokoro download failed')
        return find(r'^let[’\x27]s get started$', n) if find(r'engine installed', n) else None

    print('Waiting for verified Kokoro engine', flush=True)
    tap_node(until(installed, 'engine installed and tour completed', 600, 4))
    until(lambda: find('Add document|Edit document|Pause'), 'app opens after onboarding', 60)
    if find('Edit document'):
        shell('input', 'keyevent', 'KEYCODE_BACK')
    until(lambda: find('^Add document$'), 'home navigation available', 30)


def check_recents():
    shell('input', 'keyevent', 'KEYCODE_APP_SWITCH')
    time.sleep(2)
    w, h = map(int, re.findall(r'(\d+)x(\d+)', shell('wm', 'size'))[-1])
    shell('input', 'swipe', str(w // 2), str(int(h * .55)), str(w // 2), str(int(h * .12)), '280')
    time.sleep(2)
    if re.search(r'ActivityRecord\{[^\n]*' + re.escape(PKG) + r'/[^\n]*MainActivity', activity_dump()):
        raise AssertionError('Swipe did not remove the Vie activity from Recents')
    before = int(until(playing, 'playback session survives activity dismissal', 15).group(1))
    shell('cmd', 'statusbar', 'expand-notifications')
    time.sleep(2)
    if not find(TITLE):
        # Android 15 may put the media card under expanded Quick Settings.
        shell('cmd', 'statusbar', 'expand-settings')
    tap(TITLE, 15)
    until(in_app, 'Vie is foreground after tapping the Android media card', 25)
    until(lambda: find(r'^Edit document$') and find(r'Chapter\s*2|2\s*/\s*2'),
          'same EPUB and chapter reopen', 30)
    after = int(until(playing, 'session still playing after reopen', 20).group(1))
    if after + 1000 < before:
        raise AssertionError(f'Playback restarted: {before} before, {after} after')
    print(f'PASS: same EPUB Chapter 2 and playing media session reopened ({before} -> {after} ms).', flush=True)


def main():
    adb('install', '-g', str(ROOT / 'app/build/app/outputs/flutter-apk/app-debug.apk'))
    shell('wm', 'size', '1080x2280')
    shell('wm', 'density', '280')
    shell('settings', 'put', 'global', 'window_animation_scale', '0')
    shell('settings', 'put', 'global', 'transition_animation_scale', '0')
    shell('settings', 'put', 'global', 'animator_duration_scale', '0')
    fixture = ROOT / 'vie-acceptance.epub'
    make_epub(fixture)
    adb('push', str(fixture), '/sdcard/Download/vie-acceptance.epub')
    shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
    setup_engine()
    print('Kokoro ready; switching emulator to airplane mode before EPUB import.', flush=True)
    shell('cmd', 'connectivity', 'airplane-mode', 'enable')
    shell('svc', 'wifi', 'disable')
    shell('svc', 'data', 'disable')
    assert shell('settings', 'get', 'global', 'airplane_mode_on').strip() == '1'
    assert shell('settings', 'get', 'global', 'wifi_on').strip() == '0'
    tap(r'^Add document$')
    tap(r'^Import file$')
    if not find(r'vie-acceptance(?:\.epub)?'):
        tap(r'Show roots|Open navigation drawer')
        tap(r'^Downloads$')
    tap(r'vie-acceptance(?:\.epub)?')
    until(lambda: find(r'^Edit document$') and find(r'Chapter\s*1|1\s*/\s*2'), 'imported Chapter 1', 45)
    tap(r'^Play$')
    first = int(until(playing, 'offline first chapter synthesis starts real playback', 120).group(1))
    time.sleep(3)
    progressed = int(until(playing, 'first chapter audio position', 10).group(1))
    assert first != progressed, ('position did not progress', first, progressed)
    until(lambda: find(r'Chapter\s*2|2\s*/\s*2'), 'auto-advance to Chapter 2', 100, 2)
    until(playing, 'offline Chapter 2 is playing', 60)
    print('PASS: offline EPUB generated, played, and auto-advanced to Chapter 2.', flush=True)
    check_recents()


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Activity:', '\n'.join(x for x in activity_dump().splitlines() if PKG in x)[-5000:], flush=True)
        print('Media:', media()[-6000:], flush=True)
        print('Recent logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-7000:], flush=True)
        raise
) is not None and find(r'Chapter\s*1|1\s*/\s*2'), 'imported Chapter 1', 45)
    tap(r'^Play$')
    first = int(until(playing, 'offline first chapter synthesis starts real playback', 120).group(1))
    time.sleep(3)
    progressed = int(until(playing, 'first chapter audio position', 10).group(1))
    assert first != progressed, ('position did not progress', first, progressed)
    until(lambda: find(r'Chapter\s*2|2\s*/\s*2'), 'auto-advance to Chapter 2', 100, 2)
    until(playing, 'offline Chapter 2 is playing', 60)
    print('PASS: offline EPUB generated, played, and auto-advanced to Chapter 2.', flush=True)
    check_recents()


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Activity:', '\n'.join(x for x in activity_dump().splitlines() if PKG in x)[-5000:], flush=True)
        print('Media:', media()[-6000:], flush=True)
        print('Recent logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-7000:], flush=True)
        raise
, n) is not None:
            raise AssertionError('In-app Kokoro download failed')
        return find(r'^let[’\x27]s get started$', n) if find(r'engine installed', n) else None

    print('Waiting for verified Kokoro engine', flush=True)
    tap_node(until(installed, 'engine installed and tour completed', 600, 4))
    until(lambda: find('Add document|Edit document|Pause'), 'app opens after onboarding', 60)
    if find('Edit document'):
        shell('input', 'keyevent', 'KEYCODE_BACK')
    until(lambda: find('^Add document$'), 'home navigation available', 30)


def check_recents():
    shell('input', 'keyevent', 'KEYCODE_APP_SWITCH')
    time.sleep(2)
    w, h = map(int, re.findall(r'(\d+)x(\d+)', shell('wm', 'size'))[-1])
    shell('input', 'swipe', str(w // 2), str(int(h * .55)), str(w // 2), str(int(h * .12)), '280')
    time.sleep(2)
    if re.search(r'ActivityRecord\{[^\n]*' + re.escape(PKG) + r'/[^\n]*MainActivity', activity_dump()):
        raise AssertionError('Swipe did not remove the Vie activity from Recents')
    before = int(until(playing, 'playback session survives activity dismissal', 15).group(1))
    shell('cmd', 'statusbar', 'expand-notifications')
    time.sleep(2)
    if not find(TITLE):
        # Android 15 may put the media card under expanded Quick Settings.
        shell('cmd', 'statusbar', 'expand-settings')
    tap(TITLE, 15)
    until(in_app, 'Vie is foreground after tapping the Android media card', 25)
    until(lambda: find(r'^Edit documentr'Chapter\s*2|2\s*/\s*2'),
          'same EPUB and chapter reopen', 30)
    after = int(until(playing, 'session still playing after reopen', 20).group(1))
    if after + 1000 < before:
        raise AssertionError(f'Playback restarted: {before} before, {after} after')
    print(f'PASS: same EPUB Chapter 2 and playing media session reopened ({before} -> {after} ms).', flush=True)


def main():
    adb('install', '-g', str(ROOT / 'app/build/app/outputs/flutter-apk/app-debug.apk'))
    shell('wm', 'size', '1080x2280')
    shell('wm', 'density', '280')
    shell('settings', 'put', 'global', 'window_animation_scale', '0')
    shell('settings', 'put', 'global', 'transition_animation_scale', '0')
    shell('settings', 'put', 'global', 'animator_duration_scale', '0')
    fixture = ROOT / 'vie-acceptance.epub'
    make_epub(fixture)
    adb('push', str(fixture), '/sdcard/Download/vie-acceptance.epub')
    shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
    setup_engine()
    print('Kokoro ready; switching emulator to airplane mode before EPUB import.', flush=True)
    shell('cmd', 'connectivity', 'airplane-mode', 'enable')
    shell('svc', 'wifi', 'disable')
    shell('svc', 'data', 'disable')
    assert shell('settings', 'get', 'global', 'airplane_mode_on').strip() == '1'
    assert shell('settings', 'get', 'global', 'wifi_on').strip() == '0'
    tap(r'^Add document$')
    tap(r'^Import file$')
    if not find(r'vie-acceptance(?:\.epub)?'):
        tap(r'Show roots|Open navigation drawer')
        tap(r'^Downloads$')
    tap(r'vie-acceptance(?:\.epub)?')
    until(lambda: find(r'^Edit document$') and find(r'Chapter\s*1|1\s*/\s*2'), 'imported Chapter 1', 45)
    tap(r'^Play$')
    first = int(until(playing, 'offline first chapter synthesis starts real playback', 120).group(1))
    time.sleep(3)
    progressed = int(until(playing, 'first chapter audio position', 10).group(1))
    assert first != progressed, ('position did not progress', first, progressed)
    until(lambda: find(r'Chapter\s*2|2\s*/\s*2'), 'auto-advance to Chapter 2', 100, 2)
    until(playing, 'offline Chapter 2 is playing', 60)
    print('PASS: offline EPUB generated, played, and auto-advanced to Chapter 2.', flush=True)
    check_recents()


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Activity:', '\n'.join(x for x in activity_dump().splitlines() if PKG in x)[-5000:], flush=True)
        print('Media:', media()[-6000:], flush=True)
        print('Recent logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-7000:], flush=True)
        raise
) is not None and find(r'Chapter\s*2|2\s*/\s*2'),
          'same EPUB and chapter reopen', 30)
    after = int(until(playing, 'session still playing after reopen', 20).group(1))
    if after + 1000 < before:
        raise AssertionError(f'Playback restarted: {before} before, {after} after')
    print(f'PASS: same EPUB Chapter 2 and playing media session reopened ({before} -> {after} ms).', flush=True)


def main():
    adb('install', '-g', str(ROOT / 'app/build/app/outputs/flutter-apk/app-debug.apk'))
    shell('wm', 'size', '1080x2280')
    shell('wm', 'density', '280')
    shell('settings', 'put', 'global', 'window_animation_scale', '0')
    shell('settings', 'put', 'global', 'transition_animation_scale', '0')
    shell('settings', 'put', 'global', 'animator_duration_scale', '0')
    fixture = ROOT / 'vie-acceptance.epub'
    make_epub(fixture)
    adb('push', str(fixture), '/sdcard/Download/vie-acceptance.epub')
    shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
    setup_engine()
    print('Kokoro ready; switching emulator to airplane mode before EPUB import.', flush=True)
    shell('cmd', 'connectivity', 'airplane-mode', 'enable')
    shell('svc', 'wifi', 'disable')
    shell('svc', 'data', 'disable')
    assert shell('settings', 'get', 'global', 'airplane_mode_on').strip() == '1'
    assert shell('settings', 'get', 'global', 'wifi_on').strip() == '0'
    tap(r'^Add document$')
    tap(r'^Import file$')
    if not find(r'vie-acceptance(?:\.epub)?'):
        tap(r'Show roots|Open navigation drawer')
        tap(r'^Downloads$')
    tap(r'vie-acceptance(?:\.epub)?')
    until(lambda: find(r'^Edit documentr'Chapter\s*1|1\s*/\s*2'), 'imported Chapter 1', 45)
    tap(r'^Play$')
    first = int(until(playing, 'offline first chapter synthesis starts real playback', 120).group(1))
    time.sleep(3)
    progressed = int(until(playing, 'first chapter audio position', 10).group(1))
    assert first != progressed, ('position did not progress', first, progressed)
    until(lambda: find(r'Chapter\s*2|2\s*/\s*2'), 'auto-advance to Chapter 2', 100, 2)
    until(playing, 'offline Chapter 2 is playing', 60)
    print('PASS: offline EPUB generated, played, and auto-advanced to Chapter 2.', flush=True)
    check_recents()


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Activity:', '\n'.join(x for x in activity_dump().splitlines() if PKG in x)[-5000:], flush=True)
        print('Media:', media()[-6000:], flush=True)
        print('Recent logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-7000:], flush=True)
        raise
) is not None and find(r'Chapter\s*1|1\s*/\s*2'), 'imported Chapter 1', 45)
    tap(r'^Play$')
    first = int(until(playing, 'offline first chapter synthesis starts real playback', 120).group(1))
    time.sleep(3)
    progressed = int(until(playing, 'first chapter audio position', 10).group(1))
    assert first != progressed, ('position did not progress', first, progressed)
    until(lambda: find(r'Chapter\s*2|2\s*/\s*2'), 'auto-advance to Chapter 2', 100, 2)
    until(playing, 'offline Chapter 2 is playing', 60)
    print('PASS: offline EPUB generated, played, and auto-advanced to Chapter 2.', flush=True)
    check_recents()


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Activity:', '\n'.join(x for x in activity_dump().splitlines() if PKG in x)[-5000:], flush=True)
        print('Media:', media()[-6000:], flush=True)
        print('Recent logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-7000:], flush=True)
        raise
