"""Exercise Vie EPUB playback on an empty, disposable Android emulator."""
import argparse
import json
import os
import re
import shlex
import subprocess as sp
import tempfile
import time
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

PKG = 'com.dhhieu113pro.vie_app'
TITLE = 'Vie Offline Acceptance'
DISPLAY_TITLE = 'vie-acceptance'
os.environ.setdefault('OMP_THREAD_LIMIT', '1')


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


def setup_engine():
    # The default emulator viewport showed only the first engine card.
    for _ in range(3):
        if find(r'^kokoro(?:\b|\s)') is not None:
            break
        shell('input', 'swipe', '420', '1200', '420', '580', '320')
    tap(r'^kokoro(?:\b|\s)')
    tap(r'^download and continue$')
    for _ in range(3):
        tap(r'^next$', 120)

    attempts = 0
    def installed():
        nonlocal attempts
        n = tree()
        resume = find(r'^Resume download$', n)
        if resume is not None:
            if attempts >= 3:
                raise AssertionError('In-app Kokoro download failed after three resumes')
            attempts += 1
            print(f'Resuming interrupted Kokoro download ({attempts}/3).', flush=True)
            tap_node(resume)
            time.sleep(15)
            return None
        return find(r'^let[’\x27]s get started$', n) if find(r'engine installed', n) is not None else None

    print('Waiting for verified Kokoro engine', flush=True)
    tap_node(until(installed, 'engine installed and tour completed', 600, 4))
    until(lambda: find('Add document|Edit document|Pause'), 'app opens after onboarding', 60)
    if find('Edit document') is not None:
        shell('input', 'keyevent', 'KEYCODE_BACK')
    until(lambda: find('^Add document$'), 'home navigation available', 30)


