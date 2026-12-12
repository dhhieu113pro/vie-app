"""Record two foreground-service demos on a disposable Android emulator."""
import re
import os
from contextlib import contextmanager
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


def tree(windows=False):
    shell("rm", "-f", "/sdcard/vie-smoke.xml", check=False)
    flags = ['--windows'] if windows else []
    outcome = shell('uiautomator', 'dump', *flags, '/sdcard/vie-smoke.xml', check=False)
    if windows:
        print('Shade accessibility:', outcome.strip(), flush=True)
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


OUT = Path(os.environ.get('VIE_RECORD_DIR', str(ROOT / 'foreground-service-recordings')))
OUT.mkdir(parents=True, exist_ok=True)

@contextmanager
def record(name):
    remote = '/sdcard/vie-' + name + '.mp4'
    output = OUT / (name + '.mp4')
    p = sp.Popen(['adb', 'shell', 'screenrecord', '--bit-rate', '4000000',
                  '--time-limit', '165', remote], stdout=sp.PIPE, stderr=sp.STDOUT)
    try:
        time.sleep(1.3)
        if p.poll() is not None:
            raise RuntimeError(p.communicate()[0].decode())
        yield
        time.sleep(2)
    finally:
        shell('pkill', '-INT', 'screenrecord', check=False)
        try:
            p.communicate(timeout=20)
        except sp.TimeoutExpired:
            p.kill()
            p.communicate()
        adb('pull', remote, str(output), check=False)
        shell('rm', '-f', remote, check=False)
        if output.is_file():
            print(name, 'video bytes:', output.stat().st_size, flush=True)


def service(name):
    return shell('dumpsys', 'activity', 'services', PKG, check=False)


def shade():
    shell('cmd', 'statusbar', 'expand-notifications')
    time.sleep(1.5)


def go_home():
    shell('input', 'keyevent', 'KEYCODE_HOME')
    until(lambda: not in_app(), 'Vie is not the foreground activity', 15)


def download():
    for _ in range(4):
        if find(r'^kokoro(?:\b|\s)') is not None:
            break
        shell('input', 'swipe', '365', '1150', '365', '510', '330')
    tap(r'^kokoro(?:\b|\s)')
    # A real, throttled transfer leaves enough time to show its notification.
    adb('emu', 'network', 'speed', 'umts', check=False)
    try:
        with record('vie-foreground-data-sync'):
            tap(r'^download and continue$')
            until(lambda: 'EngineDownloadService' in service('download') and
                  'isForeground=true' in service('download'), 'active download service', 25)
            time.sleep(2)
            go_home()
            shade()
            until(lambda: ('engine_download' in shell('dumpsys', 'notification')
                          and 'EngineDownloadService' in service('download')),
                  'download notification while Vie is backgrounded', 20)
            # Capture Android's notification shade for several seconds.
            time.sleep(7)
            shell('cmd', 'statusbar', 'collapse', check=False)
            shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
            time.sleep(3)
        print('PASS: actual data-sync foreground service was active after Home.', flush=True)
    finally:
        adb('emu', 'network', 'speed', 'full', check=False)

    for _ in range(3):
        tap(r'^next$', 120)

    def installed():
        nodes = tree()
        if find(r'^download paused|^resume download$', nodes) is not None:
            raise AssertionError('Actual in-app engine download failed')
        return find(r'^let[’\x27]s get started$', nodes) if find(r'engine installed', nodes) is not None else None

    tap_node(until(installed, 'engine installed and tour completed', 600, 4))
    until(lambda: find('Add document|Edit document|Pause'), 'app opens after onboarding', 60)
    if find('Edit document') is not None:
        shell('input', 'keyevent', 'KEYCODE_BACK')
    until(lambda: find('^Add document$'), 'home navigation available', 30)