def check_recents(workdir):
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
    def identity():
        dump = media()
        records = re.finditer(
            r'^    media-session ' + re.escape(PKG) + r'/media-session(?:/(\d+))? \(userId=\d+\)\s*$'
            r'\n((?:      [^\n]*\n)+)', dump, re.M)
        process = shell('pidof', PKG, check=False).strip()
        for record in records:
            details = record.group(2)
            owner = re.search(r'\bownerPid=(\d+),', details)
            intent = re.search(r'launchIntent=PendingIntent\{[0-9a-f]+: PendingIntentRecord\{([0-9a-f]+) ', details)
            if 'active=true' in details and owner and owner.group(1) == process:
                token = record.group(1) or (intent.group(1) if intent else None)
                if token:
                    return (token, process)
        return None

    same_session = until(identity, 'original active Vie media session')
    print('Pre-tap session and app PID:', same_session, flush=True)
    print('Before tap memory:', shell('cat', '/proc/meminfo').splitlines()[:4], flush=True)
    shell('input', 'keyevent', 'KEYCODE_HOME')
    age = shell('getprop', 'ro.build.version.sdk').strip()

    def shade_title(windows):
        nodes = tree(windows)
        # Select the actual title label, not a card wrapper whose center may hit seek.
        matches = [n for n in nodes if (n.get('package') == 'com.android.systemui' and
                   any(re.fullmatch(r'Vie Offline Acceptance|vie-acceptance', v, re.I)
                       for v in attrs(n)[:2]))]
        def area(n):
            x1, y1, x2, y2 = map(int, re.findall(r'\d+', n.attrib.get('bounds','[0,0][0,0]')))
            size = (x2-x1)*(y2-y1)
            return size if size > 0 else 10**12
        return min(matches, key=area) if matches else None

    def screenshot_title(surface):
        png = workdir / f'{surface}.png'
        with png.open('wb') as fh:
            sp.run(['adb', 'exec-out', 'screencap', '-p'], stdout=fh, timeout=15, check=True)
        for psm in ('11', '6'):
            tsv = sp.run(['tesseract', str(png), 'stdout', '--psm', psm, 'tsv'],
                         text=True, capture_output=True, timeout=10, check=True).stdout
            words = [line.split('\t', 11) for line in tsv.splitlines()[1:]]
            words = [row for row in words if len(row) == 12 and row[0] == '5']
            print(f'SystemUI {surface}: API {age}, OCR words:', [row[-1] for row in words], flush=True)
            for i, row in enumerate(words):
                for group in (words[i:i+1], words[i:i+2], words[i:i+3]):
                    if len(group) == 0 or any(k[1:5] != row[1:5] for k in group):
                        continue
                    name = re.sub('[^a-z]', '', ''.join(k[-1] for k in group).lower())
                    if name not in ('vieacceptance', 'vieofflineacceptance'):
                        continue
                    x1, y1 = min(int(k[6]) for k in group), min(int(k[7]) for k in group)
                    x2 = max(int(k[6])+int(k[8]) for k in group)
                    y2 = max(int(k[7])+int(k[9]) for k in group)
                    return ET.Element('node', {'text': 'OCR: '+ ' '.join(k[-1] for k in group),
                                               'bounds': f'[{x1},{y1}][{x2},{y2}]'})
        return None

    tap_target = None
    for surface in ('expand-notifications', 'expand-settings'):
        shell('cmd', 'statusbar', surface)
        time.sleep(1.5)
        # Animated playback can prevent uiautomator from ever reaching idle.
        tap_target = screenshot_title(surface)
        if tap_target is None and (age == '29' or surface == 'expand-settings'):
            tap_target = shade_title(False)
            if tap_target is None and age != '29':
                tap_target = shade_title(True)
        if tap_target is not None:
            break
    if tap_target is None:
        d = shell('dumpsys', 'notification', check=False)
        print('Posted Vie entries:', '\n'.join(line for line in d.splitlines()
              if PKG in line and 'NotificationRecord' in line)[-3500:], flush=True)
        md = shell('dumpsys', 'activity', 'service', 'com.android.systemui/.SystemUIService',
                   'MediaDataRepository', 'MediaCarouselController', check=False)
        print('Vie media visibility:', '\n'.join(line for line in md.splitlines()
              if PKG in line or 'visiblePlayer' in line or 'swiped' in line.lower())[-3500:], flush=True)
        raise AssertionError('Could not locate the actual SystemUI notification title to tap')
    before = int(until(playing, 'same media playback just before actual tap', 15).group(1))
    t_start = time.monotonic()
    print('Tapping actual SystemUI node:', attrs(tap_target), tap_target.get('bounds'), flush=True)
    tap_node(tap_target)
    def returned():
        pid = shell('pidof', PKG, check=False).strip()
        if pid != same_session[1]:
            raise AssertionError(f'App process disappeared or changed on notification tap: {same_session[1]} -> {pid!r}')
        return in_app()
    until(returned, 'Vie is foreground after tapping the Android media card', 25)
    def rendered_player():
        nodes = tree()
        if (find(r'^Edit document$', nodes) is not None and
                find(r'Chapter\s*2|2\s*/\s*2', nodes) is not None):
            print('Player shows Chapter 2 in the accessibility hierarchy.', flush=True)
            return True
        # Animated views can keep Android's accessibility dumper from going idle.
        # Verify the title and chapter on the actual rendered screen in that case.
        png = workdir / 'post-tap.png'
        try:
            with png.open('wb') as fh:
                sp.run(['adb', 'exec-out', 'screencap', '-p'], stdout=fh, timeout=8, check=True)
            words = sp.run(['tesseract', str(png), 'stdout', '--psm', '11'],
                           text=True, capture_output=True, timeout=8, check=True).stdout
        except (sp.TimeoutExpired, sp.CalledProcessError) as e:
            print('Post-tap screenshot text unavailable:', type(e).__name__, flush=True)
            return False
        print('Post-tap screen text:', ' '.join(words.split())[:550], flush=True)
        return bool(in_app() and
                    re.search(r'\bvie[ -]*acceptance\b', words, re.I) and
                    re.search(r'\bchapter\s*2\b|2\s*/\s*2', words, re.I) and
                    re.search(r'\b(?:pause|fully generated|speed|\d\d:\d\d)\b', words, re.I))
    until(rendered_player, 'same EPUB and Chapter 2 visible on the full player', 40)
    assert identity() == same_session, 'Media session or process was replaced'
    print(f'Usable Player reached in {time.monotonic()-t_start:.2f}s (including UI polling).', flush=True)
    after = int(until(playing, 'session still playing after reopen', 20).group(1))
    if after + 1000 < before:
        raise AssertionError(f'Playback restarted: {before} before, {after} after')
    def advancing():
        sample = playing()
        return sample and int(sample.group(1)) > after
    until(advancing, 'media keeps advancing after the player opens', 15)
    print(f'PASS: same EPUB Chapter 2 and playing media session reopened ({before} -> {after} ms).', flush=True)


def cache_snapshot():
    remote = r"find files/section_audio -type f \( -name '*.wav' -o -name '*.json' \) -print"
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


def run(scenario, apk, workdir):
    adb('install', '-g', str(apk.resolve()))
    shell('wm', 'size', '840x1760')
    shell('wm', 'density', '220')
    shell('cmd', 'overlay', 'enable-exclusive', '--user', '0', '--category',
          'com.android.internal.systemui.navbar.threebutton', check=False)
    shell('settings', 'put', 'global', 'window_animation_scale', '0')
    shell('settings', 'put', 'global', 'transition_animation_scale', '0')
    shell('settings', 'put', 'global', 'animator_duration_scale', '0')
    fixture = workdir / 'vie-acceptance.epub'
    make_epub(fixture)
    adb('push', str(fixture), '/sdcard/Download/vie-acceptance.epub')
    shell('am', 'start', '-W', '-n', PKG + '/.MainActivity')
    setup_engine()
    if scenario == 'replay':
        verify_receipt()
    print('Kokoro ready; switching emulator to airplane mode before EPUB import.', flush=True)
    shell('cmd', 'connectivity', 'airplane-mode', 'enable')
    shell('svc', 'wifi', 'disable')
    shell('svc', 'data', 'disable')
    assert shell('settings', 'get', 'global', 'airplane_mode_on').strip() == '1'
    assert shell('settings', 'get', 'global', 'wifi_on').strip() == '0'
    tap(r'^Add document$')
    tap(r'^Import file$')
    if find(r'^vie-acceptance\.epub$') is None:
        tap(r'Show roots|Open navigation drawer')
        tap(r'^Downloads$')
    tap(r'^vie-acceptance\.epub$')
    until(lambda: find(r'^Edit document$') is not None and find(r'Chapter\s*1|1\s*/\s*2'), 'imported Chapter 1', 45)
    pre_read = cache_snapshot() if scenario == 'replay' else None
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
    if scenario == 'replay':
        verify_cold_replay(pre_read)
        return
    shell('input', 'keyevent', 'KEYCODE_BACK')
    until(lambda: find(r'^Edit document$') is None and find(r'^Add document$') is not None,
          'full Player is minimized to library/home', 15)
    until(playing, 'same EPUB still playing with full Player minimized', 10)
    check_recents(workdir)



def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('scenario', choices=('replay', 'notification'))
    parser.add_argument('--apk', type=Path, required=True)
    args = parser.parse_args()
    if not args.apk.is_file():
        parser.error(f'APK not found: {args.apk}')
    # Refuse to collect diagnostics from a physical device or an existing install.
    if shell('getprop', 'ro.kernel.qemu').strip() != '1' or 'package:' in shell(
            'pm', 'path', PKG, check=False):
        parser.error('An empty, disposable Android emulator is required.')
    try:
        with tempfile.TemporaryDirectory(prefix='vie-android-smoke-') as directory:
            run(args.scenario, args.apk, Path(directory))
    except Exception:
        print('Visible labels:', [attrs(n) for n in tree() if any(attrs(n))], flush=True)
        print('Activity:', '\n'.join(x for x in activity_dump().splitlines() if PKG in x)[-5000:], flush=True)
        print('Media:', media()[-6000:], flush=True)
        events = adb('logcat', '-d', '-b', 'events', '-b', 'system', check=False)
        print('Runtime lifecycle and memory events:', '\n'.join(
              line for line in events.splitlines() if any(k in line for k in
                  (PKG, 'lowmemorykiller', 'lmkd', 'am_crash', 'am_kill', 'Force finishing')))[-17000:],
              flush=True)
        print('Kernel memory events:', '\n'.join(line for line in shell('dmesg', check=False).splitlines()
              if any(k in line.lower() for k in ('oom', 'out of memory', 'killed process')))[-4500:], flush=True)
        print('Reopen rendering trace:', adb('logcat', '-d', '-s', 'FlutterActivity:D',
              'FlutterView:D', 'FlutterSurfaceView:D', 'FlutterTextureView:D', 'flutter:I', check=False)[-14000:],
              flush=True)
        print('Recent logs:', adb('logcat', '-d', '-t', '350', '-s', 'flutter', 'AndroidRuntime')[-7000:], flush=True)
        raise


if __name__ == '__main__':
    main()