def playback():
    fixture = ROOT / 'vie-acceptance.epub'
    make_epub(fixture)
    adb('push', str(fixture), '/sdcard/Download/vie-acceptance.epub')
    shell('cmd', 'connectivity', 'airplane-mode', 'enable')
    shell('svc', 'wifi', 'disable')
    shell('svc', 'data', 'disable')
    assert shell('settings', 'get', 'global', 'airplane_mode_on').strip() == '1'
    tap(r'^Add document$')
    tap(r'^Import file$')
    if find(r'vie-acceptance(?:\.epub)?') is None:
        tap(r'Show roots|Open navigation drawer')
        tap(r'^Downloads$')
    # Match the filename itself, not Android 15's adjacent Preview icon.
    tap(r'^vie-acceptance\.epub changes the header semantics; identify the Player by
    # its actionable Play control and later verify this EPUB's media title.
    def open_reader():
        nodes = tree()
        player = find(r'^Play$', nodes)
        if player is not None:
            return player
        document = find(r'vie-acceptance|Vie Offline Acceptance', nodes)
        if in_app() and document is not None and find(r'^Add document$', nodes) is not None:
            tap_node(document)
        return None
    until(open_reader, 'EPUB open with a Play control', 50)
    with record('vie-foreground-media-playback'):
        tap(r'^Play$')
        def ready():
            if m := playing():
                return m
            nodes = tree()
            if find(r'^Fully generated$', nodes) is not None and find(r'^Play$', nodes) is not None:
                return 'generated-paused'
            return None
        first = until(ready, 'offline EPUB audio generated', 120)
        if first == 'generated-paused':
            tap(r'^Play$')
        m = until(playing, 'media session actively playing', 35)
        go_home()
        shade()
        time.sleep(5)
        assert not in_app()
        later = until(playing, 'offline audio still playing in the background', 15)
        assert 'isForeground=true' in service('media'), 'media service not foreground'
        print('PASS: media session still playing after Home; positions', m.group(1), later.group(1), flush=True)
        shell('cmd', 'statusbar', 'expand-settings', check=False)
        time.sleep(3)
        # Exercise the user's media control on Android via key event after
        # displaying the media card. No tap on a guessed notification region.
        shell('input', 'keyevent', 'KEYCODE_MEDIA_PAUSE')
        time.sleep(2)
        shell('input', 'keyevent', 'KEYCODE_MEDIA_PLAY')
        until(playing, 'media session resumes while Vie stays backgrounded', 15)
        shell('cmd', 'statusbar', 'collapse', check=False)
        shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
        time.sleep(3)


def main():
    if shell('getprop', 'ro.kernel.qemu').strip() != '1':
        raise SystemExit('This harness is intended for a disposable emulator only.')
    adb('install', '-g', os.environ['VIE_RECORD_APK'])
    shell('wm', 'size', '720x1600')
    shell('wm', 'density', '220')
    shell('settings', 'put', 'system', 'show_touches', '1')
    shell('settings', 'put', 'system', 'screen_off_timeout', '600000')
    shell('cmd', 'overlay', 'enable-exclusive', '--user', '0', '--category',
          'com.android.internal.systemui.navbar.threebutton', check=False)
    shell('input', 'keyevent', 'KEYCODE_WAKEUP')
    shell('wm', 'dismiss-keyguard', check=False)
    shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
    download()
    playback()


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Vie activities:', '\n'.join(l for l in activity_dump().splitlines() if PKG in l)[-3000:], flush=True)
        print('Recent Flutter logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-5000:], flush=True)
        raise
)
    # Night Reading changes the header semantics; identify the Player by
    # its actionable Play control and later verify this EPUB's media title.
    def open_reader():
        nodes = tree()
        player = find(r'^Play$', nodes)
        if player is not None:
            return player
        document = find(r'vie-acceptance|Vie Offline Acceptance', nodes)
        if in_app() and document is not None and find(r'^Add document$', nodes) is not None:
            tap_node(document)
        return None
    until(open_reader, 'EPUB open with a Play control', 50)
    with record('vie-foreground-media-playback'):
        tap(r'^Play$')
        def ready():
            if m := playing():
                return m
            nodes = tree()
            if find(r'^Fully generated$', nodes) is not None and find(r'^Play$', nodes) is not None:
                return 'generated-paused'
            return None
        first = until(ready, 'offline EPUB audio generated', 120)
        if first == 'generated-paused':
            tap(r'^Play$')
        m = until(playing, 'media session actively playing', 35)
        go_home()
        shade()
        time.sleep(5)
        assert not in_app()
        later = until(playing, 'offline audio still playing in the background', 15)
        assert 'isForeground=true' in service('media'), 'media service not foreground'
        print('PASS: media session still playing after Home; positions', m.group(1), later.group(1), flush=True)
        shell('cmd', 'statusbar', 'expand-settings', check=False)
        time.sleep(3)
        # Exercise the user's media control on Android via key event after
        # displaying the media card. No tap on a guessed notification region.
        shell('input', 'keyevent', 'KEYCODE_MEDIA_PAUSE')
        time.sleep(2)
        shell('input', 'keyevent', 'KEYCODE_MEDIA_PLAY')
        until(playing, 'media session resumes while Vie stays backgrounded', 15)
        shell('cmd', 'statusbar', 'collapse', check=False)
        shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
        time.sleep(3)


def main():
    if shell('getprop', 'ro.kernel.qemu').strip() != '1':
        raise SystemExit('This harness is intended for a disposable emulator only.')
    adb('install', '-g', os.environ['VIE_RECORD_APK'])
    shell('wm', 'size', '720x1600')
    shell('wm', 'density', '220')
    shell('settings', 'put', 'system', 'show_touches', '1')
    shell('settings', 'put', 'system', 'screen_off_timeout', '600000')
    shell('cmd', 'overlay', 'enable-exclusive', '--user', '0', '--category',
          'com.android.internal.systemui.navbar.threebutton', check=False)
    shell('input', 'keyevent', 'KEYCODE_WAKEUP')
    shell('wm', 'dismiss-keyguard', check=False)
    shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
    download()
    playback()


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Vie activities:', '\n'.join(l for l in activity_dump().splitlines() if PKG in l)[-3000:], flush=True)
        print('Recent Flutter logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-5000:], flush=True)
        raise
